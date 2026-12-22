import '../domain/connexion.dart';
import '../domain/tracking.dart';
import 'evaluation_repository.dart';
import 'models.dart';

/// Évaluation ouverte en ce moment, avec l'avancement des copies.
typedef RunningEvaluation = ({EvaluationInfo info, int received, int expected});

/// Copies papier à corriger pour une évaluation.
typedef PaperToGrade = ({EvaluationInfo info, int count});

/// Résumé de l'accueil du prof, calculé à partir des données déjà lues.
class ProfDashboard {
  const ProfDashboard({
    required this.studentCount,
    required this.online,
    required this.today,
    required this.never,
    required this.toGrade,
    required this.returned,
    required this.running,
    required this.average,
    required this.tracked,
    required this.grid,
  });

  final int studentCount;
  final int online;
  final int today;
  final int never;
  final List<PaperToGrade> toGrade;

  /// Copies renvoyées pas encore rendues : élève et évaluation.
  final List<({String student, EvaluationInfo info})> returned;
  final List<RunningEvaluation> running;

  /// Moyenne des moyennes des élèves, toutes classes confondues.
  final double? average;

  /// Classe montrée dans l'aperçu du suivi (celle de la dernière évaluation).
  final SchoolClass? tracked;

  /// Dernières évaluations de cette classe.
  final TrackingGrid? grid;

  int get toGradeCount => toGrade.fold(0, (s, e) => s + e.count);

  /// Élèves notés de l'aperçu, les moyennes les plus basses d'abord.
  List<TrackedStudent> toWatch(int max) {
    final g = grid;
    if (g == null) return const [];
    final noted =
        [
          for (final s in g.students)
            if (g.studentAverage(s.id) != null) s,
        ]..sort(
          (a, b) => g.studentAverage(a.id)!.compareTo(g.studentAverage(b.id)!),
        );
    return noted.take(max).toList();
  }

  factory ProfDashboard.build({
    required List<SchoolClass> classes,
    required List<StudentRow> students,
    required List<EvaluationInfo> evaluations,
    required List<AttemptRow> attempts,
    required Set<String> reopened,
    required DateTime now,
    int gridColumns = 4,
  }) {
    // Un élève peut être dans plusieurs classes : compté une seule fois.
    final unique = {for (final s in students) s.id: s}.values.toList();
    final byId = {for (final e in evaluations) e.id: e};
    final membersOf = <String, Set<String>>{};
    for (final s in students) {
      if (s.classId != null) {
        membersOf.putIfAbsent(s.classId!, () => {}).add(s.id);
      }
    }

    final waiting = <String, int>{};
    for (final a in attempts) {
      if (a.paperStatus == 'recue' && !reopened.contains(a.id)) {
        waiting[a.evaluationId] = (waiting[a.evaluationId] ?? 0) + 1;
      }
    }

    final published = evaluations.where((e) => e.published).toList()
      ..sort((a, b) => a.opensAt.compareTo(b.opensAt));

    TrackedResult result(AttemptRow a) => TrackedResult(
      studentId: a.studentId,
      evaluationId: a.evaluationId,
      submittedAt: a.submittedAt,
      note20: a.note20,
    );
    TrackedEvaluation tracked(EvaluationInfo e) =>
        TrackedEvaluation(id: e.id, title: e.title, date: e.opensAt);

    final all = TrackingGrid.build(
      evaluations: published.map(tracked).toList(),
      students: [for (final s in unique) TrackedStudent(s.id, s.fullName)],
      results: attempts.map(result).toList(),
    );

    // Aperçu : la classe de la dernière évaluation qui a déjà des notes.
    final last = published.reversed
        .where((e) => all.evaluationAverage(e.id) != null)
        .firstOrNull;
    TrackingGrid? grid;
    if (last != null) {
      final evals = published
          .where(
            (e) =>
                e.classId == last.classId &&
                all.evaluationAverage(e.id) != null,
          )
          .toList();
      final members = membersOf[last.classId] ?? const {};
      grid = TrackingGrid.build(
        evaluations: evals
            .skip(evals.length > gridColumns ? evals.length - gridColumns : 0)
            .map(tracked)
            .toList(),
        students: [
          for (final s in unique)
            if (members.contains(s.id)) TrackedStudent(s.id, s.fullName),
        ],
        results: attempts.map(result).toList(),
      );
    }

    return ProfDashboard(
      studentCount: unique.length,
      online: unique
          .where((s) => etatConnexion(s, now) == EtatConnexion.enLigne)
          .length,
      today: unique
          .where((s) => s.lastSeenAt != null && memeJour(s.lastSeenAt!, now))
          .length,
      never: unique.where((s) => s.lastSeenAt == null).length,
      toGrade: [
        for (final e in waiting.entries)
          if (byId[e.key] case final info?) (info: info, count: e.value),
      ]..sort((a, b) => a.info.opensAt.compareTo(b.info.opensAt)),
      returned: [
        for (final a in attempts)
          if (reopened.contains(a.id))
            if (byId[a.evaluationId] case final info?)
              (student: a.studentName, info: info),
      ],
      running: [
        for (final e in published)
          if (e.isOpen(now) && !e.withdrawn)
            (
              info: e,
              received: {
                for (final a in attempts)
                  if (a.evaluationId == e.id && !reopened.contains(a.id))
                    a.studentId,
              }.length,
              expected: membersOf[e.classId]?.length ?? 0,
            ),
      ],
      average: all.classAverage(),
      tracked: last == null
          ? null
          : classes.where((c) => c.id == last.classId).firstOrNull,
      grid: grid,
    );
  }
}

/// Titre court d'une colonne : « Devoir n°2 – Limites » → « Dev. 2 ».
String shortEvaluationTitle(String title) {
  final m = RegExp(
    r'^\s*(\p{L}{3})\p{L}*\D{0,6}?(\d+)',
    unicode: true,
  ).firstMatch(title);
  if (m != null) return '${m[1]}. ${m[2]}';
  final t = title.trim();
  return t.length <= 7 ? t : '${t.substring(0, 6)}…';
}
