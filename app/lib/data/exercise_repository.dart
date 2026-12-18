import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/exercise.dart';

class ExerciseSummary {
  const ExerciseSummary({
    required this.id,
    required this.chapterId,
    required this.title,
    required this.difficulty,
    required this.status,
    required this.source,
    required this.practice,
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

  Future<List<ExerciseSummary>> list({
    int? chapterId,
    ExerciseStatus? status,
  }) async {
    var query = _client
        .from('exercises')
        .select(
          'id, chapter_id, title, difficulty, status, source, practice, questions(count)',
        );
    if (chapterId != null) query = query.eq('chapter_id', chapterId);
    if (status != null) query = query.eq('status', status.name);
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

  Future<void> delete(String id) =>
      _client.from('exercises').delete().eq('id', id);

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
}
