import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/evaluation_repository.dart';
import 'package:plateforme_s2/data/exercise_repository.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/data/models.dart';
import 'package:plateforme_s2/data/prof_dashboard.dart';
import 'package:plateforme_s2/domain/attempt.dart';
import 'package:plateforme_s2/router.dart';
import 'package:plateforme_s2/ui/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'faux_services.dart';

/// Faux serveur : répond à chaque demande par [reply].
EvaluationRepository repoWith(
  MemoryStore store,
  (Object?, int) Function(http.Request) reply,
) {
  final client = SupabaseClient(
    'http://localhost',
    'test',
    httpClient: MockClient((req) async {
      final (body, status) = reply(req);
      return http.Response(
        jsonEncode(body),
        status,
        request: req,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  );
  return EvaluationRepository(client, store, ExerciseRepository(client));
}

LocalAttempt copie(String evaluationId, AttemptStatus status) => LocalAttempt(
  id: 'copie-$evaluationId',
  evaluationId: evaluationId,
  startedAt: now,
  durationMinutes: 60,
  questionOrder: ['q1'],
  status: status,
);

void main() {
  setUpAll(loadRealFonts);

  group('téléphone de l\'élève', () {
    test(
      'une copie pas encore envoyée reste accessible après le retrait',
      () async {
        final store = MemoryStore();
        var rows = [
          for (final id in ['commencee', 'a-envoyer', 'pas-faite', 'autre'])
            eval(id, id, -1, length: 3).toJson(),
        ];
        final repo = repoWith(store, (_) => (rows, 200));
        await repo.studentList();
        await repo.saveLocal(copie('commencee', AttemptStatus.enCours));
        await repo.saveLocal(copie('a-envoyer', AttemptStatus.aEnvoyer));

        // Le prof retire tout sauf « autre ».
        rows = [eval('autre', 'autre', -1, length: 3).toJson()];
        for (var i = 0; i < 2; i++) {
          final (list, fromCache) = await repo.studentList();
          expect(fromCache, isFalse);
          expect(
            list.map((e) => e.id),
            unorderedEquals(['autre', 'commencee', 'a-envoyer']),
          );
        }

        // Une fois envoyée, c'est le serveur qui décide.
        await repo.saveLocal(copie('commencee', AttemptStatus.envoyee));
        await repo.saveLocal(copie('a-envoyer', AttemptStatus.envoyee));
        final (list, _) = await repo.studentList();
        expect(list.map((e) => e.id), ['autre']);
      },
    );
  });

  group('prof', () {
    test('la liste marche avant la mise à jour SQL', () async {
      final repo = repoWith(
        MemoryStore(),
        (req) => req.url.query.contains('withdrawn_at')
            ? ({'code': '42703', 'message': 'colonne inconnue'}, 400)
            : ([eval('e1', 'Devoir', -1).toJson()], 200),
      );
      final list = await repo.listAll();
      expect(list.single.withdrawn, isFalse);
    });

    test('avec des copies, remettre ne change pas le sujet', () async {
      final calls = <String>[];
      final repo = repoWith(MemoryStore(), (req) {
        calls.add(req.url.pathSegments.last);
        return req.url.path.endsWith('attempts')
            ? (
                [
                  {'id': 'a1'},
                ],
                200,
              )
            : (null, 200);
      });
      await repo.restore(eval('e1', 'Devoir', -1));
      expect(calls, ['attempts', 'restore_evaluation']);
    });

    test('accueil : une évaluation retirée n\'est plus « en cours »', () {
      ProfDashboard board({required bool withdrawn}) => ProfDashboard.build(
        classes: const <SchoolClass>[],
        students: const [],
        evaluations: [
          EvaluationInfo.fromJson({
            ...eval('e1', 'Devoir', -1, length: 3).toJson(),
            if (withdrawn) 'withdrawn_at': now.toIso8601String(),
          }),
        ],
        attempts: const [],
        reopened: const {},
        now: now,
      );
      expect(board(withdrawn: false).running, hasLength(1));
      expect(board(withdrawn: true).running, isEmpty);
    });
  });

  final prof = Faux(prof: true);
  final repo = prof.services.evaluations as FauxEvals;
  for (final size in const [Size(390, 844), Size(1366, 768)]) {
    testWidgets('retirer, puis remettre en publication ($size)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await prof.services.session.refresh();
      final GoRouter router = buildRouter(prof.services);
      await tester.pumpWidget(
        MaterialApp.router(theme: buildTheme(), routerConfig: router),
      );
      router.go('/prof/evaluations');
      await tester.pumpAndSettle();
      final menu = find.byTooltip('Autres actions').first;

      // Annuler ne change rien.
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retirer de la publication'));
      await tester.pumpAndSettle();
      expect(
        find.text('Les copies et les notes sont gardées.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(repo.withdrawnIds, isEmpty);

      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retirer de la publication'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retirer'));
      await tester.pumpAndSettle();
      expect(repo.withdrawnIds, {'e1'});
      expect(find.textContaining('etirée'), findsWidgets);
      expect(find.text('Copies'), findsNWidgets(evaluations.length));

      router.go('/prof/evaluations/e1');
      await tester.pumpAndSettle();
      expect(find.text('Remettre en publication'), findsOneWidget);
      expect(find.textContaining('Elle n\'est plus proposée'), findsOneWidget);
      expect(tester.takeException(), isNull);
      router.go('/prof/evaluations');
      await tester.pumpAndSettle();

      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remettre en publication'));
      await tester.pumpAndSettle();
      expect(repo.withdrawnIds, isEmpty);
      expect(find.textContaining('fermeture est passée'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
