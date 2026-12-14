import 'package:flutter/material.dart';

import 'package:mappa_prezzi_benzina/core/constants/brand_assets.dart';
import 'package:mappa_prezzi_benzina/core/utils/price_level.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';

// ═════════════════════════════════════════════════════════════════════════════
//  Componenti UI condivisi.
//
//  Ogni schermata costruisce la propria interfaccia con questi mattoncini, così
//  l'app ha un aspetto coerente ovunque. Solo widget di presentazione: nessuna
//  logica di business, nessun accesso a bloc o servizi.
// ═════════════════════════════════════════════════════════════════════════════

// ─── Formattazione (italiano) ────────────────────────────────────────────────

class AppFormat {
  AppFormat._();

  /// Prezzo carburante senza simbolo: 1.885 → "1,885".
  static String price(double value) =>
      value.toStringAsFixed(3).replaceAll('.', ',');

  /// Prezzo carburante con simbolo: 1.885 → "1,885 €".
  static String euroPerLiter(double value) => '${price(value)} €';

  /// Importo in euro (spese, totali): 1234.5 → "1.234,50 €".
  static String money(double value, {int decimals = 2}) {
    final negative = value < 0;
    final fixed = value.abs().toStringAsFixed(decimals);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final buf = StringBuffer();
    for (var i = 0; i < intPart.length; i++) {
      if (i > 0 && (intPart.length - i) % 3 == 0) buf.write('.');
      buf.write(intPart[i]);
    }
    final dec = parts.length > 1 ? ',${parts[1]}' : '';
    return '${negative ? '−' : ''}$buf$dec €';
  }

  /// Numero decimale all'italiana: 6.25 → "6,3" (1 decimale di default).
  static String decimal(double value, {int decimals = 1}) =>
      value.toStringAsFixed(decimals).replaceAll('.', ',');

  /// Distanza leggibile: 0.42 → "420 m", 3.27 → "3,3 km", 25.4 → "25 km".
  static String distance(double km) {
    if (!km.isFinite) return '—';
    if (km < 1) {
      final m = (km * 1000 / 10).round() * 10;
      return '${m < 10 ? 10 : m} m';
    }
    if (km < 10) return '${decimal(km)} km';
    return '${km.round()} km';
  }
}

// ─── Card ────────────────────────────────────────────────────────────────────

/// Card standard: bianca, angoli morbidi, ombra leggera, effetto al tocco.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpace.md),
    this.selected = false,
    this.color,
    this.radius = AppRadius.lg,
    this.elevated = true,
    this.borderColor,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final bool selected;
  final Color? color;
  final double radius;

  /// true = ombra morbida; false = solo bordo sottile (per liste dense).
  final bool elevated;
  final Color? borderColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(
        color: selected
            ? AppTheme.primaryColor
            : (borderColor ?? (elevated ? Colors.transparent : AppTheme.borderColor)),
        width: selected ? 2 : 1,
      ),
    );
    Widget content = Material(
      color: color ?? AppTheme.surfaceColor,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
    content = AnimatedContainer(
      duration: AppDurations.medium,
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: elevated || selected ? AppShadows.card : null,
      ),
      child: content,
    );
    if (semanticLabel != null) {
      content = Semantics(
        button: onTap != null,
        label: semanticLabel,
        child: content,
      );
    }
    return content;
  }
}

// ─── Intestazioni ────────────────────────────────────────────────────────────

/// Titolo di sezione con eventuale azione a destra ("Vedi tutti", "Modifica").
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.trailing,
    this.padding = const EdgeInsets.only(bottom: AppSpace.sm),
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: AppText.title),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: AppText.caption),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

/// Intestazione per bottom sheet: titolo grande, sottotitolo e chiusura.
class SheetHeader extends StatelessWidget {
  const SheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onClose,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onClose;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.page, 0, AppSpace.sm, AppSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: AppText.headline),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!, style: AppText.caption),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
          if (onClose != null)
            IconButton(
              tooltip: 'Chiudi',
              onPressed: onClose,
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.surfaceMuted,
              ),
              icon: const Icon(Icons.close_rounded, size: 22),
            ),
        ],
      ),
    );
  }
}

// ─── Stati vuoti / errori ────────────────────────────────────────────────────

/// Schermata/area vuota: illustrazione a icona, titolo, testo e azioni.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.primaryLabel,
    this.onPrimary,
    this.primaryIcon,
    this.secondaryLabel,
    this.onSecondary,
    this.color = AppTheme.primaryColor,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final IconData? primaryIcon;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final Color color;

  /// true = versione ridotta per aree piccole (liste dentro sheet).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final badge = compact ? 64.0 : 96.0;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpace.xl,
          vertical: compact ? AppSpace.md : AppSpace.xxl,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: badge,
                height: badge,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      color.withValues(alpha: 0.16),
                      color.withValues(alpha: 0.06),
                    ],
                  ),
                ),
                child: Icon(icon, size: badge * 0.44, color: color),
              ),
              SizedBox(height: compact ? AppSpace.sm : AppSpace.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: compact ? AppText.titleSmall : AppText.title,
              ),
              if (message != null) ...[
                const SizedBox(height: AppSpace.xs),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: AppText.caption.copyWith(fontSize: 14),
                ),
              ],
              if (primaryLabel != null && onPrimary != null) ...[
                SizedBox(height: compact ? AppSpace.md : AppSpace.xl),
                SizedBox(
                  width: compact ? null : double.infinity,
                  child: primaryIcon != null
                      ? FilledButton.icon(
                          onPressed: onPrimary,
                          icon: Icon(primaryIcon, size: 20),
                          label: Text(primaryLabel!),
                        )
                      : FilledButton(
                          onPressed: onPrimary,
                          child: Text(primaryLabel!),
                        ),
                ),
              ],
              if (secondaryLabel != null && onSecondary != null) ...[
                const SizedBox(height: AppSpace.xs),
                TextButton(
                  onPressed: onSecondary,
                  child: Text(secondaryLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Avvisi e tag ────────────────────────────────────────────────────────────

enum Tone { neutral, primary, success, warning, error }

Color _toneColor(Tone tone) {
  switch (tone) {
    case Tone.neutral:
      return AppTheme.textSecondaryColor;
    case Tone.primary:
      return AppTheme.primaryColor;
    case Tone.success:
      return AppTheme.successColor;
    case Tone.warning:
      return AppTheme.warningColor;
    case Tone.error:
      return AppTheme.errorColor;
  }
}

Color _toneSoft(Tone tone) {
  switch (tone) {
    case Tone.neutral:
      return AppTheme.surfaceMuted;
    case Tone.primary:
      return AppTheme.primarySoft;
    case Tone.success:
      return AppTheme.successSoft;
    case Tone.warning:
      return AppTheme.warningSoft;
    case Tone.error:
      return AppTheme.errorSoft;
  }
}

IconData _toneIcon(Tone tone) {
  switch (tone) {
    case Tone.neutral:
    case Tone.primary:
      return Icons.info_outline_rounded;
    case Tone.success:
      return Icons.check_circle_outline_rounded;
    case Tone.warning:
      return Icons.schedule_rounded;
    case Tone.error:
      return Icons.error_outline_rounded;
  }
}

/// Riquadro informativo (info, avviso, errore, successo) con azione opzionale.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.message,
    this.title,
    this.tone = Tone.primary,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.onClose,
  });

  final String message;
  final String? title;
  final Tone tone;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final c = _toneColor(tone);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: _toneSoft(tone),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon ?? _toneIcon(tone), size: 20, color: c),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null) ...[
                    Text(title!,
                        style: AppText.bodyStrong.copyWith(
                            color: tone == Tone.neutral
                                ? AppTheme.textPrimaryColor
                                : c)),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    message,
                    style: AppText.caption.copyWith(
                      color: tone == Tone.neutral
                          ? AppTheme.textSecondaryColor
                          : AppTheme.textPrimaryColor.withValues(alpha: 0.8),
                    ),
                  ),
                  if (actionLabel != null && onAction != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: InkWell(
                        onTap: onAction,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            actionLabel!,
                            style: AppText.label.copyWith(
                              color: c,
                              decoration: TextDecoration.underline,
                              decorationColor: c,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (onClose != null)
            IconButton(
              tooltip: 'Chiudi',
              visualDensity: VisualDensity.compact,
              onPressed: onClose,
              icon: Icon(Icons.close_rounded, size: 18, color: c),
            ),
        ],
      ),
    );
  }
}

/// Piccola etichetta/badge (servizi, stati, categorie).
class AppTag extends StatelessWidget {
  const AppTag({
    super.key,
    required this.label,
    this.icon,
    this.tone = Tone.neutral,
    this.color,
    this.filled = true,
  });

  final String label;
  final IconData? icon;
  final Tone tone;

  /// Colore personalizzato (sovrascrive il tono).
  final Color? color;

  /// true = sfondo tinto; false = solo contorno.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = color ?? _toneColor(tone);
    final bg = color != null ? c.withValues(alpha: 0.1) : _toneSoft(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: filled ? bg : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: filled ? null : Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: c),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.labelSmall.copyWith(
                color: tone == Tone.neutral && color == null
                    ? AppTheme.textSecondaryColor
                    : c,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Prezzi ──────────────────────────────────────────────────────────────────

/// Pillola prezzo: nome carburante (con pallino colore) + prezzo in evidenza.
/// Il prezzo è colorato in base al [level] (conveniente/media/caro); senza
/// livello resta in colore testo.
class PricePill extends StatelessWidget {
  const PricePill({
    super.key,
    required this.fuel,
    required this.price,
    this.level,
    this.highlight = false,
    this.large = false,
  });

  final String fuel;
  final double price;
  final PriceLevel? level;

  /// true = carburante selezionato nei filtri (sfondo tinto, bordo).
  final bool highlight;

  /// true = versione grande (dettaglio).
  final bool large;

  @override
  Widget build(BuildContext context) {
    final priceColor = level != null
        ? AppTheme.priceLevelColor(level)
        : AppTheme.textPrimaryColor;
    return Semantics(
      label: '$fuel ${AppFormat.euroPerLiter(price)}'
          '${level != null ? ', ${AppTheme.priceLevelLabel(level!)}' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: large ? 14 : 11,
          vertical: large ? 10 : 8,
        ),
        decoration: BoxDecoration(
          color: highlight ? AppTheme.primarySoft : AppTheme.surfaceMuted,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: highlight
                ? AppTheme.primaryColor.withValues(alpha: 0.35)
                : Colors.transparent,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FuelDot(fuel: fuel),
                const SizedBox(width: 5),
                Text(
                  fuel,
                  maxLines: 1,
                  style: AppText.labelSmall.copyWith(
                    color: AppTheme.textSecondaryColor,
                    fontSize: large ? 12.5 : 11.5,
                  ),
                ),
              ],
            ),
            SizedBox(height: large ? 4 : 3),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: AppFormat.price(price)),
                TextSpan(
                  text: ' €',
                  style: TextStyle(
                    fontSize: large ? 14 : 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ]),
              style: (large ? AppText.priceLarge : AppText.price)
                  .copyWith(color: priceColor),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pallino colorato che identifica il tipo di carburante.
class FuelDot extends StatelessWidget {
  const FuelDot({super.key, required this.fuel, this.size = 8});

  final String fuel;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppTheme.fuelColor(fuel),
          shape: BoxShape.circle,
        ),
      );
}

/// Legenda colori dei pin (conveniente / media / caro).
class PriceLevelLegend extends StatelessWidget {
  const PriceLevelLegend({super.key, this.dense = false});

  final bool dense;

  @override
  Widget build(BuildContext context) {
    Widget item(PriceLevel l, String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: AppTheme.priceLevelColor(l),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Text(text,
                style: AppText.labelSmall.copyWith(
                    color: AppTheme.textPrimaryColor,
                    fontSize: dense ? 11 : 11.5)),
          ],
        );
    return Semantics(
      label: 'Legenda: verde conveniente, giallo nella media, rosso caro',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppTheme.surfaceColor.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          boxShadow: AppShadows.floating,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            item(PriceLevel.cheap, 'Conveniente'),
            const SizedBox(width: 10),
            item(PriceLevel.average, 'Media'),
            const SizedBox(width: 10),
            item(PriceLevel.expensive, 'Caro'),
          ],
        ),
      ),
    );
  }
}

// ─── Fondo sotto la barra di stato ───────────────────────────────────────────

/// Fascia a tinta unita sotto la barra di stato (Dynamic Island / notch),
/// per le schermate con la mappa a tutto schermo. Il contenuto non passa
/// più sotto la barra di stato, dove su iPhone Safari lo sfocherebbe: la
/// fascia è piena per tutta l'area di sistema e sfuma sulla mappa solo
/// negli ultimi [fade] px. Senza margine in alto (desktop, Android con barra
/// opaca) non disegna nulla.
class StatusBarBackdrop extends StatelessWidget {
  const StatusBarBackdrop({
    super.key,
    this.color = AppTheme.backgroundColor,
    this.fade = 10,
  });

  final Color color;
  final double fade;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    if (top <= 0) return const SizedBox.shrink();
    final height = top + fade;
    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, top / height, 1],
              colors: [color, color, color.withValues(alpha: 0)],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Pulsanti ────────────────────────────────────────────────────────────────

/// Pulsante tondo per controlli flottanti (mappa) e azioni rapide.
/// Area di tocco minima 44x44 e tooltip/etichetta accessibile obbligatoria.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.filled = false,
    this.size = 44,
    this.iconSize = 22,
    this.color,
    this.iconColor,
    this.shadow = true,
    this.badge = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// true = sfondo blu primario e icona bianca.
  final bool filled;
  final double size;
  final double iconSize;
  final Color? color;
  final Color? iconColor;
  final bool shadow;

  /// Mostra un pallino (es. filtri attivi).
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final bg = color ?? (filled ? AppTheme.primaryColor : AppTheme.surfaceColor);
    final fg = iconColor ??
        (filled ? Colors.white : AppTheme.textPrimaryColor);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: shadow ? AppShadows.floating : null,
              ),
              child: Material(
                color: bg,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onPressed,
                  child: Center(child: Icon(icon, size: iconSize, color: fg)),
                ),
              ),
            ),
            if (badge)
              Positioned(
                top: 2,
                right: 2,
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: AppTheme.accentColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: bg, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Pulsante principale a tutta larghezza con stato di caricamento.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expanded = true,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool expanded;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final child = AnimatedSwitcher(
      duration: AppDurations.fast,
      child: loading
          ? const SizedBox(
              key: ValueKey('loading'),
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.white,
              ),
            )
          : Row(
              key: const ValueKey('label'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20),
                  const SizedBox(width: 8),
                ],
                Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              ],
            ),
    );
    final button = FilledButton(
      onPressed: loading ? null : onPressed,
      style: color != null
          ? FilledButton.styleFrom(backgroundColor: color)
          : null,
      child: child,
    );
    return expanded ? SizedBox(width: double.infinity, child: button) : button;
  }
}

// ─── Righe informative e statistiche ─────────────────────────────────────────

/// Riga "icona + etichetta + valore" per schede di dettaglio.
class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
    this.trailing,
    this.iconColor = AppTheme.primaryColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: AppText.labelSmall),
                  const SizedBox(height: 2),
                  Text(value, style: AppText.bodyStrong),
                ],
              ),
            ),
            if (trailing != null) trailing!,
            if (trailing == null && onTap != null)
              const Icon(Icons.chevron_right_rounded,
                  color: AppTheme.textTertiaryColor),
          ],
        ),
      ),
    );
  }
}

/// Riquadro statistica (numero grande + etichetta), per riepiloghi.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.color = AppTheme.primaryColor,
    this.caption,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color color;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(height: 10),
          ],
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.price.copyWith(fontSize: 20),
          ),
          const SizedBox(height: 2),
          Text(label, style: AppText.caption, maxLines: 2),
          if (caption != null) ...[
            const SizedBox(height: 4),
            Text(caption!, style: AppText.labelSmall.copyWith(color: color)),
          ],
        ],
      ),
    );
  }
}

// ─── Marchi ──────────────────────────────────────────────────────────────────

/// Logo del marchio del distributore in un riquadro bianco; se il marchio non
/// ha un logo mostra un'icona generica.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, required this.brand, this.size = 44});

  final String? brand;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = BrandAssets.logoAssetFor(brand);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: asset != null ? AppTheme.surfaceColor : AppTheme.primarySoft,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: AppTheme.borderColor),
      ),
      padding: EdgeInsets.all(size * 0.14),
      child: asset != null
          ? Image.asset(asset, fit: BoxFit.contain)
          : Icon(Icons.local_gas_station_rounded,
              size: size * 0.5, color: AppTheme.primaryColor),
    );
  }
}

// ─── Caricamento ─────────────────────────────────────────────────────────────

/// Effetto "shimmer" per i segnaposto di caricamento.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});

  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = _c.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment(-1.0 + 3 * t - 1, 0),
            end: Alignment(1.0 + 3 * t - 1, 0),
            colors: const [
              Color(0xFFE9EDF3),
              Color(0xFFF6F8FB),
              Color(0xFFE9EDF3),
            ],
            stops: const [0.35, 0.5, 0.65],
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}

/// Blocco grigio segnaposto (da usare dentro [Shimmer]).
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = AppRadius.xs,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFE9EDF3),
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

/// Card segnaposto generica per liste in caricamento.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.height = 132});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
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
            Row(
              children: [
                SkeletonBox(width: 40, height: 40, radius: 12),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 160, height: 14),
                      SizedBox(height: 8),
                      SkeletonBox(width: 100, height: 11),
                    ],
                  ),
                ),
              ],
            ),
            Spacer(),
            Row(
              children: [
                SkeletonBox(width: 82, height: 46, radius: 12),
                SizedBox(width: 8),
                SkeletonBox(width: 82, height: 46, radius: 12),
                SizedBox(width: 8),
                SkeletonBox(width: 82, height: 46, radius: 12),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
