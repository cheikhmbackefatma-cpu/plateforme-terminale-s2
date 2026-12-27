import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/data/models.dart';
import 'package:plateforme_s2/data/session.dart';
import 'package:plateforme_s2/ui/chargement_pages.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'faux_services.dart';

/// Compte connecté dont le serveur répond, ou non (mode avion).
class _Auth extends FauxAuth {
  _Auth(super.client, super.profile, this.id);

  final String id;
  bool offline = false;
  bool connected = true;

  @override
  Session? get session => connected ? super.session : null;

  @override
  String? get userId => id;

  @override
  Future<Profile?> loadProfile() async =>
      offline ? throw StateError('hors ligne') : profile;
}

const _awa = Profile(
  id: 'awa',
  role: Role.eleve,
  fullName: 'Awa Diop',
  phone: '770000000',
);

void main() {
  final client = SupabaseClient(
    'http://localhost',
    'x',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  tearDownAll(client.dispose);

  test('le profil gardé ouvre l\'application sans le serveur', () async {
    final store = MemoryStore();
    await AppSession(_Auth(client, _awa, 'awa'), store: store).refresh();
    await pumpEventQueue();

    final auth = _Auth(client, _awa, 'awa')..offline = true;
    final again = AppSession(auth, store: store);
    await again.restore();
    expect(again.profile?.fullName, 'Awa Diop');
    expect(again.profile?.phone, '770000000');
    expect(again.profile?.isProf, isFalse);
    await again.refresh();
    expect(again.profile?.fullName, 'Awa Diop');
  });

  test('le profil gardé d\'un autre compte n\'est jamais repris', () async {
    final store = MemoryStore();
    await AppSession(_Auth(client, _awa, 'awa'), store: store).refresh();
    await pumpEventQueue();

    final other = AppSession(_Auth(client, _awa, 'moussa'), store: store);
    await other.restore();
    expect(other.profile, isNull);
  });

  test('la déconnexion efface le profil gardé', () async {
    final store = MemoryStore();
    final auth = _Auth(client, _awa, 'awa');
    final session = AppSession(auth, store: store);
    await session.refresh();
    await pumpEventQueue();
    expect(await store.keys(''), hasLength(1));
    auth.connected = false;
    await session.refresh();
    await pumpEventQueue();
    expect(session.profile, isNull);
    expect(await store.keys(''), isEmpty);
  });

  test('pages : un échec se signale, puis « Réessayer » recommence', () async {
    var calls = 0;
    final pages = ChargementPages(() async {
      if (++calls == 1) throw StateError('connexion coupée');
    });
    await pages.load();
    expect((pages.ready, pages.failed), (false, true));
    await Future.wait([pages.load(), pages.load()]);
    expect((pages.ready, pages.failed), (true, false));
    await pages.load();
    expect(calls, 2);
  });
}
