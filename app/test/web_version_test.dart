import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/evaluation_repository.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/domain/attempt.dart';
import 'package:plateforme_s2/domain/exam_guard.dart';
import 'package:plateforme_s2/platform/lockdown.dart';
import 'package:plateforme_s2/ui/eleve/evaluations/exam_page.dart';
import 'package:plateforme_s2/ui/eleve/evaluations/pre_exam_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'exam_test.dart' as h;

class WebLockdown extends h.FakeLockdown {
  @override
  bool get isWeb => true;
}

EvaluationInfo info() => EvaluationInfo(
  id: 'ev1',
  classId: 'c1',
  title: 'Devoir 1',
  kind: 'devoir',
  durationMinutes: 30,
  opensAt: DateTime.now(),
  closesAt: DateTime.now().add(const Duration(days: 1)),
  shuffle: false,
  maxAttempts: 1,
  networkRule: 'signaler',
);

void main() {
  final client = SupabaseClient('http://localhost', 'test');

  test(
    'version web : réservée à l\'iPhone, ouverte depuis l\'écran d\'accueil',
    () {
      const safari = Lockdown(webIosOverride: true, standaloneOverride: false);
      expect(safari.isWeb, isTrue);
      expect(safari.supported, isTrue);
      expect(safari.mustInstallWebApp, isTrue);
      expect(safari.lockRequired, isFalse);
      expect(safari.lockInstructions, contains('Accès guidé'));

      const icone = Lockdown(webIosOverride: true, standaloneOverride: true);
      expect(icone.mustInstallWebApp, isFalse);

      const android = Lockdown(
        webIosOverride: false,
        standaloneOverride: false,
      );
      expect(android.mustInstallWebApp, isFalse);

      expect(const Lockdown().isWeb, isFalse);
      expect(const Lockdown().mustInstallWebApp, isFalse);
    },
  );

  test('la marque « version web » n\'est pas comptée comme incident', () {
    final list = [
      Incident('web', DateTime.utc(2027)),
      Incident('sortie', DateTime.utc(2027), seconds: 12),
    ];
    expect(isWebAttempt(list), isTrue);
    expect(realIncidents(list).single.type, 'sortie');
    expect(incidentLabel(list.first), webAttemptLabel);
    expect(
      incidentLabel(Incident('reprise', DateTime.utc(2027))),
      'Épreuve fermée puis rouverte',
    );
  });

  Future<void> pumpPreExam(WidgetTester tester, Lockdown lock) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: PreExamPage(
          evaluation: info(),
          lockdown: lock,
          offlineChanges: Stream.value(true),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('Safari sans icône d\'accueil : épreuve bloquée, consignes', (
    tester,
  ) async {
    await pumpPreExam(
      tester,
      const Lockdown(webIosOverride: true, standaloneOverride: false),
    );
    expect(
      find.text('Ouvrez le site depuis l\'écran d\'accueil'),
      findsOneWidget,
    );
    expect(find.text(installInstructions), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('icône d\'accueil + mode avion : l\'élève peut commencer', (
    tester,
  ) async {
    await pumpPreExam(
      tester,
      const Lockdown(webIosOverride: true, standaloneOverride: true),
    );
    expect(find.text('Version web : surveillance renforcée'), findsOneWidget);
    expect(find.text('Je suis prêt : saisir la clé d\'accès'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNotNull);
  });

  testWidgets('copie passée sur le web marquée, reprise signalée', (
    tester,
  ) async {
    final repo = h.FakeEvalRepo(client, MemoryStore());
    final attempt = LocalAttempt(
      id: 'w1',
      evaluationId: 'ev1',
      startedAt: DateTime.now().subtract(const Duration(minutes: 5)),
      durationMinutes: 30,
      questionOrder: const ['q1'],
      elapsedSeconds: 120,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ExamPage(
          repo: repo,
          package: h.pkg(rule: 'signaler'),
          attempt: attempt,
          lockdown: WebLockdown(),
          offlineChanges: Stream.value(true),
        ),
      ),
    );
    await tester.pump();
    final saved = jsonDecode((await repo.memory.read('attempt_w1'))!) as Map;
    final types = [for (final i in saved['incidents'] as List) i['type']];
    expect(types, ['web', 'reprise']);
    await tester.pumpWidget(const SizedBox());
  });
}
