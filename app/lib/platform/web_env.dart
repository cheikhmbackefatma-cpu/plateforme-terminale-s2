import 'web_env_stub.dart'
    if (dart.library.js_interop) 'web_env_web.dart'
    as impl;

/// Informations sur le navigateur (version web élève pour iPhone).
/// Hors du web, toutes les valeurs sont fausses.
abstract final class WebEnv {
  /// Navigateur d'un iPhone ou d'un iPad (Safari ou autre, tous utilisent WebKit).
  static bool get isIos => impl.isIos();

  /// Page ouverte depuis l'icône de l'écran d'accueil (« Sur l'écran d'accueil »),
  /// sans barre d'adresse ni onglets.
  static bool get isStandalone => impl.isStandalone();

  /// Demande le plein écran (ordinateur, Android ; sans effet sur iPhone).
  static Future<void> enterFullscreen() => impl.enterFullscreen();

  static Future<void> exitFullscreen() => impl.exitFullscreen();
}
