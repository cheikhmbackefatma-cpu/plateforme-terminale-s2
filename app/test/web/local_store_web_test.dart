@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/data/local/local_store.dart';
import 'package:plateforme_s2/data/local/local_store_web.dart';

/// Stockage IndexedDB de la version web (lancer avec --platform chrome).
void main() {
  test('écrit, relit, liste et supprime dans IndexedDB', () async {
    final store = await LocalStore.open();
    expect(store, isA<IndexedDbStore>());
    await store.write('attempt_1', '{"a":1}');
    await store.write('attempt_2', 'xx');
    await store.write('pkg_1', 'yyy');
    expect(await store.read('attempt_1'), '{"a":1}');
    expect((await store.keys('attempt_'))..sort(), ['attempt_1', 'attempt_2']);
    expect(await store.size('attempt_'), 9);
    await store.delete('attempt_1');
    expect(await store.read('attempt_1'), isNull);

    // Les données survivent à une réouverture (page fermée puis rouverte).
    final again = await LocalStore.open();
    expect(await again.read('pkg_1'), 'yyy');
  });
}
