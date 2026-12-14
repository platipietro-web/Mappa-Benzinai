import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import 'web_safe_area_stub.dart'
    if (dart.library.js_interop) 'web_safe_area_web.dart' as platform;

/// Solo per verifiche visive: `--dart-define=DEBUG_SAFE_AREA=62,0,34,0`
/// (alto, destra, basso, sinistra) simula i margini di un iPhone nel
/// browser del computer. Vuoto (default) = margini reali del dispositivo.
const String _debugSafeArea = String.fromEnvironment('DEBUG_SAFE_AREA');

EdgeInsets? _parseDebugInsets() {
  if (_debugSafeArea.isEmpty) return null;
  final v =
      _debugSafeArea.split(',').map((s) => double.tryParse(s) ?? 0).toList();
  if (v.length != 4) return null;
  return EdgeInsets.fromLTRB(v[3], v[0], v[1], v[2]);
}

/// Sul web passa all'app le aree sicure del dispositivo (Dynamic Island,
/// barra home, angoli arrotondati) come `MediaQuery.padding`/`viewPadding`,
/// così SafeArea, AppBar e NavigationBar si comportano come nell'app nativa.
/// Su Android/iOS nativi non cambia nulla.
class WebSafeArea extends StatefulWidget {
  const WebSafeArea({super.key, required this.child});

  final Widget child;

  @override
  State<WebSafeArea> createState() => _WebSafeAreaState();
}

class _WebSafeAreaState extends State<WebSafeArea> {
  static final EdgeInsets? _debugInsets = _parseDebugInsets();

  EdgeInsets _insets = EdgeInsets.zero;
  VoidCallback? _stopListening;
  final List<Timer> _timers = [];

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;
    if (_debugInsets != null) {
      _insets = _debugInsets!;
      return;
    }
    platform.enableWebEdgeToEdge();
    _insets = platform.readWebSafeAreaInsets();
    _stopListening = platform.listenWebSafeAreaChanges(_refresh);
    // Dopo aver attivato viewport-fit=cover Safari aggiorna i valori al
    // layout successivo, senza evento: rileggiamo qualche volta all'avvio.
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    for (final ms in const [300, 1000, 2500]) {
      _timers.add(Timer(Duration(milliseconds: ms), _refresh));
    }
  }

  void _refresh() {
    if (!mounted) return;
    final next = platform.readWebSafeAreaInsets();
    if (next != _insets) setState(() => _insets = next);
  }

  @override
  void dispose() {
    _stopListening?.call();
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = _insets;
    if (insets == EdgeInsets.zero) return widget.child;
    final mq = MediaQuery.of(context);
    // Come fa Flutter sui dispositivi: con la tastiera aperta il margine in
    // basso è già "occupato" dalla tastiera.
    final bottomPadding = math.max(0.0, insets.bottom - mq.viewInsets.bottom);
    return MediaQuery(
      data: mq.copyWith(
        viewPadding: EdgeInsets.fromLTRB(
          math.max(mq.viewPadding.left, insets.left),
          math.max(mq.viewPadding.top, insets.top),
          math.max(mq.viewPadding.right, insets.right),
          math.max(mq.viewPadding.bottom, insets.bottom),
        ),
        padding: EdgeInsets.fromLTRB(
          math.max(mq.padding.left, insets.left),
          math.max(mq.padding.top, insets.top),
          math.max(mq.padding.right, insets.right),
          math.max(mq.padding.bottom, bottomPadding),
        ),
      ),
      child: widget.child,
    );
  }
}
