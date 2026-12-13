import 'package:flutter/material.dart';

import 'package:mappa_prezzi_benzina/core/utils/staleness.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';

/// Etichetta "Aggiornato X fa". Se il prezzo è vecchio (oltre
/// [stalePriceThreshold]) diventa un piccolo badge ambra: segnala che il
/// prezzo potrebbe essere cambiato senza allarmare.
class UpdatedAtLabel extends StatelessWidget {
  const UpdatedAtLabel({super.key, required this.lastUpdated, this.dense = false});

  final DateTime lastUpdated;

  /// true = versione compatta (card piccole): niente testo esplicativo.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final stale = isPriceStale(lastUpdated);
    final label = 'Aggiornato ${timeAgo(lastUpdated)}';

    if (!stale) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.schedule_rounded,
              size: 14, color: AppTheme.textTertiaryColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.labelSmall.copyWith(
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondaryColor,
              ),
            ),
          ),
        ],
      );
    }

    return Tooltip(
      message: 'Il gestore non comunica il prezzo da un po\': '
          'potrebbe essere cambiato.',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.warningSoft,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.history_rounded,
                size: 14, color: AppTheme.warningColor),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                dense ? label : '$label · da verificare',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.labelSmall.copyWith(
                  color: AppTheme.warningColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
