/// Configuration fournie à la compilation :
///   flutter run --dart-define-from-file=config.json
/// (voir config.example.json). Aucune clé secrète ici : la clé publique (« publishable »)
/// de Supabase est publique par conception, la sécurité repose sur les règles RLS.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Numéro de fabrication, affiché au prof pour savoir s'il a la dernière
  /// version. Vide hors de GitHub Actions.
  static const version = String.fromEnvironment('APP_VERSION');

  /// Domaine des adresses techniques des comptes créés avec un numéro de téléphone.
  /// Doit être identique à PHONE_EMAIL_DOMAIN de la fonction admin-users.
  static const phoneEmailDomain = String.fromEnvironment(
    'PHONE_EMAIL_DOMAIN',
    defaultValue: 'tel.plateforme-s2.invalid',
  );

  /// Notifications (Firebase Cloud Messaging) : valeurs publiques du projet Firebase,
  /// facultatives. Sans elles, l'app fonctionne sans notifications.
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
  );

  static bool get firebaseConfigured =>
      firebaseApiKey.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseSenderId.isNotEmpty &&
      firebaseProjectId.isNotEmpty;

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
