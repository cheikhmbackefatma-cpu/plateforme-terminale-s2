import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/domain/tracking.dart';
import 'package:plateforme_s2/ui/suivi/student_progress_view.dart';
import 'package:plateforme_s2/ui/suivi/tracking_table.dart';

final _evals = [
  TrackedEvaluation(
    id: 'e2',
    title: 'Devoir 2',
    date: DateTime(2026, 11, 20),
    chapters: {4},
  ),
  TrackedEvaluation(
    id: 'e1',
    title: 'Devoir 1',
    date: DateTime(2026, 10, 15),
    chapters: {1},
  ),
  TrackedEvaluation(
    id: 'e3',
    title: 'Devoir 3',
    date: DateTime(2026, 12, 10),
    chapters: {4, 5},
  ),
];
const _students = [
  TrackedStudent('s2', 'Moussa Fall'),
  TrackedStudent('s1', 'Awa Ndiaye'),
];
TrackedResult _r(
  String s,
  String e,
  double? n, {
  int day = 1,
  bool pending = false,
}) => TrackedResult(
  studentId: s,
  evaluationId: e,
  submittedAt: DateTime(2026, 12, day),
  note20: n,
  paperPending: pending,
);

void main() {
  final results = [
    _r('s1', 'e1', 8),
    _r('s1', 'e2', 12),
    _r('s1', 'e3', 16),
    _r('s2', 'e1', 14),
    _r('s2', 'e3', null, pending: true),
    // deuxième copie plus récente : c'est elle qui compte
    _r('s2', 'e2', 9, day: 1),
    _r('s2', 'e2', 11, day: 2),
  ];

  test('grille : ordre chronologique, élèves triés, moyennes', () {
    final g = TrackingGrid.build(
      evaluations: _evals,
      students: _students,
      results: results,
    );
    expect(g.evaluations.map((e) => e.id), ['e1', 'e2', 'e3']);
    expect(g.students.map((s) => s.name), ['Awa Ndiaye', 'Moussa Fall']);
    expect(g.note('s2', 'e2'), 11);
    expect(g.note('s2', 'e3'), isNull);
    expect(g.cell('s2', 'e3')!.paperPending, isTrue);
    expect(g.studentAverage('s1'), 12);
    expect(g.studentAverage('s2'), 12.5);
    expect(g.evaluationAverage('e1'), 11);
    expect(g.evaluationAverage('e3'), 16);
    expect(g.classAverage(), 12.25);
    expect(g.curve('s1').map((p) => p.note), [8, 12, 16]);
    expect(levelOf(9.99), NoteLevel.faible);
    expect(levelOf(14), NoteLevel.moyen);
    expect(levelOf(14.25), NoteLevel.bon);
  });

  test('filtres chapitre et période', () {
    final byChapter = TrackingGrid.build(
      evaluations: _evals,
      students: _students,
      results: results,
      chapter: 4,
    );
    expect(byChapter.evaluations.map((e) => e.id), ['e2', 'e3']);
    expect(byChapter.studentAverage('s1'), 14);
    final byPeriod = TrackingGrid.build(
      evaluations: _evals,
      students: _students,
      results: results,
      from: DateTime(2026, 11, 1),
      to: DateTime(2026, 11, 30),
    );
    expect(byPeriod.evaluations.map((e) => e.id), ['e2']);
  });

  test('export tableur', () {
    final csv = TrackingGrid.build(
      evaluations: _evals,
      students: _students,
      results: results,
    ).toCsv();
    final lines = csv.trim().split('\r\n');
    expect(lines.first, '"Élève";"Devoir 1";"Devoir 2";"Devoir 3";"Moyenne"');
    expect(lines[1], '"Awa Ndiaye";8,00;12,00;16,00;12,00');
    expect(lines[2], '"Moussa Fall";14,00;11,00;;12,50');
    expect(lines.last, startsWith('"Moyenne de la classe";11,00;'));
  });

  test('vue élève : moyenne de la classe venue du serveur', () {
    final g = TrackingGrid.build(
      evaluations: [
        TrackedEvaluation(
          id: 'e1',
          title: 'D1',
          date: DateTime(2026),
          classAverage: 10.5,
        ),
      ],
      students: const [TrackedStudent('s1', 'Awa')],
      results: [_r('s1', 'e1', 13)],
    );
    expect(g.evaluationAverage('e1'), 10.5);
    expect(g.curve('s1').single.classAverage, 10.5);
  });

  testWidgets('tableau et courbe s\'affichent, clic sur un élève', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final g = TrackingGrid.build(
      evaluations: _evals,
      students: _students,
      results: results,
    );
    TrackedStudent? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TrackingTable(grid: g, onStudent: (s) => tapped = s),
        ),
      ),
    );
    expect(find.text('à corriger'), findsOneWidget);
    expect(find.text('12,5'), findsOneWidget);
    await tester.tap(find.text('Awa Ndiaye'));
    expect(tapped?.id, 's1');

    // Fiche de l'élève en version téléphone.
    tester.view.physicalSize = const Size(400, 900);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudentProgressView(grid: g, student: _students[0]),
        ),
      ),
    );
    expect(find.text('12,50 / 20', findRichText: true), findsOneWidget);
    expect(find.text('Moyenne de la classe'), findsOneWidget);
    expect(find.text('À corriger'), findsOneWidget);
  });
}
