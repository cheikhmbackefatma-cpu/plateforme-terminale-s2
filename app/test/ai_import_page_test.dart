import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/domain/ai_import.dart';
import 'package:plateforme_s2/domain/exercise.dart';
import 'package:plateforme_s2/ui/desktop.dart';
import 'package:plateforme_s2/ui/prof/exercices/ai_import_page.dart';
import 'package:plateforme_s2/ui/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'faux_services.dart';

String questions(int from, int to) => [
  for (var i = from; i <= to; i++)
    '{"type":"vrai_faux","enonce":"Q$i","reponse":true}',
].join(',');

/// IA du serveur factice ; sans réponse prévue, elle n'est pas installée.
class _Ia extends FauxExercices {
  _Ia(super.client);

  final calls = <({String prompt, List<AiFile> files})>[];
  List<String> answers = [];

  @override
  Future<String> generateWithAi(String prompt, List<AiFile> files) async {
    calls.add((prompt: prompt, files: [...files]));
    if (answers.isEmpty) throw const AiNotConfiguredException();
    return answers.removeAt(0);
  }
}

void main() {
  setUpAll(loadRealFonts);
  final faux = Faux(prof: true);
  final ia = _Ia(SupabaseClient('http://localhost', 'test'));

  for (final (name, size) in const [
    ('téléphone', Size(390, 844)),
    ('ordinateur', Size(1366, 768)),
  ]) {
    testWidgets('40 questions, réponse coupée puis suite ($name)', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      String? copied;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      ({Exercise exercise, List<String> warnings})? opened;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => AiImportPage(repo: faux.services.exercises),
          ),
          GoRoute(
            path: '/prof/exercices/nouveau',
            builder: (_, state) {
              opened =
                  state.extra! as ({Exercise exercise, List<String> warnings});
              return const Scaffold();
            },
          ),
        ],
      );
      final theme = buildTheme();
      await t.pumpWidget(
        MaterialApp.router(
          theme: name == 'ordinateur' ? desktopTheme(theme) : theme,
          routerConfig: router,
        ),
      );
      await t.pumpAndSettle();

      Future<void> tapText(String text) async {
        await t.scrollUntilVisible(
          find.text(text),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await t.ensureVisible(find.text(text));
        await t.pumpAndSettle();
        await t.tap(find.text(text));
        await t.pumpAndSettle();
      }

      Future<void> paste(String text) async {
        final field = find.widgetWithText(
          TextField,
          '{ "titre": ..., "questions": [...] }',
        );
        await t.scrollUntilVisible(
          field,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await t.enterText(field, text);
        await t.pumpAndSettle();
      }

      await t.enterText(find.byKey(const Key('nombre-questions')), '40');
      await t.pumpAndSettle();
      await tapText('Copier la consigne');
      expect(copied, contains('en 40 questions'));

      await paste(
        '{"titre":"Long","questions":[${questions(1, 27)},{"type":"vr',
      );
      await tapText('Analyser et relire');
      expect(find.textContaining('27 questions reçues sur 40'), findsOne);
      await t.tap(find.text('Demander la suite'));
      await t.pumpAndSettle();
      expect(copied, contains('les questions 28 à 40'));
      expect(opened, isNull);

      await paste('{"questions":[${questions(28, 40)}]}');
      await tapText('Analyser et relire');
      expect(opened!.exercise.title, 'Long');
      expect(
        [for (final q in opened!.exercise.questions) q.prompt],
        [for (var i = 1; i <= 40; i++) 'Q$i'],
      );
    });
  }

  for (final (name, size) in const [
    ('téléphone', Size(390, 844)),
    ('ordinateur', Size(1366, 768)),
  ]) {
    Future<({Exercise exercise, List<String> warnings})? Function()> open(
      WidgetTester t,
      _Ia repo, {
      String file = 'Bac 2024.pdf',
    }) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      ({Exercise exercise, List<String> warnings})? opened;
      final theme = buildTheme();
      await t.pumpWidget(
        MaterialApp.router(
          theme: name == 'ordinateur' ? desktopTheme(theme) : theme,
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => AiImportPage(
                  repo: repo,
                  pick: () async => (name: file, bytes: Uint8List(4)),
                ),
              ),
              GoRoute(
                path: '/prof/exercices/nouveau',
                builder: (_, state) {
                  opened =
                      state.extra!
                          as ({Exercise exercise, List<String> warnings});
                  return const Scaffold();
                },
              ),
            ],
          ),
        ),
      );
      await t.pumpAndSettle();
      return () => opened;
    }

    Future<void> press(WidgetTester t, String text) async {
      await t.scrollUntilVisible(
        find.text(text),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.ensureVisible(find.text(text));
      await t.pumpAndSettle();
      await t.tap(find.text(text));
      await t.pumpAndSettle();
    }

    testWidgets('un PDF inséré donne le QCM, suite comprise ($name)', (
      t,
    ) async {
      ia
        ..calls.clear()
        ..answers = [
          '{"titre":"Bac","questions":[${questions(1, 3)},{"type":"vr',
          '{"questions":[${questions(4, 5)}]}',
        ];
      final opened = await open(t, ia);
      await press(t, 'Insérer un PDF ou une photo');
      expect(find.text('Bac 2024.pdf'), findsOne);
      await press(t, 'Générer le QCM');
      expect(ia.calls.single.files.single.mimeType, 'application/pdf');
      expect(ia.calls.single.prompt, contains('voir le fichier joint'));
      await t.tap(find.text('Demander la suite'));
      await t.pumpAndSettle();
      expect(ia.calls.last.files, hasLength(1));
      expect(ia.calls.last.prompt, contains('- Q3\n'));
      expect(ia.calls.last.prompt, contains('les questions 4 à 5'));
      expect(
        [for (final q in opened()!.exercise.questions) q.prompt],
        ['Q1', 'Q2', 'Q3', 'Q4', 'Q5'],
      );
    });

    testWidgets('IA pas installée : le copier-coller reste ($name)', (t) async {
      ia
        ..calls.clear()
        ..answers = [];
      await open(t, ia);
      await press(t, 'Insérer un PDF ou une photo');
      await press(t, 'Générer le QCM');
      expect(find.textContaining('pas encore installée'), findsOne);
      expect(find.text('Générer le QCM'), findsNothing);
      expect(find.textContaining('joignez-y le même fichier'), findsOne);
    });

    testWidgets('fichier refusé ou absent : message clair ($name)', (t) async {
      ia
        ..calls.clear()
        ..answers = [];
      await open(t, ia, file: 'cours.docx');
      await press(t, 'Insérer un PDF ou une photo');
      expect(find.textContaining('Fichier non pris en charge'), findsOne);
      await t.pump(const Duration(seconds: 5)); // fin du message
      await t.pumpAndSettle();
      await press(t, 'Générer le QCM');
      expect(find.textContaining('Insérez un PDF ou tapez'), findsOne);
      expect(ia.calls, isEmpty);
    });
  }
}
