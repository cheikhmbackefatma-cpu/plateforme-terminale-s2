import 'config.dart';

/// Identifiant de connexion : un e-mail ou un numéro de téléphone sénégalais.
///
/// Supabase identifie les comptes par e-mail. Pour un numéro, on fabrique une
/// adresse technique (221XXXXXXXXX@domaine) afin d'éviter l'envoi de SMS, payant.
class Identifiant {
  const Identifiant._(this.email, this.phone);

  /// Adresse utilisée auprès de Supabase.
  final String email;

  /// Numéro au format 221XXXXXXXXX, ou null pour un compte par e-mail.
  final String? phone;

  bool get isPhone => phone != null;

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _localPhoneRe = RegExp(r'^7\d{8}$');
  static final _fullPhoneRe = RegExp(r'^2217\d{8}$');

  /// Retourne null si la saisie n'est ni un e-mail ni un numéro valide.
  static Identifiant? parse(
    String raw, {
    String phoneDomain = AppConfig.phoneEmailDomain,
  }) {
    final value = raw.trim();
    if (value.contains('@')) {
      return _emailRe.hasMatch(value)
          ? Identifiant._(value.toLowerCase(), null)
          : null;
    }
    var digits = value.replaceAll(RegExp(r'[\s.\-()]'), '');
    if (digits.startsWith('+')) digits = digits.substring(1);
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (_localPhoneRe.hasMatch(digits)) digits = '221$digits';
    if (!_fullPhoneRe.hasMatch(digits)) return null;
    return Identifiant._('$digits@$phoneDomain', digits);
  }

  /// Affiche un numéro 221771234567 sous la forme +221 77 123 45 67.
  static String formatPhone(String phone) {
    if (!_fullPhoneRe.hasMatch(phone)) return phone;
    final n = phone.substring(3);
    return '+221 ${n.substring(0, 2)} ${n.substring(2, 5)} '
        '${n.substring(5, 7)} ${n.substring(7)}';
  }
}
