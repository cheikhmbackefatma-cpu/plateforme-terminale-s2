import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/evaluation_repository.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/domain/attempt.dart';
import 'package:plateforme_s2/domain/evaluation_package.dart';
import 'package:plateforme_s2/domain/exercise.dart';
import 'package:plateforme_s2/ui/eleve/eleve_widgets.dart';
import 'package:plateforme_s2/ui/eleve/entrainement/practice_pages.dart';
import 'package:plateforme_s2/ui/eleve/evaluations/correction_page.dart';
import 'package:plateforme_s2/ui/eleve/evaluations/exam_page.dart';
import 'package:plateforme_s2/ui/eleve/evaluations/paper_capture_page.dart';
import 'package:plateforme_s2/ui/eleve/evaluations/pre_exam_page.dart';
import 'package:plateforme_s2/ui/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'exam_test.dart' show FakeEvalRepo, FakeLockdown;
import 'faux_services.dart';

List<Question> _questions() => [
  Question(
    id: 'q1',
    type: QuestionType.qcm,
    prompt: 'Une suite géométrique de raison 2 est :',
    choices: [
      for (final (i, t) in const [
        'croissante si son premier terme est positif',
        'toujours décroissante',
        'constante',
        'bornée',
      ].indexed)
        Choice(id: 'c$i', text: t),
    ],
    answer: AnswerKey(choices: {'c0'}),
    explanation: 'Chaque terme est le double du précédent.',
  ),
  Question(
    id: 'q2',
    type: QuestionType.vraiFaux,
    prompt: 'ln 1 = 0',
    answer: AnswerKey(boolValue: true),
  ),
  Question(
    id: 'q3',
    type: QuestionType.numerique,
    prompt: 'Limite ?',
    points: 0.5,
    answer: AnswerKey(number: 2.125),
  ),
];

class _Exos extends FauxExercices {
  _Exos(super.client);
  @override
  Future<Exercise> load(String id) async => Exercise(
    id: id,
    chapterId: 1,
    title: 'Somme des termes d\'une suite géométrique',
    statement: 'Soit u une suite.',
    questions: _questions(),
  );
}

class _Repo extends FakeEvalRepo {
  _Repo(super.c, super.memory);
  @override
  Future<List<CorrectionRow>> correction(String attemptId) async {
    final q = _questions();
    return [
      CorrectionRow(q[0], {'c1'}, false),
      CorrectionRow(q[1], true, true),
      CorrectionRow(q[2], null, false),
    ];
  }

  @override
  Future<AttemptRow> attempt(String id) async => allAttempts.first;
}

void main() {
  setUpAll(loadRealFonts);
  final client = SupabaseClient('http://localhost', 'test');
  final repo = _Repo(client, MemoryStore());
  final exos = _Exos(client);

  LocalAttempt copy(String id) => LocalAttempt(
    id: id,
    evaluationId: 'ev1',
    startedAt: DateTime.now(),
    durationMinutes: 30,
    questionOrder: ['q1', 'q2', 'q3'],
  );
  ExamPage exam(String id) => ExamPage(
    repo: repo,
    attempt: copy(id),
    lockdown: FakeLockdown(),
    offlineChanges: Stream.value(true),
    package: EvaluationPackage(
      evaluationId: 'ev1',
      title: 'Devoir n°4 – Étude de fonction et suites',
      durationMinutes: 30,
      closesAt: DateTime.now().add(const Duration(days: 1)),
      shuffle: true,
      networkRule: 'signaler',
      exercises: [
        Exercise(
          id: 'e1',
          chapterId: 1,
          title: 'Suites',
          statement: 'Soit u une suite.',
          questions: _questions(),
        ),
      ],
    ),
  );

  Future<void> open(
    WidgetTester t,
    Widget page, {
    Size size = const Size(390, 2400),
    double scale = 1,
  }) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: page,
      ),
    );
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  test('nombres écrits à la française', () {
    expect(frenchNumber(3), '3');
    expect(frenchNumber(2.125), '2,125');
    expect(pointsLabel(1), '1 pt');
    expect(pointsLabel(0.5), '0,5 pt');
    expect(pointsLabel(2), '2 pts');
  });

  testWidgets('épreuve : lettre de la relecture = lettre vue sur la copie', (
    t,
  ) async {
    const chosen = 'toujours décroissante';
    int rankIn(String id) => shuffledChoices(
      _questions().first,
      id,
    ).indexWhere((c) => c.text == chosen);
    // Une copie où le mélange déplace vraiment cette proposition (rang 1 dans
    // le sujet) : sinon le test ne prouverait rien.
    final id = [for (var i = 0; i < 20; i++) 'copie-$i']
        .firstWhere((id) => rankIn(id) != 1);
    final rank = rankIn(id);
    await open(t, exam(id));
    expect(find.text('0 réponse sur 3'), findsOneWidget);
    await t.tap(find.text(chosen));
    await t.pump();
    expect(find.text('1 réponse sur 3'), findsOneWidget);
    await t.tap(find.text('Rendre ma copie'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('ABCD'[rank]).hitTestable(), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('épreuve : un deuxième appui retire la réponse', (t) async {
    await open(t, exam('copie-2'));
    for (final choice in ['Vrai', 'constante']) {
      await t.tap(find.text(choice));
      await t.pump();
      expect(find.text('1 réponse sur 3'), findsOneWidget, reason: choice);
      await t.tap(find.text(choice));
      await t.pump();
      expect(find.text('0 réponse sur 3'), findsOneWidget, reason: choice);
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('entraînement : correction, puis note finale', (t) async {
    await open(t, PracticeExercisePage(repo: exos, exerciseId: 'x'));
    Future<void> check() async {
      await t.tap(find.text('Vérifier').first);
      await t.pump();
    }

    await t.tap(find.text('constante'));
    await t.pump();
    await t.tap(find.textContaining('croissante si'));
    await t.pump();
    await check();
    // Une seule réponse possible : le second choix a remplacé le premier.
    expect(find.text('Bonne réponse'), findsOneWidget);
    await t.tap(find.text('Faux'));
    await t.pump();
    await check();
    expect(find.text('Réponse incorrecte'), findsOneWidget);
    await t.enterText(find.byType(TextField), '3');
    await t.pump();
    await check();
    expect(find.text('Valeur attendue : 2,125'), findsOneWidget);
    expect(find.text('Note : 8,00 / 20'), findsOneWidget);
  });

  testWidgets('petits écrans et gros caractères : aucun débordement', (
    t,
  ) async {
    for (final (size, scale) in const [
      (Size(320, 568), 1.0),
      (Size(360, 640), 1.4),
      (Size(740, 360), 1.0),
      (Size(1280, 680), 1.0),
    ]) {
      for (final page in [
        exam('copie-$size'),
        PreExamPage(
          evaluation: eval('e6', 'Interro n°3 – Dérivée', -1),
          lockdown: FakeLockdown(),
          offlineChanges: Stream.value(false),
        ),
        PaperCapturePage(
          repo: repo,
          attempt: copy('papier'),
          title: 'Devoir n°4 – Étude de fonction',
          studentName: 'Awa',
        ),
        CorrectionPage(repo: repo, attemptId: 'a00'),
        PracticeHomePage(repo: exos),
        PracticeExercisePage(repo: exos, exerciseId: 'x'),
      ]) {
        await open(t, page, size: size, scale: scale);
        expect(
          t.takeException(),
          isNull,
          reason: '${page.runtimeType} $size x$scale',
        );
        await t.pumpWidget(const SizedBox());
      }
    }
  });
}
