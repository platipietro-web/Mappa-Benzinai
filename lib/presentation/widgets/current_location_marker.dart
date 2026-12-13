import 'package:flutter/material.dart';

import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';

/// Indicatore "la mia posizione", in stile puntino (come Google/Apple Maps):
/// pallino blu primario con bordo bianco, alone soffuso e una pulsazione
/// leggera che si ferma quando la scheda non è visibile o quando il sistema
/// chiede di ridurre le animazioni.
class CurrentLocationMarker extends StatefulWidget {
  const CurrentLocationMarker({super.key, this.size = 28});

  /// Diametro complessivo del marker, alone incluso.
  final double size;

  @override
  State<CurrentLocationMarker> createState() => _CurrentLocationMarkerState();
}

class _CurrentLocationMarkerState extends State<CurrentLocationMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  bool _animate = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Le schede della home stanno in un IndexedStack: senza questo
    // controllo la pulsazione continuerebbe (e consumerebbe batteria) anche
    // con la mappa nascosta.
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final animate = !reduceMotion && Visibility.of(context);
    if (animate == _animate) return;
    _animate = animate;
    if (animate) {
      _pulse.repeat();
    } else {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'La tua posizione',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _LocationDotPainter(pulse: _pulse, showPulse: _animate),
        ),
      ),
    );
  }
}

class _LocationDotPainter extends CustomPainter {
  _LocationDotPainter({required this.pulse, required this.showPulse})
      : super(repaint: pulse);

  final Animation<double> pulse;
  final bool showPulse;

  static const Color _dot = AppTheme.primaryColor;
  static const Color _border = AppTheme.surfaceColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxRadius = size.shortestSide / 2;
    final dotRadius = maxRadius * 0.5;
    final borderWidth = (size.shortestSide * 0.09).clamp(2.0, 3.5);

    // Alone fisso (resta anche senza animazione).
    canvas.drawCircle(
      center,
      maxRadius * 0.86,
      Paint()..color = _dot.withValues(alpha: 0.14),
    );

    // Onda che si allarga e svanisce.
    if (showPulse) {
      final t = Curves.easeOutCubic.transform(pulse.value);
      final radius = dotRadius + (maxRadius - dotRadius) * t;
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = _dot.withValues(alpha: 0.28 * (1 - t)),
      );
    }

    // Ombra morbida sotto il pallino.
    canvas.drawCircle(
      center.translate(0, 1),
      dotRadius,
      Paint()
        ..color = AppTheme.ink.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
    );

    // Pallino: bordo bianco + nucleo blu.
    canvas.drawCircle(center, dotRadius, Paint()..color = _border);
    canvas.drawCircle(
      center,
      dotRadius - borderWidth,
      Paint()..color = _dot,
    );
  }

  @override
  bool shouldRepaint(covariant _LocationDotPainter oldDelegate) =>
      oldDelegate.showPulse != showPulse || oldDelegate.pulse != pulse;
}
