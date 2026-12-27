import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/ai_import.dart';
import '../domain/exercise.dart';
import '../domain/parallel.dart';

class ExerciseSummary {
  const ExerciseSummary({
    required this.id,
    required this.chapterId,
    required this.title,
    required this.difficulty,
    required this.status,
    required this.source,
    required this.practice,
    this.pageCount = 0,
    this.archived = false,
    required this.questionCount,
  });

  final String id;
  final int chapterId;
  final String title;
  final int difficulty;
  final ExerciseStatus status;
  final String source;
  final bool practice;
  final int questionCount;

  /// Nombre de pages d'énoncé (PDF converti en images).
  final int pageCount;

  /// Rangé dans les archives (exercice déjà traité).
  final bool archived;

  /// Exercice déposé en PDF, sans question.
  bool get isPdfOnly => questionCount == 0 && pageCount > 0;

  factory ExerciseSummary.fromJson(Map<String, dynamic> j) {
    final q = j['questions'];
    return ExerciseSummary(
      id: j['id'] as String,
      chapterId: j['chapter_id'] as int,
      title: j['title'] as String,
      difficulty: j['difficulty'] as int,
      status: j['status'] == 'publie'
          ? ExerciseStatus.publie
          : ExerciseStatus.brouillon,
      source: j['source'] as String,
      practice: j['practice'] as bool,
      questionCount: q is List && q.isNotEmpty
          ? (q.first as Map)['count'] as int
          : 0,
      pageCount: (j['images'] as List?)?.length ?? 0,
      archived: j['archived'] as bool? ?? false,
    );
  }
}

class ExerciseRepository {
  ExerciseRepository(this._client);

  final SupabaseClient _client;
  static const bucket = 'exercise-images';

  List<Chapter>? _chapters;
  final _imageCache = <String, Uint8List>{};

  Future<List<Chapter>> chapters() async {
    if (_chapters != null) return _chapters!;
    final rows = await _client.from('chapters').select().order('position');
    return _chapters = rows.map(Chapter.fromJson).toList();
  }

  /// Exercices de la banque. [archived] : false = banque courante,
  /// true = archives, null = tous.
  Future<List<ExerciseSummary>> list({
    int? chapterId,
    ExerciseStatus? status,
    bool? archived = false,
  }) async {
    var query = _client
        .from('exercises')
        .select(
          'id, chapter_id, title, difficulty, status, source, practice, images, archived, questions(count)',
        );
    if (chapterId != null) query = query.eq('chapter_id', chapterId);
    if (status != null) query = query.eq('status', status.name);
    if (archived != null) query = query.eq('archived', archived);
    final rows = await query.order('updated_at', ascending: false);
    return rows.map(ExerciseSummary.fromJson).toList();
  }

  /// Exercice complet avec ses questions et, si autorisé, ses corrigés.
  Future<Exercise> load(String id) async {
    final row = await _client
        .from('exercises')
        .select('*, questions(*, question_keys(answer, explanation))')
        .eq('id', id)
        .single();
    return Exercise.fromJson(row);
  }

  Future<String> save(Exercise e, {required bool publish}) async {
    final id = await _client.rpc(
      'save_exercise',
      params: {'p_exercise': e.toJson(publish: publish)},
    );
    return id as String;
  }

  /// Range un exercice déjà traité dans les archives (ou l'en sort).
  Future<void> setArchived(String id, bool archived) =>
      _client.from('exercises').update({'archived': archived}).eq('id', id);

  Future<void> delete(String id) =>
      _client.from('exercises').delete().eq('id', id);

  /// Envoie les pages d'un énoncé, plusieurs à la fois ; chemins dans l'ordre.
  Future<List<String>> uploadPages(List<Uint8List> pages, String name) =>
      mapParallel(
        pages,
        parallelUploads,
        (i, page) => uploadImage(page, '$name-page${i + 1}.jpg'),
      );

  Future<String> uploadImage(Uint8List bytes, String fileName) async {
    final ext = fileName.split('.').last.toLowerCase();
    final mime = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final path =
        '${DateTime.now().millisecondsSinceEpoch}-${fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}';
    await _client.storage
        .from(bucket)
        .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
    _imageCache[path] = bytes;
    return path;
  }

  Future<Uint8List> image(String path) async =>
      _imageCache[path] ??= await _client.storage.from(bucket).download(path);

  /// Demande à l'IA du serveur (fonction generate-qcm) de produire le QCM.
  /// Renvoie le texte JSON de l'IA, à lire avec [parseAiResponse].
  /// Lève [AiNotConfiguredException] si la clé de l'IA n'est pas installée.
  Future<String> generateWithAi(String prompt, List<AiFile> files) async {
    try {
      final res = await _client.functions.invoke(
        'generate-qcm',
        body: {
          'prompt': prompt,
          'files': [
            for (final f in files)
              {'mime_type': f.mimeType, 'data': base64Encode(f.bytes)},
          ],
        },
      );
      final data = res.data;
      final text = data is Map ? data['text'] : null;
      if (text is! String || text.trim().isEmpty) {
        throw const FormatException('L\'IA n\'a rien renvoyé. Réessayez.');
      }
      return text;
    } on FunctionException catch (e) {
      // 404 : fonction pas encore déployée ; 501 : clé absente.
      if (e.status == 404 || e.status == 501) {
        throw const AiNotConfiguredException();
      }
      rethrow;
    } on ClientException {
      // Sur le site, une fonction absente ressemble à une coupure réseau.
      if (kIsWeb) throw const AiNotConfiguredException();
      rethrow;
    }
  }
}
