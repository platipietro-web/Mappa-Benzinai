import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mappa_prezzi_benzina/domain/entities/dashboard_stats.dart';
import 'package:mappa_prezzi_benzina/features/vehicles/vehicle_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/dashboard_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

/// Larghezza massima dei contenuti su schermi larghi.
const double _kMaxContentWidth = 720;

class DashboardPage extends StatelessWidget {
  const DashboardPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Indietro',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('La tua dashboard'),
      ),
      body: BlocBuilder<DashboardBloc, DashboardState>(
        builder: (context, state) {
          if (state.isLoading) {
            return const _DashboardSkeleton();
          }

          final stats = state.stats;

          if (!stats.hasData) {
            return _emptyState();
          }

          final vehicleName =
              context.watch<VehicleBloc>().state.defaultVehicle?.name ?? '';

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.page, AppSpace.xs, AppSpace.page, AppSpace.xxl),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _kMaxContentWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(
                      title: 'Riepilogo',
                      trailing: vehicleName.isNotEmpty
                          ? Flexible(
                              child: AppTag(
                                label: vehicleName,
                                icon: Icons.directions_car_rounded,
                              ),
                            )
                          : null,
                    ),
                    _kpiGrid(stats),
                    if (stats.monthlyHistory.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.xl),
                      const SectionHeader(
                        title: 'Spesa mensile',
                        subtitle: 'Ultimi 6 mesi',
                      ),
                      _BarChart(monthlyHistory: stats.monthlyHistory),
                    ],
                    if (stats.avgPriceChosen != 0) ...[
                      const SizedBox(height: AppSpace.xl),
                      const SectionHeader(title: 'Prezzi medi'),
                      _priceComparison(stats),
                    ],
                    if (stats.topSuggestion != null) ...[
                      const SizedBox(height: AppSpace.xl),
                      _suggestionCard(stats.topSuggestion!),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ─── Empty state ───────────────────────────────────────────────────────────

  Widget _emptyState() {
    return const EmptyState(
      icon: Icons.bar_chart_rounded,
      title: 'Nessun dato ancora',
      message:
          'Registra il tuo primo rifornimento aprendo il dettaglio di un distributore.',
    );
  }

  // ─── KPI ───────────────────────────────────────────────────────────────────

  Widget _kpiGrid(DashboardStats stats) {
    final saved = stats.totalSaved;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SpendHero(totalSpent: stats.totalSpent),
        const SizedBox(height: AppSpace.sm),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: StatTile(
                  icon: Icons.local_gas_station_rounded,
                  label: 'Rifornimenti',
                  value: '${stats.refuelingCount}',
                  color: AppTheme.primaryColor,
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: StatTile(
                  icon: Icons.savings_rounded,
                  label: 'Risparmiato',
                  value: AppFormat.money(saved, decimals: 0),
                  color: saved >= 0
                      ? AppTheme.successColor
                      : AppTheme.warningColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Price comparison ──────────────────────────────────────────────────────

  Widget _priceComparison(DashboardStats stats) {
    if (stats.avgPriceChosen == 0) return const SizedBox.shrink();

    final diff = stats.avgPriceArea - stats.avgPriceChosen;
    final isBelow = diff > 0;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _comparisonRow(
            Icons.local_gas_station_rounded,
            'Prezzo medio scelto',
            '${AppFormat.euroPerLiter(stats.avgPriceChosen)}/L',
            AppTheme.primaryColor,
          ),
          const Divider(height: AppSpace.md),
          _comparisonRow(
            Icons.place_rounded,
            'Prezzo medio zona',
            '${AppFormat.euroPerLiter(stats.avgPriceArea)}/L',
            AppTheme.textSecondaryColor,
          ),
          if (stats.avgPriceArea > 0) ...[
            const SizedBox(height: AppSpace.sm),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm, vertical: 10),
              decoration: BoxDecoration(
                color: isBelow ? AppTheme.successSoft : AppTheme.warningSoft,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Row(
                children: [
                  Icon(
                    isBelow
                        ? Icons.trending_down_rounded
                        : Icons.trending_up_rounded,
                    size: 20,
                    color: isBelow
                        ? AppTheme.successColor
                        : AppTheme.warningColor,
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: Text(
                      isBelow
                          ? 'Stai pagando meno della media'
                          : 'Stai pagando più della media',
                      style: AppText.label.copyWith(
                        color: AppTheme.textPrimaryColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Text(
                    isBelow
                        ? '− ${AppFormat.euroPerLiter(diff.abs())}/L'
                        : '+ ${AppFormat.euroPerLiter(diff.abs())}/L',
                    style: AppText.numeric.copyWith(
                      fontSize: 14,
                      color: isBelow
                          ? AppTheme.successColor
                          : AppTheme.warningColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _comparisonRow(
      IconData icon, String label, String value, Color accent) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              label,
              style: AppText.body.copyWith(color: AppTheme.textSecondaryColor),
            ),
          ),
          Text(value, style: AppText.price.copyWith(fontSize: 16)),
        ],
      ),
    );
  }

  // ─── Suggestion card ───────────────────────────────────────────────────────

  Widget _suggestionCard(String suggestion) {
    return InfoBanner(
      tone: Tone.primary,
      icon: Icons.lightbulb_rounded,
      title: 'Suggerimento',
      message: suggestion,
    );
  }
}

// ─── Spesa totale in evidenza ─────────────────────────────────────────────────

class _SpendHero extends StatelessWidget {
  const _SpendHero({required this.totalSpent});

  final double totalSpent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.ink, AppTheme.primaryDark],
        ),
        boxShadow: AppShadows.card,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Spesa totale',
                  style: AppText.label.copyWith(
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    AppFormat.money(totalSpent, decimals: 0),
                    style: AppText.priceLarge.copyWith(
                      color: Colors.white,
                      fontSize: 32,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: const Icon(Icons.euro_rounded, color: Colors.white, size: 24),
          ),
        ],
      ),
    );
  }
}

// ─── Caricamento ──────────────────────────────────────────────────────────────

class _DashboardSkeleton extends StatelessWidget {
  const _DashboardSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget card(double height) => Container(
          height: height,
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: AppTheme.surfaceColor,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            boxShadow: AppShadows.card,
          ),
          child: const Shimmer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 34, height: 34, radius: 10),
                SizedBox(height: 12),
                SkeletonBox(width: 90, height: 18),
                SizedBox(height: 8),
                SkeletonBox(width: 60, height: 11),
              ],
            ),
          ),
        );

    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
          AppSpace.page, AppSpace.xs, AppSpace.page, AppSpace.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kMaxContentWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Shimmer(child: SkeletonBox(width: 120, height: 20)),
              ),
              const SizedBox(height: AppSpace.sm),
              const Shimmer(
                child: SkeletonBox(height: 96, radius: AppRadius.lg),
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  Expanded(child: card(124)),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(child: card(124)),
                ],
              ),
              const SizedBox(height: AppSpace.xl),
              const Align(
                alignment: Alignment.centerLeft,
                child: Shimmer(child: SkeletonBox(width: 160, height: 20)),
              ),
              const SizedBox(height: AppSpace.sm),
              const Shimmer(
                child: SkeletonBox(height: 200, radius: AppRadius.lg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Bar Chart (CustomPainter) ────────────────────────────────────────────────

class _BarChart extends StatelessWidget {
  final List<MonthlySpend> monthlyHistory;

  const _BarChart({required this.monthlyHistory});

  @override
  Widget build(BuildContext context) {
    if (monthlyHistory.isEmpty) return const SizedBox.shrink();

    return AppCard(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.lg, AppSpace.md, AppSpace.md),
      child: Column(
        children: [
          SizedBox(
            height: 150,
            child: CustomPaint(
              painter: _BarChartPainter(monthlyHistory),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          // Un'etichetta per gruppo di barre, centrata come nel painter.
          Row(
            children: monthlyHistory
                .map(
                  (m) => Expanded(
                    child: Text(
                      m.label,
                      textAlign: TextAlign.center,
                      style: AppText.labelSmall,
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: AppSpace.md),
          // Legenda
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _legendDot(AppTheme.primaryColor, 'Spesa'),
              const SizedBox(width: AppSpace.lg),
              _legendDot(AppTheme.successColor, 'Risparmio'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: AppText.label.copyWith(color: AppTheme.textSecondaryColor),
        ),
      ],
    );
  }
}

class _BarChartPainter extends CustomPainter {
  final List<MonthlySpend> data;

  _BarChartPainter(this.data);

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    final maxVal = data.fold(0.0, (m, d) => m > d.amount ? m : d.amount);
    if (maxVal == 0) return;

    final barWidth = (size.width / data.length) * 0.35;
    final gap = (size.width / data.length) * 0.15;
    final groupWidth = size.width / data.length;

    final spendPaint = Paint()
      ..color = AppTheme.primaryColor.withValues(alpha: 0.85)
      ..style = PaintingStyle.fill;

    final savingPaint = Paint()
      ..color = AppTheme.successColor.withValues(alpha: 0.85)
      ..style = PaintingStyle.fill;

    final baselinePaint = Paint()
      ..color = AppTheme.borderColor
      ..strokeWidth = 1;

    // Baseline
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      baselinePaint,
    );

    for (int i = 0; i < data.length; i++) {
      final item = data[i];
      final centerX = groupWidth * i + groupWidth / 2;

      // Barra spesa
      final spendH = (item.amount / maxVal) * (size.height - 10);
      final spendLeft = centerX - barWidth - gap / 2;
      final spendRect = Rect.fromLTWH(
        spendLeft,
        size.height - spendH,
        barWidth,
        spendH,
      );
      canvas.drawRRect(
        RRect.fromRectAndCorners(spendRect,
            topLeft: const Radius.circular(5),
            topRight: const Radius.circular(5)),
        spendPaint,
      );

      // Barra risparmio (solo se positivo)
      if (item.savedAmount > 0) {
        final saveH = (item.savedAmount / maxVal) * (size.height - 10);
        final saveLeft = centerX + gap / 2;
        final saveRect = Rect.fromLTWH(
          saveLeft,
          size.height - saveH,
          barWidth,
          saveH,
        );
        canvas.drawRRect(
          RRect.fromRectAndCorners(saveRect,
              topLeft: const Radius.circular(5),
              topRight: const Radius.circular(5)),
          savingPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BarChartPainter old) => old.data != data;
}
