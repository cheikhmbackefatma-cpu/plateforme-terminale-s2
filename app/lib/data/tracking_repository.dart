import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/exercise.dart';
import '../domain/tracking.dart';
import 'class_repository.dart';
import 'evaluation_repository.dart';
import 'exercise_repository.dart';

/// Données brutes de la grille de suivi.
class TrackingData {
  const TrackingData({
    required this.evaluations,
    required this.students,
    required this.results,
    required this.chapters,
  });

  final List<TrackedEvaluation> evaluations;
  final List<TrackedStudent> students;
  final List<TrackedResult> results;
  final List<Chapter> chapters;
}

/// Réussite à une question d'une évaluation (tableau de bord du prof).
class QuestionStat {
  const QuestionStat({
    required this.position,
    required this.prompt,
    required this.points,
    required this.attempts,
    required this.answered,
    required this.correct,
  });

  final int position;
  final String prompt;
  final double points;
  final int attempts;
  final int answered;
  final int correct;

  double? get successRate => attempts == 0 ? null : correct / attempts;

  factory QuestionStat.fromJson(Map<String, dynamic> j) => QuestionStat(
    position: j['q_position'] as int,
    prompt: j['prompt'] as String? ?? '',
    points: (j['points'] as num).toDouble(),
    attempts: j['attempts'] as int,
    answered: j['answered'] as int,
    correct: j['correct'] as int,
  );
}

class TrackingRepository {
  TrackingRepository(
    this._client,
    this._evaluations,
    this._classes,
    this._exercises,
  );

  final SupabaseClient _client;
  final EvaluationRepository _evaluations;
  final ClassRepository _classes;
  final ExerciseRepository _exercises;

  ClassRepository get classes => _classes;

  Future<Map<String, Set<int>>> _chaptersByEvaluation() async {
    final rows = await _client.rpc('evaluation_chapters') as List;
    final map = <String, Set<int>>{};
    for (final r in rows) {
      map
          .putIfAbsent(r['evaluation_id'] as String, () => {})
          .add(r['chapter_id'] as int);
    }
    return map;
  }

  Future<Map<String, double>> _averages() async {
    final rows = await _client.rpc('evaluation_averages') as List;
    return {
      for (final r in rows)
        r['evaluation_id'] as String: (r['average'] as num).toDouble(),
    };
  }

  static TrackedResult _result(AttemptRow a) => TrackedResult(
    studentId: a.studentId,
    evaluationId: a.evaluationId,
    submittedAt: a.submittedAt,
    note20: a.note20,
    paperPending: a.note20 == null && a.paperStatus != 'aucune',
  );

  /// Vue du prof : tous les élèves et toutes les évaluations publiées d'une classe.
  Future<TrackingData> forClass(String classId) async {
    final chapters = await _exercises.chapters();
    final byEval = await _chaptersByEvaluation();
    final all = await _evaluations.attempts();
    // Retirée : gardée dans la grille seulement si des copies ont été reçues.
    final done = {for (final a in all) a.evaluationId};
    final evals = (await _evaluations.listAll())
        .where(
          (e) =>
              e.classId == classId &&
              e.published &&
              (!e.withdrawn || done.contains(e.id)),
        )
        .toList();
    final students = await _classes.students(classId: classId);
    final ids = {for (final e in evals) e.id};
    final attempts = all.where((a) => ids.contains(a.evaluationId)).toList();
    return TrackingData(
      chapters: chapters,
      evaluations: [
        for (final e in evals)
          TrackedEvaluation(
            id: e.id,
            title: e.title,
            date: e.opensAt,
            chapters: byEval[e.id] ?? const {},
          ),
      ],
      students: [for (final s in students) TrackedStudent(s.id, s.fullName)],
      results: attempts.map(_result).toList(),
    );
  }

  /// Vue de l'élève : sa propre ligne, avec la moyenne de la classe
  /// (visible après la fermeture de chaque évaluation).
  Future<TrackingData> mine(String studentId, String studentName) async {
    final chapters = await _exercises.chapters();
    final byEval = await _chaptersByEvaluation();
    final averages = await _averages();
    final (evals, _) = await _evaluations.studentList();
    final attempts = await _evaluations.myServerAttempts();
    return TrackingData(
      chapters: chapters,
      evaluations: [
        for (final e in evals)
          TrackedEvaluation(
            id: e.id,
            title: e.title,
            date: e.opensAt,
            chapters: byEval[e.id] ?? const {},
            classAverage: averages[e.id],
          ),
      ],
      students: [TrackedStudent(studentId, studentName)],
      results: attempts.map(_result).toList(),
    );
  }

  Future<List<QuestionStat>> questionStats(String evaluationId) async {
    final rows = await _client.rpc(
      'question_stats',
      params: {'p_evaluation_id': evaluationId},
    ) as List;
    return [
      for (final r in rows) QuestionStat.fromJson(r as Map<String, dynamic>),
    ];
  }
}
