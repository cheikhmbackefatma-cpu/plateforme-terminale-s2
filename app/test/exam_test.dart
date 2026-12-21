import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/evaluation_repository.dart';
import 'package:plateforme_s2/data/exercise_repository.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/data/sync_service.dart';
import 'package:plateforme_s2/domain/attempt.dart';
import 'package:plateforme_s2/domain/evaluation_package.dart';
import 'package:plateforme_s2/domain/exercise.dart';
import 'package:plateforme_s2/platform/lockdown.dart';
import 'package:plateforme_s2/ui/eleve/evaluations/exam_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Dépôt sans réseau : stockage en mémoire, envoi simulé.
class FakeEvalRepo extends EvaluationRepository {
  FakeEvalRepo(SupabaseClient c, this.memory)
    : super(c, memory, ExerciseRepository(c));

  final MemoryStore memory;
  bool networkUp = false;
  final received = <String, Map<String, dynamic>>{};

  @override
  Future<void> submit(LocalAttempt a) async {
    if (!networkUp) throw Exception('SocketException: réseau coupé');
    // Le serveur ignore un renvoi du même identifiant.
    received.putIfAbsent(a.id, () => a.toSubmission());
    a
      ..status = AttemptStatus.envoyee
      ..note20 = 15;
    await saveLocal(a);
  }
}

/// Verrouillage simulé (pas de canal natif dans les tests).
class FakeLockdown extends Lockdown {
  FakeLockdown({this.locked = true});

  bool locked;
  int enters = 0, exits = 0;

  @override
  bool get supported => true;
  @override
  bool get lockRequired => true;
  @override
  Future<bool> enter() async {
    enters++;
    return locked;
  }

  @override
  Future<void> exit() async => exits++;
  @override
  Future<bool> isLocked() async => locked;
}

EvaluationPackage pkg({String rule = 'soumettre'}) => EvaluationPackage(
  evaluationId: 'ev1',
  title: 'Devoir 1',
  durationMinutes: 30,
  closesAt: DateTime.now().add(const Duration(days: 1)),
  shuffle: false,
  networkRule: rule,
  exercises: [
    Exercise(
      id: 'e1',
      chapterId: 4,
      title: 'Logarithme',
      statement: 'Soit f(x) = ln x',
      questions: [
        Question(id: 'q1', type: QuestionType.vraiFaux, prompt: 'ln 1 = 0'),
      ],
    ),
  ],
);

void main() {
  final client = SupabaseClient('http://localhost', 'test');

  testWidgets('réponse enregistrée aussitôt, copie rendue à la fin du temps', (
    tester,
  ) async {
    final repo = FakeEvalRepo(client, MemoryStore());
    final attempt = LocalAttempt(
      id: 'a1',
      evaluationId: 'ev1',
      startedAt: DateTime.now().subtract(
        const Duration(minutes: 29, seconds: 57),
      ),
      durationMinutes: 30,
      questionOrder: const ['q1'],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ExamPage(
          repo: repo,
          package: pkg(),
          attempt: attempt,
          lockdown: FakeLockdown(),
          offlineChanges: Stream.value(true),
        ),
      ),
    );
    expect(find.text('Logarithme'), findsOneWidget);

    await tester.tap(find.text('Vrai'));
    await tester.pump();
    var saved = jsonDecode((await repo.memory.read('attempt_a1'))!) as Map;
    expect(saved['responses'], {'q1': true});

    // Le chrono suit l'horloge réelle : on laisse passer 4 vraies secondes.
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 4)));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Temps écoulé'), findsOneWidget);
    saved = jsonDecode((await repo.memory.read('attempt_a1'))!) as Map;
    expect(saved['status'], 'aEnvoyer');
    expect(saved['submit_reason'], 'temps');
    await tester.tap(find.text('Compris'));
    await tester.pumpAndSettle();
  });

  testWidgets('copie rendue par l\'élève : réponses conservées pour l\'envoi', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeEvalRepo(client, MemoryStore());
    final attempt = LocalAttempt(
      id: 'a3',
      evaluationId: 'ev1',
      startedAt: DateTime.now(),
      durationMinutes: 30,
      questionOrder: const ['q1'],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ExamPage(
          repo: repo,
          package: pkg(),
          attempt: attempt,
          lockdown: FakeLockdown(),
          offlineChanges: Stream.value(true),
        ),
      ),
    );
    await tester.tap(find.text('Faux'));
    await tester.pump();
    await tester.tap(find.text('Rendre ma copie'));
    await tester.pumpAndSettle();
    expect(find.text('Relire ma copie'), findsOneWidget);
    await tester.tap(find.text('Rendre définitivement'));
    await tester.pumpAndSettle();
    expect(find.text('Copie rendue'), findsOneWidget);
    final local = (await repo.localAttempts()).single;
    expect(local.status, AttemptStatus.aEnvoyer);
    expect(local.toSubmission()['responses'], {'q1': false});
    expect(local.submitReason, 'eleve');
    await tester.tap(find.text('Compris'));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'internet réactivé (règle « rendre ») : copie rendue, incident noté',
    (tester) async {
      final repo = FakeEvalRepo(client, MemoryStore());
      final lock = FakeLockdown();
      final network = StreamController<bool>();
      final attempt = LocalAttempt(
        id: 'a4',
        evaluationId: 'ev1',
        startedAt: DateTime.now(),
        durationMinutes: 30,
        questionOrder: const ['q1'],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ExamPage(
            repo: repo,
            package: pkg(),
            attempt: attempt,
            lockdown: lock,
            offlineChanges: network.stream,
          ),
        ),
      );
      network.add(true);
      await tester.pump();
      expect(lock.enters, 1);
      network.add(false); // l'élève réactive le Wi-Fi
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(find.text('Copie rendue automatiquement'), findsOneWidget);
      final local = (await repo.localAttempts()).single;
      expect(local.submitReason, 'incident');
      expect(local.incidents.single.type, 'reseau');
      expect(lock.exits, greaterThanOrEqualTo(1));
      await tester.tap(find.text('Compris'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'règle « suspendre » : sujet masqué tant qu\'internet est actif',
    (tester) async {
      final repo = FakeEvalRepo(client, MemoryStore());
      final network = StreamController<bool>();
      await tester.pumpWidget(
        MaterialApp(
          home: ExamPage(
            repo: repo,
            package: pkg(rule: 'suspendre'),
            attempt: LocalAttempt(
              id: 'a5',
              evaluationId: 'ev1',
              startedAt: DateTime.now(),
              durationMinutes: 30,
              questionOrder: const ['q1'],
            ),
            lockdown: FakeLockdown(),
            offlineChanges: network.stream,
          ),
        ),
      );
      network.add(false);
      await tester.pump();
      expect(find.text('Épreuve suspendue'), findsOneWidget);
      expect(find.text('Logarithme'), findsNothing);
      network.add(true);
      await tester.pump();
      await tester.pump();
      expect(find.text('Logarithme'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('écran non verrouillé : sujet caché', (tester) async {
    final repo = FakeEvalRepo(client, MemoryStore());
    await tester.pumpWidget(
      MaterialApp(
        home: ExamPage(
          repo: repo,
          package: pkg(),
          attempt: LocalAttempt(
            id: 'a6',
            evaluationId: 'ev1',
            startedAt: DateTime.now(),
            durationMinutes: 30,
            questionOrder: const ['q1'],
          ),
          lockdown: FakeLockdown(locked: false),
          offlineChanges: Stream.value(true),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Verrouillez l\'écran pour continuer'), findsOneWidget);
    expect(find.text('Logarithme'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('synchronisation : rien de perdu hors ligne, pas de doublon', () async {
    final repo = FakeEvalRepo(client, MemoryStore());
    await repo.saveLocal(
      LocalAttempt(
        id: 'a2',
        evaluationId: 'ev1',
        startedAt: DateTime.now(),
        durationMinutes: 30,
        questionOrder: const ['q1'],
        responses: {'q1': false},
        status: AttemptStatus.aEnvoyer,
      ),
    );
    final sync = SyncService(repo);

    await sync.syncNow(); // réseau coupé
    expect(sync.pending, 1);
    expect(sync.lastError, contains('connexion'));
    expect(repo.received, isEmpty);

    repo.networkUp = true;
    await sync.syncNow();
    await sync.syncNow();
    expect(sync.pending, 0);
    expect(repo.received.length, 1);
    expect(repo.received['a2']!['responses'], {'q1': false});
    final local = (await repo.localAttempts()).single;
    expect(local.status, AttemptStatus.envoyee);
    expect(local.note20, 15);
  });

  testWidgets('réponse écrite : le champ garde le clavier pendant la saisie', (
    tester,
  ) async {
    final repo = FakeEvalRepo(client, MemoryStore());
    final attempt = LocalAttempt(
      id: 'a5',
      evaluationId: 'ev1',
      startedAt: DateTime.now(),
      durationMinutes: 30,
      questionOrder: const ['q2'],
    );
    final package = EvaluationPackage(
      evaluationId: 'ev1',
      title: 'Devoir 1',
      durationMinutes: 30,
      closesAt: DateTime.now().add(const Duration(days: 1)),
      shuffle: false,
      networkRule: 'soumettre',
      exercises: [
        Exercise(
          id: 'e1',
          chapterId: 4,
          title: 'Logarithme',
          statement: 'Soit f(x) = ln x',
          questions: [
            Question(
              id: 'q2',
              type: QuestionType.courte,
              prompt: 'Une primitive de 1/x ?',
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ExamPage(
          repo: repo,
          package: package,
          attempt: attempt,
          lockdown: FakeLockdown(),
          offlineChanges: Stream.value(true),
        ),
      ),
    );
    await tester.pump();

    EditableTextState field() =>
        tester.state<EditableTextState>(find.byType(EditableText));

    await tester.showKeyboard(find.byType(TextField));
    final first = field();
    tester.testTextInput.enterText('ln');
    await tester.pump();
    // Le chrono reconstruit l'écran chaque seconde.
    await tester.pump(const Duration(seconds: 2));

    // Même champ, toujours actif : le clavier ne s'est pas fermé.
    expect(identical(field(), first), isTrue);
    expect(field().widget.focusNode.hasFocus, isTrue);

    tester.testTextInput.enterText('ln(x)');
    await tester.pump();
    expect(find.text('ln(x)'), findsOneWidget);
    expect(attempt.responses['q2'], 'ln(x)');
  });
}
