import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import 'package:mappa_prezzi_benzina/core/constants/app_constants.dart';
import 'package:mappa_prezzi_benzina/core/services/real_cost_calculator.dart';
import 'package:mappa_prezzi_benzina/domain/entities/gas_station.dart';
import 'package:mappa_prezzi_benzina/domain/entities/refueling_log.dart';
import 'package:mappa_prezzi_benzina/domain/entities/vehicle.dart';
import 'package:mappa_prezzi_benzina/features/vehicles/vehicle_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/dashboard_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/map_bloc.dart'
    show MapBloc, MapLoaded, MapLoading;
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

/// Bottom sheet condiviso per registrare un rifornimento, usato sia dalla
/// scheda di un distributore (con `station` valorizzato: prezzo e confronto
/// zona automatici) sia dalla sezione Auto (`station` null: prezzo manuale,
/// nessun confronto zona). In entrambi i casi produce un solo [RefuelingLog]
/// che alimenta sia la Dashboard "risparmio vs zona" sia lo storico/consumo
/// del veicolo selezionato — un solo flusso, due punti di ingresso.
Future<void> showRefuelingSheet(
  BuildContext context, {
  GasStation? station,
  Vehicle? initialVehicle,
}) {
  final authState = context.read<AuthBloc>().state;
  if (authState is! Authenticated) return Future.value();

  final vehicles = context.read<VehicleBloc>().state.vehicles;
  Vehicle? selectedVehicle =
      initialVehicle ?? context.read<VehicleBloc>().state.defaultVehicle;

  String selectedFuel = station != null
      ? (station.prices.containsKey(selectedVehicle?.fuelType)
          ? selectedVehicle!.fuelType
          : station.prices.keys.first)
      : (selectedVehicle?.fuelType ?? AppConstants.fuelTypes.first);

  final litersCtrl = TextEditingController();
  final priceCtrl = TextEditingController();
  final odometerCtrl = TextEditingController(
    text: selectedVehicle?.lastOdometerKm?.toString() ?? '',
  );

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheet) {
          final price = station != null
              ? (station.prices[selectedFuel] ?? 0)
              : (double.tryParse(priceCtrl.text.replaceAll(',', '.')) ?? 0);
          final liters =
              double.tryParse(litersCtrl.text.replaceAll(',', '.')) ?? 0;
          final total = price * liters;
          final odometerKm = int.tryParse(odometerCtrl.text.trim());

          double areaAvg = 0;
          double saved = 0;
          if (station != null) {
            final mapState = context.read<MapBloc>().state;
            final nearbyStations = mapState is MapLoaded
                ? mapState.stations
                : mapState is MapLoading
                    ? mapState.stations
                    : <GasStation>[];
            final nearbyPrices = nearbyStations
                .where((s) =>
                    s.id != station.id && s.prices.containsKey(selectedFuel))
                .map((s) => s.prices[selectedFuel]!)
                .toList();
            areaAvg = nearbyPrices.isNotEmpty
                ? RealCostCalculator.areaAverage(nearbyPrices)
                : price;
            saved = (areaAvg - price) * liters;
          }

          final needsOdometer = selectedVehicle != null;
          final canSave = liters > 0 &&
              price > 0 &&
              (!needsOdometer || (odometerKm != null && odometerKm > 0));

          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: AppSpace.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SheetHeader(
                      title: 'Registra rifornimento',
                      subtitle: station?.name,
                      onClose: () => Navigator.pop(ctx),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.page),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: AppSpace.xs),
                          if (vehicles.isNotEmpty) ...[
                            DropdownButtonFormField<String?>(
                              value: selectedVehicle?.id,
                              decoration: _fieldDecoration(
                                label: 'Auto',
                                icon: Icons.directions_car_rounded,
                              ),
                              style: AppText.body,
                              items: [
                                ...vehicles.map((v) => DropdownMenuItem(
                                      value: v.id,
                                      child: Text(v.name),
                                    )),
                                const DropdownMenuItem(
                                    value: null,
                                    child: Text('Nessun veicolo')),
                              ],
                              onChanged: (id) {
                                setSheet(() {
                                  selectedVehicle = id == null
                                      ? null
                                      : vehicles.firstWhere((v) => v.id == id);
                                  odometerCtrl.text = selectedVehicle
                                          ?.lastOdometerKm
                                          ?.toString() ??
                                      '';
                                  if (station == null &&
                                      selectedVehicle != null) {
                                    selectedFuel = selectedVehicle!.fuelType;
                                  }
                                });
                              },
                            ),
                            const SizedBox(height: AppSpace.md),
                          ],
                          if (needsOdometer) ...[
                            TextFormField(
                              controller: odometerCtrl,
                              decoration: _fieldDecoration(
                                label: 'Chilometraggio attuale',
                                hint: 'es. 54200',
                                icon: Icons.speed_rounded,
                                suffix: 'km',
                              ),
                              keyboardType: TextInputType.number,
                              style: AppText.body,
                              onChanged: (_) => setSheet(() {}),
                            ),
                            const SizedBox(height: AppSpace.md),
                          ],
                          DropdownButtonFormField<String>(
                            value: selectedFuel,
                            decoration: _fieldDecoration(
                              label: 'Carburante',
                              icon: Icons.local_gas_station_rounded,
                            ),
                            style: AppText.body,
                            items: (station != null
                                    ? station.prices.keys
                                    : AppConstants.fuelTypes)
                                .map((k) => DropdownMenuItem(
                                      value: k,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          FuelDot(fuel: k, size: 10),
                                          const SizedBox(width: AppSpace.xs),
                                          Text(k),
                                        ],
                                      ),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setSheet(() => selectedFuel = v);
                            },
                          ),
                          const SizedBox(height: AppSpace.md),
                          if (station == null) ...[
                            TextFormField(
                              controller: priceCtrl,
                              decoration: _fieldDecoration(
                                label: 'Prezzo al litro',
                                hint: 'es. 1,899',
                                icon: Icons.euro_rounded,
                                suffix: '€/L',
                              ),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              style: AppText.body,
                              onChanged: (_) => setSheet(() {}),
                            ),
                            const SizedBox(height: AppSpace.md),
                          ],
                          TextFormField(
                            controller: litersCtrl,
                            decoration: _fieldDecoration(
                              label: 'Litri riforniti',
                              hint: 'es. 40',
                              icon: Icons.water_drop_rounded,
                              suffix: 'L',
                            ),
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            style: AppText.body,
                            onChanged: (_) => setSheet(() {}),
                          ),
                          const SizedBox(height: AppSpace.md),
                          if (price > 0) ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceMuted,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                              ),
                              child: Column(
                                children: [
                                  _sheetRow('Prezzo al litro',
                                      AppFormat.euroPerLiter(price)),
                                  const SizedBox(height: 6),
                                  _sheetRow('Totale stimato',
                                      AppFormat.money(total),
                                      bold: true),
                                  if (areaAvg > 0 && saved.abs() > 0.01) ...[
                                    const SizedBox(height: 6),
                                    _sheetRow(
                                      saved >= 0
                                          ? 'Risparmio vs zona'
                                          : 'Extra vs zona',
                                      saved >= 0
                                          ? '+ ${AppFormat.money(saved)}'
                                          : '− ${AppFormat.money(saved.abs())}',
                                      color: saved >= 0
                                          ? AppTheme.successColor
                                          : AppTheme.warningColor,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpace.lg),
                          ],
                          PrimaryButton(
                            label: 'Salva rifornimento',
                            icon: Icons.check_rounded,
                            onPressed: canSave
                                ? () {
                                    final log = RefuelingLog(
                                      id: const Uuid().v4(),
                                      userId: authState.userId,
                                      stationId: station?.id ?? '',
                                      stationName: station?.name ?? '',
                                      fuelType: selectedFuel,
                                      pricePerLiter: price,
                                      liters: liters,
                                      totalCost: total,
                                      savedVsArea: saved,
                                      areaAvgPrice: areaAvg,
                                      timestamp: DateTime.now(),
                                      vehicleId: selectedVehicle?.id,
                                      odometerKm: odometerKm,
                                    );
                                    context
                                        .read<DashboardBloc>()
                                        .add(LogRefuelingEvent(log));
                                    if (log.vehicleId != null) {
                                      context
                                          .read<VehicleBloc>()
                                          .add(RefuelingLoggedEvent(log));
                                    }
                                    Navigator.pop(ctx);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Rifornimento registrato — '
                                          '${AppFormat.money(total)}',
                                        ),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                : null,
                          ),
                          if (!canSave) ...[
                            const SizedBox(height: AppSpace.xs),
                            Text(
                              _missingFieldsHint(
                                needsPrice: station == null,
                                needsOdometer: needsOdometer,
                              ),
                              textAlign: TextAlign.center,
                              style: AppText.caption,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

/// Suggerimento mostrato sotto il pulsante disattivato: dice quali campi
/// servono per salvare (solo testo, nessuna logica di validazione).
String _missingFieldsHint({
  required bool needsPrice,
  required bool needsOdometer,
}) {
  final fields = <String>[
    if (needsPrice) 'il prezzo',
    'i litri',
    if (needsOdometer) 'il chilometraggio',
  ];
  final list = fields.length == 1
      ? fields.first
      : '${fields.sublist(0, fields.length - 1).join(', ')} e ${fields.last}';
  return 'Inserisci $list per salvare.';
}

InputDecoration _fieldDecoration({
  required String label,
  required IconData icon,
  String? hint,
  String? suffix,
}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      suffixText: suffix,
      prefixIcon: Icon(icon, size: 20),
    );

Widget _sheetRow(String label, String value,
    {bool bold = false, Color? color}) {
  return Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: bold
              ? AppText.bodyStrong.copyWith(fontSize: 14)
              : AppText.caption,
        ),
      ),
      const SizedBox(width: AppSpace.sm),
      Text(
        value,
        style: AppText.numeric.copyWith(
          fontSize: bold ? 16 : 14,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          color: color ?? AppTheme.textPrimaryColor,
        ),
      ),
    ],
  );
}
