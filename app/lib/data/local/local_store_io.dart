import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'local_store.dart';

Future<LocalStore> openStore() async {
  final base = await getApplicationSupportDirectory();
  final dir = Directory('${base.path}${Platform.pathSeparator}plateforme_s2');
  await dir.create(recursive: true);
  return FileStore(dir);
}

class FileStore implements LocalStore {
  FileStore(this.dir);

  final Directory dir;

  File _file(String key) {
    final safe = key.replaceAll(RegExp(r'[^a-zA-Z0-9_.-]'), '_');
    return File('${dir.path}${Platform.pathSeparator}$safe.json');
  }

  @override
  Future<String?> read(String key) async {
    final f = _file(key);
    return await f.exists() ? f.readAsString() : null;
  }

  @override
  Future<void> write(String key, String value) async {
    final f = _file(key);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(value, flush: true);
    await tmp.rename(f.path);
  }

  @override
  Future<void> delete(String key) async {
    final f = _file(key);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<List<String>> keys(String prefix) async {
    final out = <String>[];
    await for (final e in dir.list()) {
      final name = e.uri.pathSegments.last;
      if (name.endsWith('.json') && name.startsWith(prefix)) {
        out.add(name.substring(0, name.length - 5));
      }
    }
    return out;
  }

  @override
  Future<int> size(String prefix) async {
    var total = 0;
    await for (final e in dir.list()) {
      if (e is File && e.uri.pathSegments.last.startsWith(prefix)) {
        total += await e.length();
      }
    }
    return total;
  }
}
