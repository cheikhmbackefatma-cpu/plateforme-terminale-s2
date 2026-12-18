/// Grille de suivi : une ligne par élève, une colonne par évaluation
/// (ordre chronologique), la note finale sur 20 dans chaque case.
library;

class TrackedEvaluation {
  const TrackedEvaluation({
    required this.id,
    required this.title,
    required this.date,
    this.chapters = const {},
    this.classAverage,
  });

  final String id;
  final String title;
  final DateTime date;
  final Set<int> chapters;

  /// Moyenne de la classe donnée par le serveur (vue élève).
  final double? classAverage;
}

class TrackedStudent {
  const TrackedStudent(this.id, this.name);
  final String id;
  final String name;
}

/// Résultat d'un élève à une évaluation.
class TrackedResult {
  const TrackedResult({
    required this.studentId,
    required this.evaluationId,
    required this.submittedAt,
    this.note20,
    this.paperPending = false,
  });

  final String studentId;
  final String evaluationId;
  final DateTime submittedAt;
  final double? note20;

  /// Copie rendue mais partie papier pas encore corrigée.
  final bool paperPending;
}

enum NoteLevel { faible, moyen, bon }

/// < 10 rouge, 10 à 14 orange, > 14 vert (cahier des charges).
NoteLevel levelOf(double note) => note < 10
    ? NoteLevel.faible
    : note <= 14
    ? NoteLevel.moyen
    : NoteLevel.bon;

double? _mean(Iterable<double> v) =>
    v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;

class TrackingGrid {
  TrackingGrid._(this.evaluations, this.students, this._cells);

  /// Construit la grille. Filtres : chapitre (évaluations qui le couvrent) et
  /// période (date de l'évaluation comprise dans [from, to]). Si un élève a
  /// plusieurs copies pour une évaluation, la dernière rendue compte.
  factory TrackingGrid.build({
    required List<TrackedEvaluation> evaluations,
    required List<TrackedStudent> students,
    required List<TrackedResult> results,
    int? chapter,
    DateTime? from,
    DateTime? to,
  }) {
    final evals =
        evaluations
            .where(
              (e) =>
                  (chapter == null || e.chapters.contains(chapter)) &&
                  (from == null || !e.date.isBefore(from)) &&
                  (to == null || !e.date.isAfter(to)),
            )
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    final ids = {for (final e in evals) e.id};
    final cells = <(String, String), TrackedResult>{};
    for (final r in results) {
      if (!ids.contains(r.evaluationId)) continue;
      final key = (r.studentId, r.evaluationId);
      final prev = cells[key];
      if (prev == null || r.submittedAt.isAfter(prev.submittedAt)) {
        cells[key] = r;
      }
    }
    final sorted = [...students]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return TrackingGrid._(evals, sorted, cells);
  }

  final List<TrackedEvaluation> evaluations;
  final List<TrackedStudent> students;
  final Map<(String, String), TrackedResult> _cells;

  /// Case vide (null) si l'élève n'a pas composé.
  TrackedResult? cell(String studentId, String evaluationId) =>
      _cells[(studentId, evaluationId)];

  double? note(String studentId, String evaluationId) =>
      cell(studentId, evaluationId)?.note20;

  /// Moyenne de l'élève sur les évaluations notées affichées.
  double? studentAverage(String studentId) =>
      _mean([for (final e in evaluations) ?note(studentId, e.id)]);

  /// Moyenne de la classe pour une évaluation (élèves de la grille),
  /// ou celle donnée par le serveur quand la grille ne contient qu'un élève.
  double? evaluationAverage(String evaluationId) {
    final notes = [for (final s in students) ?note(s.id, evaluationId)];
    if (students.length <= 1) {
      final server = evaluations
          .where((e) => e.id == evaluationId)
          .firstOrNull
          ?.classAverage;
      if (server != null) return server;
    }
    return _mean(notes);
  }

  /// Moyenne générale : moyenne des moyennes des élèves.
  double? classAverage() =>
      _mean([for (final s in students) ?studentAverage(s.id)]);

  /// Points de la courbe d'un élève, dans l'ordre chronologique.
  List<({TrackedEvaluation evaluation, double note, double? classAverage})>
  curve(String studentId) => [
    for (final e in evaluations)
      if (note(studentId, e.id) case final n?)
        (evaluation: e, note: n, classAverage: evaluationAverage(e.id)),
  ];

  /// Export tableur (séparateur « ; » et virgule décimale, comme Excel en français).
  String toCsv() {
    String f(double? v) =>
        v == null ? '' : v.toStringAsFixed(2).replaceAll('.', ',');
    String q(String s) => '"${s.replaceAll('"', '""')}"';
    final lines = <String>[
      [
        q('Élève'),
        for (final e in evaluations) q(e.title),
        q('Moyenne'),
      ].join(';'),
      for (final s in students)
        [
          q(s.name),
          for (final e in evaluations) f(note(s.id, e.id)),
          f(studentAverage(s.id)),
        ].join(';'),
      [
        q('Moyenne de la classe'),
        for (final e in evaluations) f(evaluationAverage(e.id)),
        f(classAverage()),
      ].join(';'),
    ];
    return '${lines.join('\r\n')}\r\n';
  }
}
