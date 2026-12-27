import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/domain/exercise.dart';
import 'package:plateforme_s2/ui/desktop.dart';
import 'package:plateforme_s2/ui/prof/exercices/ai_import_page.dart';
import 'package:plateforme_s2/ui/theme.dart';

import 'faux_services.dart';

String questions(int from, int to) => [
  for (var i = from; i <= to; i++)
    '{"type":"vrai_faux","enonce":"Q$i","reponse":true}',
].join(',');

void main() {
  setUpAll(loadRealFonts);
  final faux = Faux(prof: true);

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
}
