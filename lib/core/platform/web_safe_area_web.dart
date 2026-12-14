import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

// Flutter web non legge le aree sicure del browser: viewPadding è sempre
// zero, quindi SafeArea non fa nulla e su iPhone i contenuti finiscono sotto
// la Dynamic Island e la barra home. Qui leggiamo env(safe-area-inset-*)
// dal CSS e lo passiamo all'app (vedi WebSafeArea).

/// Flutter sostituisce il <meta name="viewport"> della pagina con il suo,
/// senza viewport-fit=cover: senza quell'opzione Safari riporta
/// env(safe-area-inset-*) sempre a zero. La aggiungiamo al tag di Flutter.
void enableWebEdgeToEdge() {
  final metas = web.document.querySelectorAll('meta[name="viewport"]');
  for (var i = 0; i < metas.length; i++) {
    // Il selettore restituisce solo <meta>: il cast è sicuro.
    final meta = metas.item(i) as web.HTMLMetaElement?;
    if (meta == null) continue;
    final content = meta.content;
    if (!content.contains('viewport-fit')) {
      meta.content = '$content, viewport-fit=cover';
    }
  }
}

web.HTMLElement? _probe;

/// Elemento invisibile con padding = env(safe-area-inset-*): il browser
/// risolve i valori e noi li leggiamo in px (= pixel logici Flutter).
web.HTMLElement _ensureProbe() {
  final existing = _probe;
  if (existing != null && existing.isConnected) return existing;
  final probe = web.document.createElement('div') as web.HTMLElement;
  probe.setAttribute('aria-hidden', 'true');
  probe.style.cssText = 'position:fixed;top:0;left:0;width:0;height:0;'
      'visibility:hidden;pointer-events:none;'
      'padding-top:env(safe-area-inset-top,0px);'
      'padding-right:env(safe-area-inset-right,0px);'
      'padding-bottom:env(safe-area-inset-bottom,0px);'
      'padding-left:env(safe-area-inset-left,0px);';
  web.document.body?.append(probe);
  return _probe = probe;
}

double _px(String value) =>
    double.tryParse(value.replaceAll('px', '').trim()) ?? 0;

EdgeInsets readWebSafeAreaInsets() {
  final style = web.window.getComputedStyle(_ensureProbe());
  return EdgeInsets.fromLTRB(
    _px(style.paddingLeft),
    _px(style.paddingTop),
    _px(style.paddingRight),
    _px(style.paddingBottom),
  );
}

/// Rotazione, barre di Safari che compaiono/spariscono, ridimensionamento:
/// richiama [onChange]. Restituisce la funzione per smettere di ascoltare.
VoidCallback listenWebSafeAreaChanges(VoidCallback onChange) {
  final listener = ((web.Event _) => onChange()).toJS;
  final viewport = web.window.visualViewport;
  web.window.addEventListener('resize', listener);
  web.window.addEventListener('orientationchange', listener);
  viewport?.addEventListener('resize', listener);
  return () {
    web.window.removeEventListener('resize', listener);
    web.window.removeEventListener('orientationchange', listener);
    viewport?.removeEventListener('resize', listener);
  };
}
