import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool isIos() {
  final nav = web.window.navigator;
  final ua = nav.userAgent;
  if (RegExp(r'iPhone|iPad|iPod').hasMatch(ua)) return true;
  // iPadOS se présente comme un Mac, mais avec un écran tactile.
  return ua.contains('Macintosh') && nav.maxTouchPoints > 1;
}

@JS('navigator.standalone')
external JSBoolean? get _iosStandalone;

bool isStandalone() =>
    (_iosStandalone?.toDart ?? false) ||
    web.window.matchMedia('(display-mode: standalone)').matches ||
    web.window.matchMedia('(display-mode: fullscreen)').matches;

Future<void> enterFullscreen() async {
  try {
    if (web.document.fullscreenElement == null) {
      await web.document.documentElement?.requestFullscreen().toDart;
    }
  } catch (_) {
    // Refusé ou non pris en charge (iPhone) : l'icône d'accueil suffit.
  }
}

Future<void> exitFullscreen() async {
  try {
    if (web.document.fullscreenElement != null) {
      await web.document.exitFullscreen().toDart;
    }
  } catch (_) {}
}
