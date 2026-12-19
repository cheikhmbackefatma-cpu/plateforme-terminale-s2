import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'local_store.dart';
import 'local_store_memory.dart';

/// Stockage du navigateur (IndexedDB) : les paquets, les copies et les photos
/// restent sur l'iPhone même si la page est fermée ou le téléphone éteint.
Future<LocalStore> openStore() async {
  try {
    // Demande au navigateur de ne pas effacer ces données pour faire de la place.
    unawaited(
      web.window.navigator.storage.persist().toDart.catchError(
        (_) => false.toJS,
      ),
    );
    final req = web.window.indexedDB.open('plateforme_s2', 1);
    req.onupgradeneeded = ((web.Event _) {
      (req.result as web.IDBDatabase).createObjectStore(_kv);
    }).toJS;
    final db = await _done(req) as web.IDBDatabase;
    return IndexedDbStore(db);
  } catch (_) {
    // Navigation privée ou IndexedDB indisponible : en mémoire seulement.
    return MemoryStore();
  }
}

const _kv = 'kv';

Future<JSAny?> _done(web.IDBRequest r) {
  final c = Completer<JSAny?>();
  r.onsuccess = ((web.Event _) => c.complete(r.result)).toJS;
  r.onerror = ((web.Event _) => c.completeError(
    StateError(r.error?.message ?? 'IndexedDB'),
  )).toJS;
  return c.future;
}

Future<void> _committed(web.IDBTransaction t) {
  final c = Completer<void>();
  t.oncomplete = ((web.Event _) => c.complete()).toJS;
  t.onerror = ((web.Event _) => c.completeError(
    StateError(t.error?.message ?? 'IndexedDB'),
  )).toJS;
  t.onabort =
      ((web.Event _) => c.isCompleted
              ? null
              : c.completeError(StateError('IndexedDB annulé')))
          .toJS;
  return c.future;
}

class IndexedDbStore implements LocalStore {
  IndexedDbStore(this.db);

  final web.IDBDatabase db;

  web.IDBObjectStore _store(web.IDBTransaction t) => t.objectStore(_kv);

  web.IDBKeyRange _prefix(String p) =>
      web.IDBKeyRange.bound(p.toJS, '$p\uffff'.toJS);

  @override
  Future<String?> read(String key) async {
    final t = db.transaction(_kv.toJS, 'readonly');
    final v = await _done(_store(t).get(key.toJS));
    return v.isA<JSString>() ? (v as JSString).toDart : null;
  }

  @override
  Future<void> write(String key, String value) async {
    final t = db.transaction(_kv.toJS, 'readwrite');
    _store(t).put(value.toJS, key.toJS);
    // On attend la fin de la transaction : la copie est alors bien écrite.
    await _committed(t);
  }

  @override
  Future<void> delete(String key) async {
    final t = db.transaction(_kv.toJS, 'readwrite');
    _store(t).delete(key.toJS);
    await _committed(t);
  }

  @override
  Future<List<String>> keys(String prefix) async {
    final t = db.transaction(_kv.toJS, 'readonly');
    final r = await _done(_store(t).getAllKeys(_prefix(prefix)));
    return [for (final k in (r as JSArray<JSString>).toDart) k.toDart];
  }

  @override
  Future<int> size(String prefix) async {
    final t = db.transaction(_kv.toJS, 'readonly');
    final r = await _done(_store(t).getAll(_prefix(prefix)));
    return (r as JSArray<JSString>).toDart.fold<int>(
      0,
      (s, v) => s + v.toDart.length,
    );
  }
}
