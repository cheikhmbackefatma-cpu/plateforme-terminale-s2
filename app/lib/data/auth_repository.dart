import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/identifiant.dart';
import 'models.dart';

class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Session? get session => _client.auth.currentSession;
  Stream<AuthState> get changes => _client.auth.onAuthStateChange;

  Future<void> signIn(Identifiant id, String password) async {
    await _client.auth.signInWithPassword(email: id.email, password: password);
  }

  /// Vérifie le code d'invitation avant de créer le compte.
  /// Retourne le nom de la classe, ou null si le code est invalide.
  Future<String?> checkInviteCode(String code) async {
    final rows = await _client.rpc(
      'check_invite_code',
      params: {'p_code': code},
    ) as List<dynamic>;
    if (rows.isEmpty) return null;
    return (rows.first as Map<String, dynamic>)['class_name'] as String;
  }

  /// Inscription d'un élève puis rattachement à sa classe.
  Future<void> signUpStudent({
    required String fullName,
    required Identifiant id,
    required String password,
    required String inviteCode,
  }) async {
    final res = await _client.auth.signUp(
      email: id.email,
      password: password,
      data: {'full_name': fullName.trim(), 'phone': id.phone},
    );
    if (res.session == null) {
      throw const AuthException(
        'Compte créé : confirmez votre e-mail puis connectez-vous.',
      );
    }
    await joinClass(inviteCode);
  }

  Future<String> joinClass(String code) async {
    final rows =
        await _client.rpc('join_class', params: {'p_code': code}) as List;
    return (rows.first as Map<String, dynamic>)['class_name'] as String;
  }

  /// Réinitialisation par e-mail. Pour un compte par téléphone,
  /// c'est le prof qui donne un nouveau mot de passe.
  Future<void> sendPasswordReset(String email) =>
      _client.auth.resetPasswordForEmail(email);

  Future<void> updatePassword(String password) =>
      _client.auth.updateUser(UserAttributes(password: password));

  Future<Profile?> loadProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();
    return row == null ? null : Profile.fromJson(row);
  }

  Future<void> signOut() => _client.auth.signOut();
}
