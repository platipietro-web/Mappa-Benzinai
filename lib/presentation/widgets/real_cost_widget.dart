import 'package:flutter/material.dart';
import 'package:mappa_prezzi_benzina/core/services/real_cost_calculator.dart';
import 'package:mappa_prezzi_benzina/domain/entities/real_cost_result.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

class RealCostWidget extends StatelessWidget {
  final double distanceKm;
  final double fuelPrice;
  final double areaAvgPrice;
  final double consumption; // L/100km dichiarato dal veicolo
  final double tankSize; // litri
  final String vehicleLabel;
  final String fuelType;

  const RealCostWidget({
    Key? key,
    required this.distanceKm,
    required this.fuelPrice,
    required this.areaAvgPrice,
    required this.consumption,
    required this.tankSize,
    required this.vehicleLabel,
    required this.fuelType,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (distanceKm <= 0 || areaAvgPrice <= 0) return const SizedBox.shrink();

    final result = RealCostCalculator.calculate(
      distanceKm: distanceKm,
      fuelPrice: fuelPrice,
      areaAvgPrice: areaAvgPrice,
      consumption: consumption,
      tankSize: tankSize,
    );

    final roundTripKm = distanceKm * 2;

    final isWorth = result.isWorthIt;

    return Container(
      margin: const EdgeInsets.only(top: AppSpace.md),
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Intestazione ──────────────────────────────────────────────────
          SectionHeader(
            title: 'Stima costo reale',
            subtitle: vehicleLabel.isNotEmpty ? vehicleLabel : null,
            padding: const EdgeInsets.only(bottom: AppSpace.xs),
            trailing: AppTag(
              label: isWorth ? 'Conviene' : 'Valuta bene',
              icon: isWorth
                  ? Icons.check_circle_rounded
                  : Icons.info_outline_rounded,
              tone: isWorth ? Tone.success : Tone.warning,
            ),
          ),
          // ── Ipotesi di calcolo ─────────────────────────────────────────────
          Text(
            '$fuelType · ${AppFormat.decimal(consumption)} L/100 km'
            ' · serbatoio ${AppFormat.decimal(tankSize, decimals: 0)} L'
            ' · distanza ${AppFormat.distance(distanceKm)}',
            style: AppText.caption.copyWith(fontSize: 12.5),
          ),
          const SizedBox(height: AppSpace.sm),
          const Divider(),
          const SizedBox(height: AppSpace.sm),
          // ── Righe dettaglio ────────────────────────────────────────────────
          _row(
            'Costo per arrivare qui (A/R ~${AppFormat.decimal(roundTripKm)} km)',
            AppFormat.money(result.tripFuelCost),
          ),
          const SizedBox(height: AppSpace.xs),
          _row(
            'Prezzo $fuelType listato',
            '${AppFormat.price(result.listedPrice)} €/L',
          ),
          const SizedBox(height: AppSpace.xs),
          _row(
            'Prezzo effettivo (tragitto incluso)',
            '${AppFormat.price(result.effectivePrice)} €/L',
            bold: true,
          ),
          const SizedBox(height: AppSpace.md),
          _savingRow(result),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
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
            fontSize: bold ? 15 : 14,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _savingRow(RealCostResult result) {
    final saving = result.netSaving;
    final isPositive = saving > 0;
    final color = isPositive ? AppTheme.successColor : AppTheme.warningColor;
    final background =
        isPositive ? AppTheme.successSoft : AppTheme.warningSoft;
    final label = isPositive
        ? 'Risparmio netto sul pieno (vs media zona)'
        : 'Costo aggiuntivo sul pieno (vs media zona)';
    final value = isPositive
        ? '+ ${AppFormat.money(saving)}'
        : '− ${AppFormat.money(saving.abs())}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(
            isPositive ? Icons.savings_rounded : Icons.trending_up_rounded,
            size: 20,
            color: color,
          ),
          const SizedBox(width: AppSpace.xs),
          Expanded(
            child: Text(
              label,
              style: AppText.label.copyWith(color: color),
            ),
          ),
          const SizedBox(width: AppSpace.xs),
          Text(
            value,
            style: AppText.price.copyWith(fontSize: 16, color: color),
          ),
        ],
      ),
    );
  }
}
