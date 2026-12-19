import 'local_store_memory.dart'
    if (dart.library.io) 'local_store_io.dart'
    if (dart.library.js_interop) 'local_store_web.dart'
    as impl;

/// Stockage local des paquets et des copies (hors ligne).
///
/// Sur Android, iPhone et Windows : un fichier JSON par élément, écrit de façon
/// atomique (fichier temporaire puis renommage) pour ne jamais perdre une copie,
/// même si le téléphone s'éteint pendant l'écriture.
/// Sur le web (site du prof, version élève pour iPhone) : IndexedDB du navigateur.
abstract class LocalStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<List<String>> keys(String prefix);

  /// Taille totale en octets des éléments dont la clé commence par [prefix].
  Future<int> size(String prefix);

  static Future<LocalStore> open() => impl.openStore();
}
