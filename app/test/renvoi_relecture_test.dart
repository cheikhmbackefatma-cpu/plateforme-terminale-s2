import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/evaluation_repository.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/domain/attempt.dart';
import 'package:plateforme_s2/domain/evaluation_package.dart';
import 'package:plateforme_s2/domain/exam_guard.dart';
import 'package:plateforme_s2/domain/exercise.dart';
import 'package:plateforme_s2/ui/eleve/evaluations/exam_page.dart';
import 'package:plateforme_s2/ui/eleve/evaluations/review_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'exam_test.dart' show FakeEvalRepo, FakeLockdown;

EvaluationPackage twoQuestions() => EvaluationPackage(
  evaluationId: 'ev1',
  title: 'Devoir 1',
  durationMinutes: 30,
  closesAt: DateTime.now().add(const Duration(days: 1)),
  shuffle: false,
  networkRule: 'signaler',
  exercises: [
    Exercise(
      id: 'e1',
      chapterId: 4,
      title: 'Logarithme',
      statement: 'Soit f(x) = ln x',
      questions: [
        Question(id: 'q1', type: QuestionType.vraiFaux, prompt: 'ln 1 = 0'),
        Question(id: 'q2', type: QuestionType.numerique, prompt: 'ln e^2'),
      ],
    ),
  ],
);

LocalAttempt attempt({int elapsed = 0}) => LocalAttempt(
  id: 'a1',
  evaluationId: 'ev1',
  startedAt: DateTime.now().subtract(Duration(seconds: elapsed)),
  durationMinutes: 30,
  questionOrder: ['q1', 'q2'],
  elapsedSeconds: elapsed,
);

void main() {
  final client = SupabaseClient('http://localhost', 'test');

  group('copie renvoyée par le prof', () {
    test('l\'élève a exactement le temps accordé, à partir de la reprise', () {
      // Rendue par erreur après 5 min, reprise 2 h plus tard avec 25 min.
      final a = attempt(elapsed: 300)
        ..status = AttemptStatus.envoyee
        ..submittedAt = DateTime.now()
        ..note20 = 10;
      final later = DateTime.now().add(const Duration(hours: 2));
      a.reopen(round: 1, minutes: 25, now: later);
      expect(a.status, AttemptStatus.enCours);
      expect(a.note20, isNull);
      expect(a.remainingSeconds(later), 25 * 60);
      expect(
        a.remainingSeconds(later.add(const Duration(minutes: 10))),
        15 * 60,
      );
      expect(a.incidents.last.type, 'rouverte');
      expect(incidentLabel(a.incidents.last), contains('25 min accordées'));
      expect(a.toSubmission()['reopen_round'], 1);

      final copy = LocalAttempt.fromJson(a.toJson());
      expect(copy.reopenRound, 1);
      expect(copy.remainingSeconds(later), 25 * 60);
    });

    test('une copie jamais renvoyée n\'envoie pas de numéro de renvoi', () {
      expect(attempt().toSubmission().containsKey('reopen_round'), isFalse);
    });

    test('temps proposé au prof : ce qui restait, au moins 5 min', () {
      expect(suggestedReopenMinutes(60, 6 * 60), 54);
      expect(suggestedReopenMinutes(60, 59 * 60 + 30), 5);
      expect(suggestedReopenMinutes(30, 0), 30);
    });

    test('renvoi en attente seulement si l\'appareil ne l\'a pas repris', () {
      const info = ReopenInfo(attemptId: 'a1', count: 1, open: true);
      expect(info.pendingFor(null), isTrue);
      expect(info.pendingFor(attempt()), isTrue);
      expect(info.pendingFor(attempt()..reopenRound = 1), isFalse);
      expect(
        const ReopenInfo(
          attemptId: 'a1',
          count: 1,
          open: false,
        ).pendingFor(null),
        isFalse,
      );
    });
  });

  group('relecture avant de rendre', () {
    test('résumé des réponses', () {
      final q = Question(id: 'q', type: QuestionType.numerique, prompt: '');
      expect(answerSummary(q, null), 'Sans réponse');
      expect(answerSummary(q, '  '), 'Sans réponse');
      expect(answerSummary(q, '3,5'), '3,5');
      expect(answerSummary(q, true), 'Vrai');
      expect(answerSummary(q, <String>{}), 'Sans réponse');
      expect(answerSummary(q, {'a', 'b'}), '2 cases cochées');
      final qcm = Question(
        id: 'm',
        type: QuestionType.qcm,
        choices: [
          Choice(id: 'a', text: '1'),
          Choice(id: 'b', text: '2'),
          Choice(id: 'c', text: '3'),
        ],
      );
      expect(answerSummary(qcm, {'b'}), 'B');
      expect(answerSummary(qcm, {'c', 'a'}), 'A, C');
    });

    testWidgets('questions sans réponse signalées ; revenir ne rend pas', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeEvalRepo(client, MemoryStore());
      final a = attempt();
      await tester.pumpWidget(
        MaterialApp(
          home: ExamPage(
            repo: repo,
            package: twoQuestions(),
            attempt: a,
            lockdown: FakeLockdown(),
            offlineChanges: Stream.value(true),
          ),
        ),
      );
      await tester.tap(find.text('Vrai'));
      await tester.pump();
      await tester.tap(find.text('Rendre ma copie'));
      await tester.pumpAndSettle();
      expect(find.text('Relire ma copie'), findsOneWidget);
      expect(find.textContaining('1 question sans réponse.'), findsOneWidget);
      expect(find.text('Sans réponse'), findsOneWidget);
      expect(find.text('Vrai'), findsWidgets);

      // Toucher la question sans réponse : retour à la copie, rien n'est rendu.
      await tester.tap(find.text('Question 2 · Numérique'));
      await tester.pumpAndSettle();
      expect(find.text('Relire ma copie'), findsNothing);
      expect(a.status, AttemptStatus.enCours);

      await tester.tap(find.text('Rendre ma copie'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rendre définitivement'));
      await tester.pumpAndSettle();
      expect(find.text('Copie rendue'), findsOneWidget);
      expect(a.status, AttemptStatus.aEnvoyer);
      await tester.tap(find.text('Compris'));
      await tester.pumpAndSettle();
    });

    testWidgets('reprise d\'une copie renvoyée : pas d\'incident « reprise »', (
      tester,
    ) async {
      final repo = FakeEvalRepo(client, MemoryStore());
      final a = attempt(elapsed: 300)
        ..reopen(round: 1, minutes: 20, now: DateTime.now());
      await tester.pumpWidget(
        MaterialApp(
          home: ExamPage(
            repo: repo,
            package: twoQuestions(),
            attempt: a,
            lockdown: FakeLockdown(),
            offlineChanges: Stream.value(true),
          ),
        ),
      );
      await tester.pump();
      expect(a.incidents.map((i) => i.type), ['rouverte']);
      expect(find.text('20:00'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
