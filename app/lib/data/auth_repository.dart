import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/identifiant.dart';
import 'models.dart';

/// Connexion. Les comptes élèves sont créés par le prof (pas d'inscription libre).
class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Session? get session => _client.auth.currentSession;
  Stream<AuthState> get changes => _client.auth.onAuthStateChange;

  Future<void> signIn(Identifiant id, String password) async {
    await _client.auth.signInWithPassword(email: id.email, password: password);
  }

  /// Réinitialisation par e-mail. Pour un compte par téléphone,
  /// c'est le prof qui donne un nouveau mot de passe provisoire.
  Future<void> sendPasswordReset(String email) =>
      _client.auth.resetPasswordForEmail(email);

  /// Nouveau mot de passe choisi par l'utilisateur (remplace le provisoire).
  Future<void> updatePassword(String password) async {
    await _client.auth.updateUser(UserAttributes(password: password));
    await _client.rpc('password_changed');
  }

  String? get userId => _client.auth.currentUser?.id;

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
