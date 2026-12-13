import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mappa_prezzi_benzina/domain/entities/price_prediction.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/price_prediction_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

class PriceTrendWidget extends StatelessWidget {
  const PriceTrendWidget({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PricePredictionBloc, PricePredictionState>(
      builder: (context, state) {
        if (state.isLoading) {
          return const _TrendLoading();
        }

        final prediction = state.prediction;
        if (prediction == null) return const SizedBox.shrink();

        if (!prediction.hasEnoughData) {
          return const SizedBox.shrink();
        }

        return _trendCard(prediction, state.fuelType ?? '');
      },
    );
  }

  Widget _trendCard(PricePrediction prediction, String fuelType) {
    final config = _trendConfig(prediction.trend);

    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Previsione prezzi',
            subtitle: fuelType.isNotEmpty ? fuelType : null,
            trailing: AppTag(
              label: config.label,
              icon: config.icon,
              tone: config.tone,
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: config.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(Icons.lightbulb_outline_rounded,
                    size: 20, color: config.color),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (prediction.variationPct > 0.1) ...[
                      Text(
                        'Variazione stimata: '
                        '${prediction.trend == PriceTrend.rising ? '+' : '−'}'
                        '${AppFormat.decimal(prediction.variationPct)}%',
                        style: AppText.bodyStrong.copyWith(
                          color: config.color,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      prediction.advice,
                      style: AppText.caption
                          .copyWith(color: AppTheme.textPrimaryColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  _TrendConfig _trendConfig(PriceTrend trend) {
    switch (trend) {
      case PriceTrend.rising:
        return const _TrendConfig(
          icon: Icons.trending_up_rounded,
          label: 'In salita',
          color: AppTheme.errorColor,
          tone: Tone.error,
        );
      case PriceTrend.falling:
        return const _TrendConfig(
          icon: Icons.trending_down_rounded,
          label: 'In calo',
          color: AppTheme.successColor,
          tone: Tone.success,
        );
      case PriceTrend.stable:
        return const _TrendConfig(
          icon: Icons.trending_flat_rounded,
          label: 'Stabile',
          color: AppTheme.primaryColor,
          tone: Tone.primary,
        );
    }
  }
}

/// Contenitore card comune (bianco, angoli 18, ombra leggera).
class _CardShell extends StatelessWidget {
  const _CardShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: AppSpace.md),
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.card,
      ),
      child: child,
    );
  }
}

/// Stato di caricamento: segnaposto con effetto shimmer.
class _TrendLoading extends StatelessWidget {
  const _TrendLoading();

  @override
  Widget build(BuildContext context) {
    return _CardShell(
      child: Row(
        children: [
          const Shimmer(
            child: SkeletonBox(width: 40, height: 40, radius: AppRadius.sm),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Analisi trend prezzi...', style: AppText.caption),
                const SizedBox(height: AppSpace.xs),
                const Shimmer(child: SkeletonBox(width: 160, height: 10)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendConfig {
  final IconData icon;
  final String label;
  final Color color;
  final Tone tone;

  const _TrendConfig({
    required this.icon,
    required this.label,
    required this.color,
    required this.tone,
  });
}
