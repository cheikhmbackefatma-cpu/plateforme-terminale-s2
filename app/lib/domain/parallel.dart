/// Envois de fichiers menés de front : l'essentiel du temps d'un petit fichier
/// est l'attente de la réponse du serveur.
const parallelUploads = 4;

/// Applique [action] à chaque élément, [limit] à la fois, et rend les
/// résultats dans l'ordre de départ.
///
/// En cas d'échec, rien de nouveau n'est lancé et l'erreur n'est rendue
/// qu'une fois les actions en cours terminées : l'appelant peut faire le
/// ménage sans qu'un envoi arrive après coup.
Future<List<R>> mapParallel<T, R>(
  List<T> items,
  int limit,
  Future<R> Function(int index, T item) action,
) async {
  final results = List<R?>.filled(items.length, null);
  (Object, StackTrace)? failure;
  var next = 0;
  Future<void> worker() async {
    while (next < items.length && failure == null) {
      final i = next++;
      try {
        results[i] = await action(i, items[i]);
      } catch (e, s) {
        failure ??= (e, s);
      }
    }
  }

  await Future.wait([for (var w = 0; w < limit; w++) worker()]);
  if (failure case (final e, final s)) Error.throwWithStackTrace(e, s);
  return results.cast<R>();
}
