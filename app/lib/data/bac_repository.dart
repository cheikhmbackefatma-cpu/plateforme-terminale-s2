import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../domain/bac_paper.dart';
import 'local/local_store.dart';

/// La base n'a pas encore la mise à jour SQL de BACSEN (migration 11).
class BacsenNotInstalled implements Exception {
  @override
  String toString() => 'BACSEN n\'est pas encore installé sur le serveur.';
}

/// L'épreuve (année, session, matière) est déjà publiée.
class BacPaperExists implements Exception {}

/// Épreuves du bac (BACSEN) : publication par le prof, lecture par l'élève.
class BacRepository {
  BacRepository(this._client, this._store);

  final SupabaseClient _client;
  final LocalStore _store;

  static const bucket = 'bacsen';
  static const _table = 'bac_papers';
  static const _listKey = 'bacsen_list';
  static const _pagePrefix = 'bacsen_page_';

  final _memory = <String, Uint8List>{};

  /// Liste des épreuves ; hors ligne, la dernière liste vue sur l'appareil.
  Future<(List<BacPaper>, bool fromCache)> list() async {
    try {
      final rows = await _client
          .from(_table)
          .select('id, year, session, subject, pages, correction_pages');
      await _store.write(_listKey, jsonEncode(rows));
      final papers = rows.map(BacPaper.fromJson).toList();
      await _forgetOldPages(papers);
      return (papers, false);
    } on PostgrestException catch (e) {
      // Table absente : la mise à jour SQL n'a pas été collée.
      if (e.code == 'PGRST205' || e.code == '42P01') throw BacsenNotInstalled();
      rethrow;
    } catch (_) {
      final cached = await _store.read(_listKey);
      if (cached == null) rethrow;
      return (
        [
          for (final r in jsonDecode(cached) as List)
            BacPaper.fromJson(r as Map<String, dynamic>),
        ],
        true,
      );
    }
  }

  Future<BacPaper?> byId(String id) async {
    final (papers, _) = await list();
    return papers.where((p) => p.id == id).firstOrNull;
  }

  /// Page d'une épreuve : mémoire, puis appareil, puis serveur.
  Future<Uint8List> page(String path) async {
    final known = _memory[path];
    if (known != null) return known;
    final saved = await _store.read('$_pagePrefix$path');
    return _memory[path] = saved != null
        ? base64Decode(saved)
        : await _client.storage.from(bucket).download(path);
  }

  /// Garde toutes les pages sur l'appareil, pour les lire sans internet.
  Future<void> keepOffline(BacPaper p) async {
    for (final path in p.allPages) {
      await _store.write('$_pagePrefix$path', base64Encode(await page(path)));
    }
  }

  Future<bool> isOffline(BacPaper p) async {
    final saved = (await _store.keys(_pagePrefix)).toSet();
    return p.allPages.every((path) => saved.contains('$_pagePrefix$path'));
  }

  /// Libère la place des épreuves remplacées ou retirées par le prof.
  Future<void> _forgetOldPages(List<BacPaper> papers) async {
    final wanted = {
      for (final p in papers)
        for (final path in p.allPages) '$_pagePrefix$path',
    };
    for (final key in await _store.keys(_pagePrefix)) {
      if (!wanted.contains(key)) await _store.delete(key);
    }
  }

  // ------------------------------------------------------------------ prof

  /// Publie une épreuve, ou modifie [previous]. [pages] et [correction] sont
  /// les nouvelles pages ; null = garder celles déjà en ligne.
  Future<String> save({
    BacPaper? previous,
    required int year,
    required BacSession session,
    required String subject,
    List<Uint8List>? pages,
    List<Uint8List>? correction,
  }) async {
    final sent = <String>[];
    try {
      final pagePaths = pages == null
          ? previous!.pages
          : await _upload(pages, 'epreuve', sent);
      final correctionPaths = correction == null
          ? previous?.correctionPages ?? const <String>[]
          : await _upload(correction, 'correction', sent);
      final data = {
        'year': year,
        'session': session.name,
        'subject': subject,
        'pages': pagePaths,
        'correction_pages': correctionPaths,
      };
      final row = previous == null
          ? await _client.from(_table).insert(data).select('id').single()
          : await _client
                .from(_table)
                .update(data)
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
    } catch (e) {
      // Rien n'est publié : on ne laisse pas de pages orphelines.
      await _removeFiles(sent);
      if (e is PostgrestException && e.code == '23505') throw BacPaperExists();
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
    final paths = <String>[];
    for (final (i, bytes) in pages.indexed) {
      final path = '$id-$kind-${i + 1}.jpg';
      await _client.storage
          .from(bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      sent.add(path);
      paths.add(path);
      _memory[path] = bytes;
    }
    return paths;
  }

  Future<void> delete(BacPaper p) async {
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

  /// Prévient tous les élèves. Renvoie false si la notification n'est pas
  /// partie (fonction serveur pas à jour, réseau…).
  Future<bool> notifyStudents(String id, {bool correction = false}) async {
    try {
      final res = await _client.functions.invoke(
        'notify-class',
        body: {'bac_paper_id': id, 'correction': correction},
      );
      return res.status == 200;
    } catch (_) {
      return false;
    }
  }
}
