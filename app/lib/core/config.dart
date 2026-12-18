/// Configuration fournie à la compilation :
///   flutter run --dart-define-from-file=config.json
/// (voir config.example.json). Aucune clé secrète ici : la clé publique (« publishable »)
/// de Supabase est publique par conception, la sécurité repose sur les règles RLS.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Domaine des adresses techniques des comptes créés avec un numéro de téléphone.
  /// Doit être identique à PHONE_EMAIL_DOMAIN de la fonction admin-users.
  static const phoneEmailDomain = String.fromEnvironment(
    'PHONE_EMAIL_DOMAIN',
    defaultValue: 'tel.plateforme-s2.invalid',
  );

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}
