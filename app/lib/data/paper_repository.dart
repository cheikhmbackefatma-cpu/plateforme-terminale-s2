import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../domain/parallel.dart';
import '../domain/pdf_paper.dart';
import 'local/local_store.dart';

/// La base n'a pas encore la mise à jour SQL de cette partie.
class PapersNotInstalled implements Exception {
  @override
  String toString() =>
      'Cette partie n\'est pas encore installée sur le serveur.';
}

/// Sujets en PDF et leurs corrections : publication par le prof, lecture par
/// l'élève, copie gardée sur l'appareil.
abstract class PaperRepository<T extends PdfPaper> {
  PaperRepository(
    this._client,
    this._store, {
    required this._table,
    required this._columns,
    required this.bucket,
    required this._fromJson,
  });

  final SupabaseClient _client;
  final LocalStore _store;

  /// Espace de stockage ; il nomme aussi les copies gardées sur l'appareil.
  final String bucket;
  final String _table;
  final String _columns;
  final T Function(Map<String, dynamic>) _fromJson;

  String get _listKey => '${bucket}_list';
  String get _pagePrefix => '${bucket}_page_';

  final _memory = <String, Uint8List>{};

  /// Liste des sujets ; hors ligne, la dernière liste vue sur l'appareil.
  Future<(List<T>, bool fromCache)> list() async {
    try {
      final rows = await _client.from(_table).select(_columns);
      await _store.write(_listKey, jsonEncode(rows));
      final papers = rows.map(_fromJson).toList();
      await _forgetOldPages(papers);
      return (papers, false);
    } on PostgrestException catch (e) {
      // Table absente : la mise à jour SQL n'a pas été collée.
      if (e.code == 'PGRST205' || e.code == '42P01') throw PapersNotInstalled();
      rethrow;
    } catch (_) {
      final cached = await _store.read(_listKey);
      if (cached == null) rethrow;
      return (
        [
          for (final r in jsonDecode(cached) as List)
            _fromJson(r as Map<String, dynamic>),
        ],
        true,
      );
    }
  }

  Future<T?> byId(String id) async {
    final (papers, _) = await list();
    return papers.where((p) => p.id == id).firstOrNull;
  }

  /// Page d'un sujet : mémoire, puis appareil, puis serveur.
  Future<Uint8List> page(String path) async {
    final known = _memory[path];
    if (known != null) return known;
    final saved = await _store.read('$_pagePrefix$path');
    return _memory[path] = saved != null
        ? base64Decode(saved)
        : await _client.storage.from(bucket).download(path);
  }

  /// Garde toutes les pages sur l'appareil, pour les lire sans internet.
  Future<void> keepOffline(T p) async {
    for (final path in p.allPages) {
      await _store.write('$_pagePrefix$path', base64Encode(await page(path)));
    }
  }

  Future<bool> isOffline(T p) async {
    final saved = (await _store.keys(_pagePrefix)).toSet();
    return p.allPages.every((path) => saved.contains('$_pagePrefix$path'));
  }

  /// Libère la place des sujets remplacés ou retirés par le prof.
  Future<void> _forgetOldPages(List<T> papers) async {
    final wanted = {
      for (final p in papers)
        for (final path in p.allPages) '$_pagePrefix$path',
    };
    for (final key in await _store.keys(_pagePrefix)) {
      if (!wanted.contains(key)) await _store.delete(key);
    }
  }

  // ------------------------------------------------------------------ prof

  /// Publie un sujet décrit par [data], ou modifie [previous]. [pages] et
  /// [correction] sont les nouvelles pages ; null = garder celles déjà en
  /// ligne. [kind] sert au nom des fichiers.
  Future<String> publish({
    T? previous,
    required Map<String, dynamic> data,
    required String kind,
    List<Uint8List>? pages,
    List<Uint8List>? correction,
  }) async {
    final sent = <String>[];
    try {
      final pagePaths = pages == null
          ? previous!.pages
          : await _upload(pages, kind, sent);
      final correctionPaths = correction == null
          ? previous?.correctionPages ?? const <String>[]
          : await _upload(correction, 'correction', sent);
      final values = {
        ...data,
        'pages': pagePaths,
        'correction_pages': correctionPaths,
      };
      final row = previous == null
          ? await _client.from(_table).insert(values).select('id').single()
          : await _client
                .from(_table)
                .update(values)
                .eq('id', previous.id)
                .select('id')
                .single();
      if (previous != null) {
        final kept = {...pagePaths, ...correctionPaths};
        await _removeFiles([
          for (final p in previous.allPages)
            if (!kept.contains(p)) p,
        ]);
      }
      return row['id'] as String;
    } catch (_) {
      // Rien n'est publié : on ne laisse pas de pages orphelines.
      await _removeFiles(sent);
      rethrow;
    }
  }

  Future<List<String>> _upload(
    List<Uint8List> pages,
    String kind,
    List<String> sent,
  ) async {
    // Nom sans dossier : il sert aussi de clé de stockage sur l'appareil.
    final id = const Uuid().v4();
    return mapParallel(pages, parallelUploads, (i, bytes) async {
      final path = '$id-$kind-${i + 1}.jpg';
      await _client.storage
          .from(bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      sent.add(path);
      _memory[path] = bytes;
      return path;
    });
  }

  Future<void> delete(T p) async {
    await _client.from(_table).delete().eq('id', p.id);
    await _removeFiles(p.allPages);
  }

  /// Ménage dans le stockage : un échec ici ne gêne personne.
  Future<void> _removeFiles(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _client.storage.from(bucket).remove(paths);
    } catch (_) {}
  }
}
