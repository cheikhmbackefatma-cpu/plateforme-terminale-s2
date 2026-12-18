import 'local_store.dart';

Future<LocalStore> openStore() async => MemoryStore();

class MemoryStore implements LocalStore {
  final _data = <String, String>{};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);

  @override
  Future<List<String>> keys(String prefix) async =>
      _data.keys.where((k) => k.startsWith(prefix)).toList();

  @override
  Future<int> size(String prefix) async => _data.entries
      .where((e) => e.key.startsWith(prefix))
      .fold<int>(0, (s, e) => s + e.value.length);
}
