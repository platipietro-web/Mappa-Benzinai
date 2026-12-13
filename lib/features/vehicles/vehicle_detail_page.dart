import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import 'package:mappa_prezzi_benzina/domain/entities/refueling_log.dart';
import 'package:mappa_prezzi_benzina/domain/entities/vehicle.dart';
import 'package:mappa_prezzi_benzina/domain/entities/vehicle_cost_entry.dart';
import 'package:mappa_prezzi_benzina/domain/entities/vehicle_stats.dart';
import 'package:mappa_prezzi_benzina/features/vehicles/vehicle_bloc.dart';
import 'package:mappa_prezzi_benzina/features/vehicles/vehicles_screen.dart'
    show showVehicleFormSheet;
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/refueling_sheet.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

// ─── Formattazione locale (solo presentazione) ──────────────────────────────

const List<String> _mesi = [
  'gen', 'feb', 'mar', 'apr', 'mag', 'giu',
  'lug', 'ago', 'set', 'ott', 'nov', 'dic',
];

/// Data breve all'italiana: "12 dic 2026" (o "12 dic" senza anno).
String _itDate(DateTime d, {bool withYear = true}) =>
    '${d.day} ${_mesi[d.month - 1]}${withYear ? ' ${d.year}' : ''}';

/// Intero con separatore delle migliaia all'italiana: 123456 → "123.456".
String _thousands(int value) {
  final digits = value.abs().toString();
  final buf = StringBuffer(value < 0 ? '−' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  return buf.toString();
}

/// Importo compatto per i riquadri statistici: senza centesimi sopra i 1.000 €
/// (il dettaglio al centesimo resta nella card "Costi totali").
String _compactMoney(double value) =>
    AppFormat.money(value, decimals: value.abs() >= 1000 ? 0 : 2);

IconData _categoryIcon(VehicleCostCategory c) {
  switch (c) {
    case VehicleCostCategory.insurance:
      return Icons.verified_user_rounded;
    case VehicleCostCategory.roadTax:
      return Icons.account_balance_rounded;
    case VehicleCostCategory.maintenance:
      return Icons.build_rounded;
    case VehicleCostCategory.other:
      return Icons.more_horiz_rounded;
  }
}

Color _categoryColor(VehicleCostCategory c) {
  switch (c) {
    case VehicleCostCategory.insurance:
      return AppTheme.successColor;
    case VehicleCostCategory.roadTax:
      return AppTheme.warningColor;
    case VehicleCostCategory.maintenance:
      return AppTheme.ink;
    case VehicleCostCategory.other:
      return AppTheme.textTertiaryColor;
  }
}

/// Larghezza massima dei contenuti su schermi larghi (web/desktop).
const double _maxContentWidth = 720;

class VehicleDetailPage extends StatelessWidget {
  final String vehicleId;
  const VehicleDetailPage({Key? key, required this.vehicleId}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<VehicleBloc, VehicleState>(
      builder: (context, state) {
        final vehicle = state.vehicleById(vehicleId);
        if (vehicle == null) {
          return Scaffold(
            backgroundColor: AppTheme.backgroundColor,
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.directions_car_filled_rounded,
              title: 'Auto non trovata',
              message: 'Potrebbe essere stata eliminata. '
                  'Torna indietro per vedere le tue auto.',
            ),
          );
        }

        final stats = state.statsByVehicle[vehicleId] ?? const VehicleStats();
        final fuelLogs = state.fuelLogsByVehicle[vehicleId] ?? [];
        final costEntries = state.costEntriesByVehicle[vehicleId] ?? [];

        return Scaffold(
          backgroundColor: AppTheme.backgroundColor,
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Indietro',
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => Navigator.pop(context),
            ),
            actions: [
              IconButton(
                tooltip: 'Modifica auto',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () =>
                    showVehicleFormSheet(context, existing: vehicle),
              ),
              IconButton(
                tooltip: 'Elimina auto',
                icon: const Icon(Icons.delete_outline_rounded,
                    color: AppTheme.errorColor),
                onPressed: () => _confirmDelete(context, vehicle),
              ),
              const SizedBox(width: AppSpace.xs),
            ],
          ),
          // Azioni principali fisse in basso, raggiungibili con il pollice.
          bottomNavigationBar: _DetailActionBar(
            onAddCost: () => _showCostEntryForm(context, vehicle),
            onAddRefuel: () =>
                showRefuelingSheet(context, initialVehicle: vehicle),
          ),
          body: state.isDetailLoading
              ? const _DetailSkeleton()
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final hPad = math.max(
                      AppSpace.page,
                      (constraints.maxWidth - _maxContentWidth) / 2,
                    );
                    return ListView(
                      padding: EdgeInsets.fromLTRB(
                          hPad, AppSpace.xxs, hPad, AppSpace.xl),
                      children: [
                        _VehicleHero(vehicle: vehicle),
                        const SizedBox(height: AppSpace.md),
                        _statGrid(vehicle, stats),
                        const SizedBox(height: 28),
                        const SectionHeader(
                          title: 'Costi totali',
                          subtitle: 'Carburante e spese della tua auto',
                        ),
                        _costBreakdown(stats),
                        const SizedBox(height: 28),
                        const SectionHeader(
                          title: 'Consumo reale',
                          subtitle: "Tra un rifornimento e l'altro, in base ai km",
                        ),
                        _consumptionSection(stats),
                        const SizedBox(height: 28),
                        SectionHeader(
                          title: 'Rifornimenti',
                          subtitle: fuelLogs.isEmpty
                              ? null
                              : fuelLogs.length == 1
                                  ? '1 registrato'
                                  : '${fuelLogs.length} registrati',
                        ),
                        if (fuelLogs.isEmpty)
                          const _EmptySectionCard(
                            icon: Icons.local_gas_station_rounded,
                            title: 'Nessun rifornimento registrato',
                            message: 'Tocca "Rifornimento" qui sotto per '
                                'registrare il primo pieno.',
                          )
                        else
                          _ListCard(
                            children: [
                              for (final log in fuelLogs)
                                _FuelLogRow(log: log),
                            ],
                          ),
                        const SizedBox(height: 28),
                        SectionHeader(
                          title: 'Spese',
                          subtitle: costEntries.isEmpty
                              ? null
                              : costEntries.length == 1
                                  ? '1 registrata'
                                  : '${costEntries.length} registrate',
                        ),
                        if (costEntries.isEmpty)
                          const _EmptySectionCard(
                            icon: Icons.receipt_long_rounded,
                            title: 'Nessuna spesa registrata',
                            message: 'Aggiungi assicurazione, bollo o '
                                'manutenzione con "Spesa".',
                          )
                        else
                          _ListCard(
                            children: [
                              for (final e in costEntries)
                                _CostEntryRow(
                                  entry: e,
                                  onDelete: () => context
                                      .read<VehicleBloc>()
                                      .add(DeleteCostEntryEvent(e)),
                                ),
                            ],
                          ),
                      ],
                    );
                  },
                ),
        );
      },
    );
  }

  void _confirmDelete(BuildContext context, Vehicle vehicle) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.delete_outline_rounded,
            color: AppTheme.errorColor, size: 28),
        title: const Text('Elimina auto'),
        content: Text(
          'Vuoi eliminare "${vehicle.name}"? Rifornimenti e spese collegati '
          'non verranno eliminati dallo storico generale.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annulla'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
              minimumSize: const Size(96, 44),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
              context.read<VehicleBloc>().add(DeleteVehicleEvent(vehicle));
            },
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
  }

  void _showCostEntryForm(BuildContext context, Vehicle vehicle) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BlocProvider.value(
        value: context.read<VehicleBloc>(),
        child: _CostEntryFormSheet(vehicle: vehicle),
      ),
    );
  }

  // ─── Sezioni ───────────────────────────────────────────────────────────────

  Widget _statGrid(Vehicle vehicle, VehicleStats stats) {
    final avg = stats.averageConsumptionL100km;
    final declared = vehicle.declaredConsumptionL100km;
    return _StatGrid(
      children: [
        StatTile(
          icon: Icons.speed_rounded,
          label: 'Consumo medio\nL/100 km',
          value: avg != null ? AppFormat.decimal(avg) : '—',
          color: AppTheme.primaryColor,
          caption:
              declared != null ? 'Dichiarato ${AppFormat.decimal(declared)}' : null,
        ),
        StatTile(
          icon: Icons.account_balance_wallet_rounded,
          label: 'Spesa totale',
          value: _compactMoney(stats.totalCost),
          color: AppTheme.warningColor,
        ),
        StatTile(
          icon: Icons.local_gas_station_rounded,
          label: 'Rifornimenti',
          value: '${stats.refuelingCount}',
          color: AppTheme.successColor,
        ),
        StatTile(
          icon: Icons.water_drop_rounded,
          label: 'Litri acquistati',
          value: '${AppFormat.decimal(stats.totalLitersPurchased)} L',
          color: AppTheme.fuelColor(vehicle.fuelType),
        ),
      ],
    );
  }

  Widget _costBreakdown(VehicleStats stats) {
    final items = [
      _CostItem('Carburante', stats.fuelCost,
          Icons.local_gas_station_rounded, AppTheme.primaryColor),
      _CostItem('Assicurazione', stats.insuranceCost,
          _categoryIcon(VehicleCostCategory.insurance),
          _categoryColor(VehicleCostCategory.insurance)),
      _CostItem('Bollo', stats.roadTaxCost,
          _categoryIcon(VehicleCostCategory.roadTax),
          _categoryColor(VehicleCostCategory.roadTax)),
      _CostItem('Manutenzione', stats.maintenanceCost,
          _categoryIcon(VehicleCostCategory.maintenance),
          _categoryColor(VehicleCostCategory.maintenance)),
      _CostItem('Altro', stats.otherCost,
          _categoryIcon(VehicleCostCategory.other),
          _categoryColor(VehicleCostCategory.other)),
    ];
    final total = stats.totalCost;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (total > 0) ...[
            _CostBar(items: items, total: total),
            const SizedBox(height: AppSpace.sm),
          ],
          for (final item in items) _CostRow(item: item),
          const Divider(height: AppSpace.xl),
          Row(
            children: [
              Expanded(child: Text('Totale', style: AppText.titleSmall)),
              Text(
                AppFormat.money(total),
                style: AppText.priceLarge.copyWith(fontSize: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _consumptionSection(VehicleStats stats) {
    if (stats.consumptionHistory.isEmpty) {
      return const InfoBanner(
        tone: Tone.neutral,
        icon: Icons.speed_rounded,
        message: 'Registra almeno due rifornimenti con chilometraggio per '
            'calcolare il consumo reale.',
      );
    }
    return _ListCard(
      children: [
        for (final s in stats.consumptionHistory.reversed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_itDate(s.fromDate, withYear: false)} → '
                        '${_itDate(s.toDate)}',
                        style: AppText.bodyStrong.copyWith(fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_thousands(s.distanceKm.round())} km percorsi',
                        style: AppText.caption.copyWith(
                          fontFeatures: AppText.numeric.fontFeatures,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: AppFormat.decimal(s.consumptionL100km)),
                      TextSpan(
                        text: ' L/100 km',
                        style: AppText.labelSmall.copyWith(
                          color: AppTheme.textSecondaryColor,
                        ),
                      ),
                    ],
                  ),
                  style: AppText.price.copyWith(fontSize: 16),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ─── Barra azioni in basso ──────────────────────────────────────────────────

class _DetailActionBar extends StatelessWidget {
  final VoidCallback onAddCost;
  final VoidCallback onAddRefuel;

  const _DetailActionBar({required this.onAddCost, required this.onAddRefuel});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppTheme.surfaceColor,
        border: Border(top: BorderSide(color: AppTheme.dividerColor)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.page, AppSpace.sm, AppSpace.page, AppSpace.sm),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxContentWidth),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      onPressed: onAddCost,
                      icon: const Icon(Icons.receipt_long_rounded, size: 20),
                      label: const Text('Spesa'),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    flex: 3,
                    child: PrimaryButton(
                      label: 'Rifornimento',
                      icon: Icons.local_gas_station_rounded,
                      onPressed: onAddRefuel,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Intestazione veicolo ───────────────────────────────────────────────────

class _VehicleHero extends StatelessWidget {
  final Vehicle vehicle;
  const _VehicleHero({required this.vehicle});

  @override
  Widget build(BuildContext context) {
    final plate = vehicle.plate;
    final facts = <(String, String)>[
      if (vehicle.lastOdometerKm != null)
        ('Contachilometri', '${_thousands(vehicle.lastOdometerKm!)} km'),
      if (vehicle.tankSizeLiters != null)
        (
          'Serbatoio',
          '${AppFormat.decimal(vehicle.tankSizeLiters!, decimals: 0)} L'
        ),
      if (vehicle.year != null) ('Anno', '${vehicle.year}'),
    ];
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.primaryColor, AppTheme.primaryDark],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: const Icon(Icons.directions_car_filled_rounded,
                    color: Colors.white, size: 32),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        vehicle.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.headline.copyWith(color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _FuelChip(fuel: vehicle.fuelType),
                        if (plate != null && plate.isNotEmpty)
                          _PlateChip(plate: plate),
                        if (vehicle.isDefault)
                          const _HeroBadge(
                            icon: Icons.star_rounded,
                            label: 'Predefinita',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (facts.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    for (var i = 0; i < facts.length; i++) ...[
                      if (i > 0)
                        VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: Colors.white.withValues(alpha: 0.2),
                        ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                facts[i].$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.labelSmall.copyWith(
                                  color: Colors.white.withValues(alpha: 0.8),
                                ),
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  facts[i].$2,
                                  maxLines: 1,
                                  style: AppText.numeric.copyWith(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Carburante con pallino colorato, su pillola bianca (leggibile sul blu).
class _FuelChip extends StatelessWidget {
  final String fuel;
  const _FuelChip({required this.fuel});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FuelDot(fuel: fuel),
          const SizedBox(width: 6),
          Text(
            fuel,
            style: AppText.labelSmall.copyWith(
              color: AppTheme.textPrimaryColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Targa in stile "piastrina" (banda blu a sinistra, testo maiuscolo).
class _PlateChip extends StatelessWidget {
  final String plate;
  const _PlateChip({required this.plate});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Targa $plate',
      excludeSemantics: true,
      child: Container(
        height: 24,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppTheme.surfaceColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 6, color: AppTheme.primaryColor),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: Center(
                child: Text(
                  plate.toUpperCase(),
                  style: AppText.numeric.copyWith(
                    fontSize: 11.5,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  const _HeroBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(label, style: AppText.labelSmall.copyWith(color: Colors.white)),
        ],
      ),
    );
  }
}

// ─── Griglia statistiche ────────────────────────────────────────────────────

/// 2 colonne sul telefono, 4 su schermi larghi; riquadri della stessa altezza.
class _StatGrid extends StatelessWidget {
  final List<Widget> children;
  const _StatGrid({required this.children});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 600 ? 4 : 2;
        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += cols) {
          if (i > 0) rows.add(const SizedBox(height: AppSpace.sm));
          rows.add(IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = 0; j < cols; j++) ...[
                  if (j > 0) const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: i + j < children.length
                        ? children[i + j]
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ));
        }
        return Column(children: rows);
      },
    );
  }
}

// ─── Costi ──────────────────────────────────────────────────────────────────

class _CostItem {
  final String label;
  final double amount;
  final IconData icon;
  final Color color;
  const _CostItem(this.label, this.amount, this.icon, this.color);
}

/// Barra orizzontale con la composizione della spesa (solo visiva: gli
/// importi sono scritti nelle righe sotto).
class _CostBar extends StatelessWidget {
  final List<_CostItem> items;
  final double total;
  const _CostBar({required this.items, required this.total});

  @override
  Widget build(BuildContext context) {
    final parts = items.where((i) => i.amount > 0).toList();
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: SizedBox(
          height: 10,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var k = 0; k < parts.length; k++) ...[
                if (k > 0) const SizedBox(width: 2),
                Expanded(
                  flex: math.max(1, (parts[k].amount / total * 1000).round()),
                  child: ColoredBox(color: parts[k].color),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CostRow extends StatelessWidget {
  final _CostItem item;
  const _CostRow({required this.item});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: item.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(item.icon, size: 17, color: item.color),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: Text(item.label, style: AppText.body)),
          Text(
            AppFormat.money(item.amount),
            style: AppText.numeric.copyWith(
              fontSize: 14.5,
              color: item.amount > 0
                  ? AppTheme.textPrimaryColor
                  : AppTheme.textTertiaryColor,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Liste (rifornimenti, spese, consumi) ───────────────────────────────────

/// Card bianca con righe separate da un divisore sottile.
class _ListCard extends StatelessWidget {
  final List<Widget> children;
  const _ListCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: AppSpace.xxs),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _EmptySectionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const _EmptySectionCard({
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: EmptyState(
        compact: true,
        icon: icon,
        title: title,
        message: message,
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _IconTile({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Icon(icon, size: 20, color: color),
    );
  }
}

class _FuelLogRow extends StatelessWidget {
  final RefuelingLog log;
  const _FuelLogRow({required this.log});

  @override
  Widget build(BuildContext context) {
    final details = '${AppFormat.decimal(log.liters)} L · '
        '${AppFormat.euroPerLiter(log.pricePerLiter)}/L';
    final station = log.stationName.trim();
    final extra = [
      if (log.odometerKm != null) '${_thousands(log.odometerKm!)} km',
      if (station.isNotEmpty) station,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Row(
        children: [
          _IconTile(
            icon: Icons.local_gas_station_rounded,
            color: AppTheme.fuelColor(log.fuelType),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_itDate(log.timestamp), style: AppText.bodyStrong),
                const SizedBox(height: 2),
                Text(
                  details,
                  style: AppText.caption.copyWith(
                    fontFeatures: AppText.numeric.fontFeatures,
                  ),
                ),
                if (extra.isNotEmpty)
                  Text(
                    extra,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption.copyWith(
                      color: AppTheme.textTertiaryColor,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Text(
            AppFormat.money(log.totalCost),
            style: AppText.price.copyWith(fontSize: 16),
          ),
        ],
      ),
    );
  }
}

class _CostEntryRow extends StatelessWidget {
  final VehicleCostEntry entry;
  final VoidCallback onDelete;
  const _CostEntryRow({required this.entry, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final note = entry.note;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          _IconTile(
            icon: _categoryIcon(entry.category),
            color: _categoryColor(entry.category),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.category.label, style: AppText.bodyStrong),
                const SizedBox(height: 2),
                Text(
                  note != null && note.isNotEmpty
                      ? '${_itDate(entry.date)} · $note'
                      : _itDate(entry.date),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.xs),
          Text(
            AppFormat.money(entry.amount),
            style: AppText.price.copyWith(fontSize: 16),
          ),
          IconButton(
            tooltip: 'Elimina spesa',
            icon: const Icon(Icons.delete_outline_rounded,
                size: 20, color: AppTheme.errorColor),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

// ─── Caricamento ────────────────────────────────────────────────────────────

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: "Caricamento dei dati dell'auto",
      child: LayoutBuilder(
        builder: (context, constraints) {
          final hPad = math.max(
            AppSpace.page,
            (constraints.maxWidth - _maxContentWidth) / 2,
          );
          return ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(hPad, AppSpace.xxs, hPad, AppSpace.xl),
            children: const [
              Shimmer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(height: 160, radius: AppRadius.xl),
                    SizedBox(height: AppSpace.md),
                    Row(
                      children: [
                        Expanded(
                            child: SkeletonBox(height: 110, radius: AppRadius.lg)),
                        SizedBox(width: AppSpace.sm),
                        Expanded(
                            child: SkeletonBox(height: 110, radius: AppRadius.lg)),
                      ],
                    ),
                    SizedBox(height: AppSpace.sm),
                    Row(
                      children: [
                        Expanded(
                            child: SkeletonBox(height: 110, radius: AppRadius.lg)),
                        SizedBox(width: AppSpace.sm),
                        Expanded(
                            child: SkeletonBox(height: 110, radius: AppRadius.lg)),
                      ],
                    ),
                    SizedBox(height: 28),
                    SkeletonBox(width: 140, height: 18),
                    SizedBox(height: AppSpace.sm),
                    SkeletonBox(height: 220, radius: AppRadius.lg),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─── Form nuova spesa ───────────────────────────────────────────────────────

class _CostEntryFormSheet extends StatefulWidget {
  final Vehicle vehicle;
  const _CostEntryFormSheet({required this.vehicle});

  @override
  State<_CostEntryFormSheet> createState() => _CostEntryFormSheetState();
}

class _CostEntryFormSheetState extends State<_CostEntryFormSheet> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  VehicleCostCategory _category = VehicleCostCategory.insurance;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _save() {
    final authState = context.read<AuthBloc>().state;
    if (authState is! Authenticated) return;
    final amount = double.tryParse(_amountCtrl.text.replaceAll(',', '.'));
    if (amount == null || amount <= 0) return;

    final entry = VehicleCostEntry(
      id: const Uuid().v4(),
      vehicleId: widget.vehicle.id,
      userId: authState.userId,
      category: _category,
      amount: amount,
      date: _date,
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      createdAt: DateTime.now(),
    );
    context.read<VehicleBloc>().add(AddCostEntryEvent(entry));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SheetHeader(
                title: 'Nuova spesa',
                subtitle: widget.vehicle.name,
                onClose: () => Navigator.pop(context),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.page, AppSpace.xs, AppSpace.page, AppSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Categoria',
                      style: AppText.label
                          .copyWith(color: AppTheme.textSecondaryColor),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Wrap(
                      spacing: AppSpace.xs,
                      runSpacing: AppSpace.xs,
                      children: [
                        for (final c in VehicleCostCategory.values)
                          ChoiceChip(
                            // Selezionato: spunta al posto dell'icona (non
                            // solo colore).
                            showCheckmark: false,
                            avatar: Icon(
                              _category == c
                                  ? Icons.check_rounded
                                  : _categoryIcon(c),
                              size: 18,
                              color: _category == c
                                  ? AppTheme.primaryColor
                                  : _categoryColor(c),
                            ),
                            label: Text(c.label),
                            selected: _category == c,
                            onSelected: (_) => setState(() => _category = c),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.lg),
                    TextFormField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      style: AppText.bodyStrong.copyWith(
                        fontFeatures: AppText.numeric.fontFeatures,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Importo',
                        hintText: 'es. 350',
                        prefixIcon: Icon(Icons.euro_rounded),
                        suffixText: '€',
                      ),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    InkWell(
                      onTap: _pickDate,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Data',
                          prefixIcon: Icon(Icons.event_rounded),
                          suffixIcon: Icon(Icons.expand_more_rounded),
                        ),
                        child: Text(_itDate(_date), style: AppText.body),
                      ),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    TextFormField(
                      controller: _noteCtrl,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Nota (opzionale)',
                        hintText: 'es. Tagliando 40.000 km',
                        prefixIcon: Icon(Icons.notes_rounded),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xl),
                    PrimaryButton(
                      label: 'Salva spesa',
                      icon: Icons.check_rounded,
                      onPressed: _save,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
