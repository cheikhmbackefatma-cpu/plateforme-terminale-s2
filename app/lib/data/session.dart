import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_repository.dart';
import 'local/local_store.dart';
import 'models.dart';

/// État de connexion partagé par toute l'app (écouté par le routeur).
class AppSession extends ChangeNotifier {
  AppSession(this.auth, {this._store}) {
    _sub = auth.changes.listen((state) {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        recoveringPassword = true;
      }
      refresh();
    });
  }

  final AuthRepository auth;

  /// Garde le profil sur l'appareil : ouverture sans attendre le serveur.
  final LocalStore? _store;
  static const _profileKey = 'profil';

  late final StreamSubscription<AuthState> _sub;

  Profile? profile;
  bool loading = true;
  bool recoveringPassword = false;
  String? error;

  bool get signedIn => auth.session != null;

  /// Lien de réinitialisation reçu par e-mail, ou mot de passe provisoire à remplacer.
  bool get mustChoosePassword =>
      recoveringPassword || (profile?.mustChangePassword ?? false);

  /// Reprend le profil gardé à la dernière ouverture, s'il est bien celui du
  /// compte connecté. [refresh] le met ensuite à jour depuis le serveur.
  Future<void> restore() async {
    if (!signedIn || profile != null) return;
    try {
      final raw = await _store?.read(_profileKey);
      if (raw == null) return;
      final saved = Profile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      if (saved.id != auth.userId || profile != null) return;
      profile = saved;
      notifyListeners();
    } catch (e) {
      debugPrint('Profil gardé illisible : $e');
    }
  }

  Future<void> _save(Profile? p) async {
    try {
      await (p == null
          ? _store?.delete(_profileKey)
          : _store?.write(_profileKey, jsonEncode(p.toJson())));
    } catch (e) {
      debugPrint('Profil non gardé : $e');
    }
  }

  Future<void> refresh() async {
    loading = true;
    notifyListeners();
    try {
      profile = signedIn ? await auth.loadProfile() : null;
      error = null;
      unawaited(_save(profile));
    } catch (e) {
      error = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> passwordRecovered() async {
    recoveringPassword = false;
    await refresh();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
