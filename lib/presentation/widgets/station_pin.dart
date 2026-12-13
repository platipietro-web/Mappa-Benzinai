import 'package:flutter/material.dart';

import 'package:mappa_prezzi_benzina/core/constants/brand_assets.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';

/// Pin a goccia per i distributori sulla mappa.
///
/// La sagoma (cornice + punta) indica SOLO il livello di prezzo
/// ([priceColor], verde/ambra/rosso) oppure, se il dato manca, un grigio-blu
/// neutro del tema: il marchio compare solo dentro lo slot bianco centrale
/// (logo), così la gerarchia resta leggibile anche con tanti marchi insieme.
/// Il pin selezionato ha un anello blu primario con alone.
/// Geometria basata su un viewBox logico 36x36 (vedi [_PinShellPainter._pinPath]).
class StationPin extends StatelessWidget {
  const StationPin({
    super.key,
    required this.brand,
    this.selected = false,
    this.size = 32,
    this.priceColor,
  });

  final String? brand;
  final bool selected;

  /// Diametro "nominale" del pin (senza il margine extra per anello/ombra
  /// dello stato selezionato). 32 = standard, 48 = selezionato.
  final double size;

  /// Colore della sagoma in base al prezzo rispetto alla media zona
  /// (verde/giallo/rosso). Se null usa il colore neutro di default.
  final Color? priceColor;

  /// Sagoma quando il livello di prezzo non è disponibile: grigio-blu del
  /// tema, ben distinto dai tre colori del livello prezzo.
  static const Color _neutralColor = AppTheme.textSecondaryColor;

  static const double _viewBox = 36;
  static const double _contentRadius = 6.6;

  double get _pad => selected ? size * 0.2 : size * 0.12;
  double get _box => size + _pad * 2;

  /// Valore da passare a `Marker.alignment` (flutter_map) perché sia la
  /// PUNTA del pin, non il centro del riquadro, ad ancorarsi alla coordinata
  /// geografica. flutter_map definisce `alignment` come la posizione del
  /// riquadro rispetto al punto: l'ancora effettiva è quindi il lato opposto,
  /// da cui il segno invertito qui sotto.
  Alignment get markerAlignment {
    final tipY = _pad + size * (33 / _viewBox);
    final anchorY = (tipY / _box) * 2 - 1;
    return Alignment(0, -anchorY);
  }

  double get boxSize => _box;

  @override
  Widget build(BuildContext context) {
    final logoAsset = BrandAssets.logoAssetFor(brand);
    final contentSize = size * (_contentRadius * 2 / _viewBox);
    final shellColor = priceColor ?? _neutralColor;

    return SizedBox(
      width: _box,
      height: _box,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _PinShellPainter(
                pad: _pad,
                size: size,
                selected: selected,
                shellColor: shellColor,
              ),
            ),
          ),
          // Alla scala "puntino" (< 24) lo slot non ospita dettagli
          // leggibili: il painter disegna già un nucleo pieno, senza logo.
          if (size >= 24)
            Positioned(
              left: (_box - contentSize) / 2,
              top: _pad + size * (13.5 / _viewBox) - contentSize / 2,
              width: contentSize,
              height: contentSize,
              child: logoAsset != null
                  ? Image.asset(
                      logoAsset,
                      fit: BoxFit.contain,
                      // Riduzione più morbida: loghi nitidi a 15–25 px.
                      filterQuality: FilterQuality.medium,
                      excludeFromSemantics: true,
                    )
                  : Icon(
                      Icons.local_gas_station_rounded,
                      color: shellColor,
                      size: contentSize * 0.9,
                    ),
            ),
        ],
      ),
    );
  }
}

class _PinShellPainter extends CustomPainter {
  const _PinShellPainter({
    required this.pad,
    required this.size,
    required this.selected,
    required this.shellColor,
  });

  final double pad;
  final double size;
  final bool selected;
  final Color shellColor;

  static const Color _slot = AppTheme.surfaceColor;
  static const Color _selection = AppTheme.primaryColor;

  static const double _viewBox = 36;
  static const Offset _headCenter = Offset(18, 13.5);

  static final Path _pinPath = Path()
    ..moveTo(18, 3)
    ..cubicTo(12.195, 3, 7.5, 7.695, 7.5, 13.5)
    ..cubicTo(7.5, 21.375, 18, 33, 18, 33)
    ..cubicTo(18, 33, 28.5, 21.375, 28.5, 13.5)
    ..cubicTo(28.5, 7.695, 23.805, 3, 18, 3)
    ..close();

  /// Stessa sagoma leggermente abbassata, per l'ombra morbida.
  static final Path _shadowPath = _pinPath.shift(const Offset(0, 1.1));

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final scale = size / _viewBox;
    canvas.save();
    canvas.translate(pad, pad);
    canvas.scale(scale);

    // Ombra "a terra" sotto la punta.
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(18, 34.5),
        width: selected ? 16 : 12,
        height: selected ? 4.6 : 3.6,
      ),
      Paint()
        ..color = AppTheme.ink.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
    );

    if (selected) {
      // Alone morbido + anello primario, separato dalla testa del pin da
      // uno stacco bianco: si legge su qualsiasi colore di sagoma e mappa.
      canvas.drawCircle(
        _headCenter,
        18.5,
        Paint()..color = _selection.withValues(alpha: 0.16),
      );
      canvas.drawCircle(
        _headCenter,
        14.4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = _selection,
      );
      canvas.drawCircle(
        _headCenter,
        12.2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..color = _slot,
      );
    }

    // Ombra morbida della sagoma.
    canvas.drawPath(
      _shadowPath,
      Paint()
        ..color = AppTheme.ink.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.3),
    );

    // Sagoma colorata + sottile contorno bianco che la stacca dalla mappa.
    canvas.drawPath(_pinPath, Paint()..color = shellColor);
    canvas.drawPath(
      _pinPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..strokeJoin = StrokeJoin.round
        ..color = _slot.withValues(alpha: 0.9),
    );

    if (size >= 24) {
      canvas.drawCircle(_headCenter, 8.5, Paint()..color = _slot);
      // Filo appena visibile attorno allo slot: definisce il bordo del
      // logo anche sulle sagome chiare (ambra).
      canvas.drawCircle(
        _headCenter,
        8.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5
          ..color = AppTheme.ink.withValues(alpha: 0.08),
      );
    } else {
      // Alla scala "puntino" lo slot non ospita dettagli leggibili: un
      // nucleo pieno basta a segnalare la presenza di un distributore.
      canvas.drawCircle(_headCenter, 4.6, Paint()..color = _slot);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PinShellPainter oldDelegate) =>
      oldDelegate.selected != selected ||
      oldDelegate.size != size ||
      oldDelegate.pad != pad ||
      oldDelegate.shellColor != shellColor;
}
