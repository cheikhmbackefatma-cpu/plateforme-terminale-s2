import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

/// Accès aux protections du système pendant une évaluation.
///
/// Android : épinglage d'écran (l'élève accepte la demande) et interdiction des
/// captures. iPhone : Accès guidé (activé par l'élève, ou par l'app avec le mode
/// évaluation d'Apple). Windows : plein écran au premier plan, fermeture bloquée.
class Lockdown {
  const Lockdown();

  static const _channel = MethodChannel('plateforme_s2/lockdown');

  TargetPlatform get _p => defaultTargetPlatform;
  bool get _android => !kIsWeb && _p == TargetPlatform.android;
  bool get _ios => !kIsWeb && _p == TargetPlatform.iOS;
  bool get _windows => !kIsWeb && _p == TargetPlatform.windows;

  /// Les évaluations notées se passent dans les apps Android, iPhone et Windows.
  /// (Le web est réservé au prof ; autorisé en mode développement pour les essais.)
  bool get supported => _android || _ios || _windows || kDebugMode;

  /// Le verrouillage doit-il être actif pour afficher le sujet ?
  bool get lockRequired => _android || _ios;

  String get lockInstructions {
    if (_ios) {
      return 'Activez l\'Accès guidé : triple-cliquez sur le bouton latéral '
          '(Réglages > Accessibilité > Accès guidé doit être activé).';
    }
    if (_android) {
      return 'Acceptez la demande « Épingler l\'application ». Vous ne pourrez '
          'plus changer d\'application avant la fin de l\'épreuve.';
    }
    return 'L\'épreuve s\'affiche en plein écran.';
  }

  String get offlineInstructions => _windows
      ? 'Coupez le Wi-Fi et débranchez le câble réseau.'
      : 'Activez le mode avion (Wi-Fi et données mobiles coupés).';

  Future<bool> enter() async {
    try {
      if (_android || _ios) {
        return await _channel.invokeMethod<bool>('enter') ?? false;
      }
      if (_windows) {
        await windowManager.setFullScreen(true);
        await windowManager.setAlwaysOnTop(true);
        await windowManager.setPreventClose(true);
        return true;
      }
    } catch (_) {}
    return !lockRequired;
  }

  Future<void> exit() async {
    try {
      if (_android || _ios) await _channel.invokeMethod('exit');
      if (_windows) {
        await windowManager.setPreventClose(false);
        await windowManager.setAlwaysOnTop(false);
        await windowManager.setFullScreen(false);
      }
    } catch (_) {}
  }

  Future<bool> isLocked() async {
    try {
      if (_android || _ios) {
        return await _channel.invokeMethod<bool>('isLocked') ?? false;
      }
      if (_windows) return await windowManager.isFullScreen();
    } catch (_) {}
    return !lockRequired;
  }

  /// Vrai si le Wi-Fi, les données mobiles et le réseau filaire sont coupés.
  Stream<bool> offlineChanges() async* {
    final c = Connectivity();
    yield _offline(await c.checkConnectivity());
    yield* c.onConnectivityChanged.map(_offline);
  }

  static bool _offline(List<ConnectivityResult> r) => r.every(
    (c) => c == ConnectivityResult.none || c == ConnectivityResult.bluetooth,
  );
}
