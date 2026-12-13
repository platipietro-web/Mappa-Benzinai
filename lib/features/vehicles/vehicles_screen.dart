import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import 'package:mappa_prezzi_benzina/core/constants/app_constants.dart';
import 'package:mappa_prezzi_benzina/domain/entities/vehicle.dart';
import 'package:mappa_prezzi_benzina/domain/entities/vehicle_stats.dart';
import 'package:mappa_prezzi_benzina/features/vehicles/vehicle_bloc.dart';
import 'package:mappa_prezzi_benzina/features/vehicles/vehicle_detail_page.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/refueling_sheet.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

/// Larghezza massima dei contenuti su schermi larghi (web/desktop).
const double _maxContentWidth = 640;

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

class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({Key? key}) : super(key: key);

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends State<VehiclesScreen> {
  @override
  void initState() {
    super.initState();
    // Rete di sicurezza: se il caricamento avviato dal listener globale in
    // main.dart (alla transizione ad Authenticated) fallisce silenziosamente
    // per un errore di rete/permessi transitorio subito dopo un reload della
    // pagina, qui riproviamo appena questa scheda viene costruita, evitando
    // che l'utente resti bloccato con la sezione Auto vuota nonostante il
    // login sia ancora valido.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final authState = context.read<AuthBloc>().state;
      if (authState is Authenticated && !authState.isAnonymous) {
        context.read<VehicleBloc>().add(LoadVehiclesEvent(authState.userId));
      }
    });
  }

  Future<void> _refresh(BuildContext context) async {
    final authState = context.read<AuthBloc>().state;
    if (authState is Authenticated && !authState.isAnonymous) {
      context.read<VehicleBloc>().add(LoadVehiclesEvent(authState.userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final isLoggedIn = authState is Authenticated && !authState.isAnonymous;

    if (!isLoggedIn) return const _GuestVehiclesView();

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Le tue auto'),
      ),
      // "Aggiungi auto" sempre a portata di pollice; nascosto solo nello stato
      // vuoto, dove lo stesso comando è il pulsante principale della pagina.
      floatingActionButton: BlocBuilder<VehicleBloc, VehicleState>(
        buildWhen: (prev, next) =>
            prev.isLoading != next.isLoading ||
            prev.vehicles.isEmpty != next.vehicles.isEmpty,
        builder: (context, state) {
          final show = state.isLoading || state.vehicles.isNotEmpty;
          return AnimatedSwitcher(
            duration: AppDurations.medium,
            transitionBuilder: (child, animation) =>
                ScaleTransition(scale: animation, child: child),
            child: show
                ? FloatingActionButton.extended(
                    key: const ValueKey('add_vehicle_fab'),
                    // Tag univoco: le altre schede dell'IndexedStack possono
                    // avere un proprio FAB con il tag di default.
                    heroTag: 'add_vehicle_fab',
                    tooltip: 'Aggiungi auto',
                    onPressed: () => showVehicleFormSheet(context),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Aggiungi auto'),
                  )
                : const SizedBox.shrink(key: ValueKey('no_fab')),
          );
        },
      ),
      body: BlocBuilder<VehicleBloc, VehicleState>(
        builder: (context, state) {
          if (state.isLoading) {
            return const _VehiclesSkeleton();
          }
          if (state.vehicles.isEmpty) {
            return RefreshIndicator(
              onRefresh: () => _refresh(context),
              child: LayoutBuilder(
                builder: (context, constraints) => ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(
                      height: constraints.maxHeight,
                      child: EmptyState(
                        icon: Icons.directions_car_filled_rounded,
                        title: 'Aggiungi la tua prima auto',
                        message: 'Registra i rifornimenti per vedere quanto '
                            'spendi e quanto consuma davvero, oltre ai costi di '
                            'assicurazione, bollo e manutenzione.',
                        primaryLabel: 'Aggiungi auto',
                        primaryIcon: Icons.add_rounded,
                        onPrimary: () => showVehicleFormSheet(context),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () => _refresh(context),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final hPad = math.max(
                  AppSpace.page,
                  (constraints.maxWidth - _maxContentWidth) / 2,
                );
                return ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  // Spazio in fondo per non coprire l'ultima card con il FAB.
                  padding: EdgeInsets.fromLTRB(hPad, AppSpace.xxs, hPad, 104),
                  itemCount: state.vehicles.length + 1,
                  itemBuilder: (ctx, i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.md),
                        child: Text(
                          "Tocca un'auto per vedere consumi, rifornimenti e spese.",
                          style: AppText.caption,
                        ),
                      );
                    }
                    final vehicle = state.vehicles[i - 1];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.sm),
                      child: _VehicleCard(
                        vehicle: vehicle,
                        stats: state.statsByVehicle[vehicle.id],
                      ),
                    );
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ─── Caricamento ────────────────────────────────────────────────────────────

class _VehiclesSkeleton extends StatelessWidget {
  const _VehiclesSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Caricamento delle tue auto',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final hPad = math.max(
            AppSpace.page,
            (constraints.maxWidth - _maxContentWidth) / 2,
          );
          return ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(hPad, AppSpace.xs, hPad, AppSpace.xl),
            children: [
              for (var i = 0; i < 3; i++)
                const Padding(
                  padding: EdgeInsets.only(bottom: AppSpace.sm),
                  child: SkeletonCard(height: 176),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ─── Ospite (non loggato) ───────────────────────────────────────────────────

class _GuestVehiclesView extends StatelessWidget {
  const _GuestVehiclesView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Auto'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.page, 0, AppSpace.page, AppSpace.xl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const EmptyState(
                        icon: Icons.directions_car_filled_rounded,
                        title: 'Il tuo garage digitale',
                        message: 'Accedi per gestire le tue auto e tenere '
                            'tutto sotto controllo, pieno dopo pieno.',
                      ),
                      const AppCard(
                        padding: EdgeInsets.symmetric(
                          horizontal: AppSpace.md,
                          vertical: AppSpace.xs,
                        ),
                        child: Column(
                          children: [
                            _BenefitRow(
                              icon: Icons.local_gas_station_rounded,
                              color: AppTheme.primaryColor,
                              title: 'Rifornimenti in un tocco',
                              message:
                                  'Registra litri, prezzo e chilometri a ogni pieno.',
                            ),
                            _BenefitRow(
                              icon: Icons.speed_rounded,
                              color: AppTheme.successColor,
                              title: 'Consumo reale',
                              message:
                                  'Scopri quanto consuma davvero la tua auto.',
                            ),
                            _BenefitRow(
                              icon: Icons.receipt_long_rounded,
                              color: AppTheme.warningColor,
                              title: 'Tutte le spese',
                              message:
                                  'Assicurazione, bollo e manutenzione in un solo posto.',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpace.xl),
                      PrimaryButton(
                        label: 'Accedi',
                        icon: Icons.login_rounded,
                        onPressed: () {
                          Navigator.of(context).popUntil((r) => r.isFirst);
                          context.read<AuthBloc>().add(const SignOutEvent());
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Riga "vantaggio" della vista ospite: icona tinta + titolo + frase.
class _BenefitRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;

  const _BenefitRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.bodyStrong),
                Text(message, style: AppText.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Card veicolo ───────────────────────────────────────────────────────────

class _VehicleCard extends StatelessWidget {
  final Vehicle vehicle;

  /// Statistiche già presenti nello stato (dopo aver aperto il dettaglio o
  /// registrato un rifornimento); null se non ancora calcolate.
  final VehicleStats? stats;

  const _VehicleCard({required this.vehicle, this.stats});

  /// Fino a 3 numeri chiave, solo tra quelli già disponibili.
  List<_MiniStat> _metrics() {
    final out = <_MiniStat>[];
    final real = stats?.averageConsumptionL100km;
    final declared = vehicle.declaredConsumptionL100km;
    if (real != null) {
      out.add(_MiniStat(AppFormat.decimal(real), 'L/100km', 'Reale'));
    } else if (declared != null) {
      out.add(_MiniStat(AppFormat.decimal(declared), 'L/100km', 'Dichiarato'));
    }
    if (vehicle.lastOdometerKm != null) {
      out.add(
          _MiniStat(_thousands(vehicle.lastOdometerKm!), 'km', 'Chilometri'));
    }
    if (stats != null) {
      out.add(_MiniStat(
          AppFormat.money(stats!.totalCost, decimals: 0), '', 'Spesa totale'));
    } else if (vehicle.tankSizeLiters != null) {
      out.add(_MiniStat(
          AppFormat.decimal(vehicle.tankSizeLiters!, decimals: 0),
          'L',
          'Serbatoio'));
    }
    return out.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final plate = vehicle.plate;
    final metrics = _metrics();
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () {
        context.read<VehicleBloc>().add(LoadVehicleDetailEvent(vehicle.id));
        Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => VehicleDetailPage(vehicleId: vehicle.id)),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.md, AppSpace.md, AppSpace.xs, 0),
            child: Row(
              children: [
                _VehicleAvatar(fuelType: vehicle.fuelType),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        vehicle.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.titleSmall.copyWith(fontSize: 17),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: AppSpace.sm,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FuelDot(fuel: vehicle.fuelType),
                              const SizedBox(width: 6),
                              Text(
                                vehicle.fuelType,
                                style: AppText.caption.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          if (plate != null && plate.isNotEmpty)
                            _PlateChip(plate: plate),
                          if (vehicle.isDefault)
                            const AppTag(
                              label: 'Predefinita',
                              icon: Icons.star_rounded,
                              tone: Tone.primary,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    color: AppTheme.textTertiaryColor),
              ],
            ),
          ),
          if (metrics.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.md, AppSpace.md, AppSpace.md, 0),
              child: _MiniStatsStrip(items: metrics),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.xxs, AppSpace.xxs, AppSpace.xxs, AppSpace.xxs),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: () =>
                      showRefuelingSheet(context, initialVehicle: vehicle),
                  icon: const Icon(Icons.local_gas_station_rounded, size: 20),
                  label: const Text('Registra rifornimento'),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded,
                      color: AppTheme.errorColor),
                  tooltip: 'Elimina auto',
                  onPressed: () => _confirmDeleteVehicle(context, vehicle),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Riquadro con l'icona dell'auto, tinto con il colore del carburante.
class _VehicleAvatar extends StatelessWidget {
  final String fuelType;

  const _VehicleAvatar({required this.fuelType});

  static const double size = 52;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.fuelColor(fuelType);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(
        Icons.directions_car_filled_rounded,
        color: color,
        size: size * 0.52,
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

class _MiniStat {
  final String value;
  final String unit;
  final String label;
  const _MiniStat(this.value, this.unit, this.label);
}

/// Striscia di mini statistiche (valore grande + etichetta) nella card.
class _MiniStatsStrip extends StatelessWidget {
  final List<_MiniStat> items;
  const _MiniStatsStrip({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0)
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  indent: 4,
                  endIndent: 4,
                  color: AppTheme.borderColor,
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: items[i].value),
                              if (items[i].unit.isNotEmpty)
                                TextSpan(
                                  text: ' ${items[i].unit}',
                                  style: AppText.labelSmall.copyWith(
                                    color: AppTheme.textSecondaryColor,
                                  ),
                                ),
                            ],
                          ),
                          maxLines: 1,
                          style: AppText.numeric.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        items[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.labelSmall.copyWith(
                          fontWeight: FontWeight.w600,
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
    );
  }
}

void _confirmDeleteVehicle(BuildContext context, Vehicle vehicle) {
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
            context.read<VehicleBloc>().add(DeleteVehicleEvent(vehicle));
          },
          child: const Text('Elimina'),
        ),
      ],
    ),
  );
}

// ─── Form aggiunta / modifica auto ──────────────────────────────────────────

void showVehicleFormSheet(BuildContext context, {Vehicle? existing}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => BlocProvider.value(
      value: context.read<VehicleBloc>(),
      child: _VehicleFormSheet(existing: existing),
    ),
  );
}

class _VehicleFormSheet extends StatefulWidget {
  final Vehicle? existing;
  const _VehicleFormSheet({this.existing});

  @override
  State<_VehicleFormSheet> createState() => _VehicleFormSheetState();
}

class _VehicleFormSheetState extends State<_VehicleFormSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _plateCtrl;
  late final TextEditingController _consumoCtrl;
  late final TextEditingController _serbatoioCtrl;
  late String _fuelType;

  @override
  void initState() {
    super.initState();
    final v = widget.existing;
    _nameCtrl = TextEditingController(text: v?.name ?? '');
    _plateCtrl = TextEditingController(text: v?.plate ?? '');
    // Valori iniziali con la virgola decimale: _save accetta sia "," che ".".
    _consumoCtrl = TextEditingController(
        text: (v?.declaredConsumptionL100km?.toStringAsFixed(1) ?? '10.0')
            .replaceAll('.', ','));
    _serbatoioCtrl = TextEditingController(
        text: v?.tankSizeLiters?.toStringAsFixed(0) ?? '50');
    _fuelType = v?.fuelType ?? AppConstants.fuelTypes.first;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _plateCtrl.dispose();
    _consumoCtrl.dispose();
    _serbatoioCtrl.dispose();
    super.dispose();
  }

  void _save(BuildContext context) {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final authState = context.read<AuthBloc>().state;
    if (authState is! Authenticated) return;

    final consumo =
        double.tryParse(_consumoCtrl.text.replaceAll(',', '.')) ?? 10.0;
    final serbatoio =
        double.tryParse(_serbatoioCtrl.text.replaceAll(',', '.')) ?? 50.0;
    final plate = _plateCtrl.text.trim();
    final vehicles = context.read<VehicleBloc>().state.vehicles;

    final vehicle = Vehicle(
      id: widget.existing?.id ?? const Uuid().v4(),
      userId: authState.userId,
      name: name,
      plate: plate.isEmpty ? null : plate,
      fuelType: _fuelType,
      tankSizeLiters: serbatoio.clamp(10.0, 200.0),
      declaredConsumptionL100km: consumo.clamp(1.0, 40.0),
      lastOdometerKm: widget.existing?.lastOdometerKm,
      isDefault: widget.existing?.isDefault ?? vehicles.isEmpty,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );

    if (widget.existing != null) {
      context.read<VehicleBloc>().add(UpdateVehicleEvent(vehicle));
    } else {
      context.read<VehicleBloc>().add(AddVehicleEvent(vehicle));
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    // Se il carburante salvato non è tra quelli proposti lo mostriamo comunque,
    // così la scelta attuale resta visibile e selezionata.
    final fuelOptions = [
      ...AppConstants.fuelTypes,
      if (!AppConstants.fuelTypes.contains(_fuelType)) _fuelType,
    ];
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
                title: isEdit ? 'Modifica auto' : 'Nuova auto',
                subtitle: isEdit
                    ? 'Aggiorna i dati della tua auto.'
                    : 'Serve solo il nome: il resto puoi cambiarlo quando vuoi.',
                onClose: () => Navigator.pop(context),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.page, AppSpace.xs, AppSpace.page, AppSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: _nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Nome auto',
                        hintText: 'es. Fiat Panda',
                        prefixIcon: Icon(Icons.directions_car_outlined),
                      ),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    TextFormField(
                      controller: _plateCtrl,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Targa (opzionale)',
                        hintText: 'es. AB123CD',
                        prefixIcon: Icon(Icons.pin_outlined),
                      ),
                    ),
                    const SizedBox(height: AppSpace.lg),
                    Text(
                      'Carburante',
                      style: AppText.label
                          .copyWith(color: AppTheme.textSecondaryColor),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Wrap(
                      spacing: AppSpace.xs,
                      runSpacing: AppSpace.xs,
                      children: [
                        for (final t in fuelOptions)
                          ChoiceChip(
                            // Selezionato: spunta al posto del pallino (non
                            // solo colore); altrimenti il pallino del carburante.
                            showCheckmark: false,
                            avatar: _fuelType == t
                                ? const Icon(Icons.check_rounded,
                                    size: 18, color: AppTheme.primaryColor)
                                : FuelDot(fuel: t, size: 10),
                            label: Text(t),
                            selected: _fuelType == t,
                            onSelected: (_) => setState(() => _fuelType = t),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.lg),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _consumoCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            style: AppText.body.copyWith(
                              fontFeatures: AppText.numeric.fontFeatures,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Consumo dichiarato',
                              hintText: 'es. 7,5',
                              suffixText: 'L/100km',
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: TextFormField(
                            controller: _serbatoioCtrl,
                            keyboardType: TextInputType.number,
                            style: AppText.body.copyWith(
                              fontFeatures: AppText.numeric.fontFeatures,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Serbatoio',
                              hintText: 'es. 50',
                              suffixText: 'litri',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xl),
                    PrimaryButton(
                      label: isEdit ? 'Aggiorna' : 'Aggiungi',
                      icon: isEdit ? Icons.check_rounded : Icons.add_rounded,
                      onPressed: () => _save(context),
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
