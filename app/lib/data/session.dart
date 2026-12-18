import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_repository.dart';
import 'models.dart';

/// État de connexion partagé par toute l'app (écouté par le routeur).
class AppSession extends ChangeNotifier {
  AppSession(this.auth) {
    _sub = auth.changes.listen((state) {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        recoveringPassword = true;
      }
      refresh();
    });
  }

  final AuthRepository auth;
  late final StreamSubscription<AuthState> _sub;

  Profile? profile;
  bool loading = true;
  bool recoveringPassword = false;
  String? error;

  bool get signedIn => auth.session != null;

  /// Lien de réinitialisation reçu par e-mail, ou mot de passe provisoire à remplacer.
  bool get mustChoosePassword =>
      recoveringPassword || (profile?.mustChangePassword ?? false);

  Future<void> refresh() async {
    loading = true;
    notifyListeners();
    try {
      profile = signedIn ? await auth.loadProfile() : null;
      error = null;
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
