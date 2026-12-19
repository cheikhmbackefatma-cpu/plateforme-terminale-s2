import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import 'web_env.dart';

/// Accès aux protections du système pendant une évaluation.
///
/// Android : épinglage d'écran (l'élève accepte la demande) et interdiction des
/// captures. iPhone : Accès guidé (activé par l'élève, ou par l'app avec le mode
/// évaluation d'Apple). Windows : plein écran au premier plan, fermeture bloquée.
/// Web (élèves iPhone, gratuit sans compte Apple) : page ouverte depuis l'écran
/// d'accueil, Accès guidé conseillé, sorties de la page signalées ; protections
/// plus faibles, et chaque copie est marquée « version web » pour le prof.
class Lockdown {
  const Lockdown({this.webIosOverride, this.standaloneOverride});

  /// Pour les tests : simule le navigateur d'un iPhone (et l'icône d'accueil).
  final bool? webIosOverride;
  final bool? standaloneOverride;

  static const _channel = MethodChannel('plateforme_s2/lockdown');

  TargetPlatform get _p => defaultTargetPlatform;
  bool get _android => !isWeb && _p == TargetPlatform.android;
  bool get _ios => !isWeb && _p == TargetPlatform.iOS;
  bool get _windows => !isWeb && _p == TargetPlatform.windows;

  /// Version web : seulement sur iPhone/iPad (les autres ont l'application).
  bool get isWeb => kIsWeb || webIosOverride != null;
  bool get _webIos => isWeb && (webIosOverride ?? WebEnv.isIos);

  /// Page ouverte depuis l'icône de l'écran d'accueil (exigé sur iPhone).
  bool get webStandalone => standaloneOverride ?? WebEnv.isStandalone;

  /// Les évaluations notées se passent dans les apps Android, iPhone et Windows,
  /// ou dans Safari sur iPhone (version web). Autorisé partout en mode
  /// développement pour les essais.
  bool get supported => _android || _ios || _windows || _webIos || kDebugMode;

  /// Sur iPhone, la version web doit être ouverte depuis l'écran d'accueil :
  /// plus de barre d'adresse ni d'onglets, et les données ne sont pas effacées.
  bool get mustInstallWebApp => _webIos && !webStandalone;

  /// Le verrouillage doit-il être actif pour afficher le sujet ?
  bool get lockRequired => _android || _ios;

  String get lockInstructions {
    if (isWeb) {
      return 'Activez l\'Accès guidé : triple-cliquez sur le bouton latéral '
          '(Réglages > Accessibilité > Accès guidé). Ne quittez pas cette page : '
          'chaque sortie est signalée au professeur.';
    }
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
      if (isWeb) {
        await WebEnv.enterFullscreen();
        return true;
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
      if (isWeb) await WebEnv.exitFullscreen();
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
