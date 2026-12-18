import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "Lockdown") {
      Lockdown.register(messenger: registrar.messenger())
    }
  }
}

/// Protections pendant une évaluation sur iPhone :
///  - Accès guidé : l'élève l'active (triple clic sur le bouton latéral) ; l'app le
///    vérifie. Avec le mode évaluation d'Apple (autorisation spéciale), l'app peut
///    le démarrer elle-même via requestGuidedAccessSession.
///  - Détection de la sortie de l'app et du retour du réseau : faite côté Flutter.
enum Lockdown {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "plateforme_s2/lockdown", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "enter":
        UIAccessibility.requestGuidedAccessSession(enabled: true) { ok in
          result(ok || UIAccessibility.isGuidedAccessEnabled)
        }
      case "exit":
        if UIAccessibility.isGuidedAccessEnabled {
          UIAccessibility.requestGuidedAccessSession(enabled: false) { _ in result(true) }
        } else {
          result(true)
        }
      case "isLocked":
        result(UIAccessibility.isGuidedAccessEnabled)
      case "isAirplaneMode":
        result(nil)  // non disponible sur iPhone : on se fie à la connectivité
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
