import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/domain/dev_paper.dart';
import 'package:plateforme_s2/router.dart';
import 'package:plateforme_s2/ui/devsen/dev_editor_page.dart';
import 'package:plateforme_s2/ui/theme.dart';

import 'faux_services.dart';

void main() {
  setUpAll(loadRealFonts);

  final prof = Faux(prof: true);
  final eleve = Faux(prof: false);
  final repo = prof.dev;

  Future<GoRouter> open(WidgetTester tester, Faux f, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await f.services.session.refresh();
    final router = buildRouter(f.services);
    await tester.pumpWidget(
      MaterialApp.router(theme: buildTheme(), routerConfig: router),
    );
    await tester.pumpAndSettle();
    return router;
  }

  test('une seule liste, le dernier publié d\'abord', () {
    DevPaper p(String id, int day) => DevPaper(
      id: id,
      description: id,
      createdAt: DateTime(2026, 1, day),
      pages: const ['1'],
    );
    final groups = devsenArea.group([p('a', 1), p('c', 3), p('b', 2)]);
    expect(groups.single.papers.map((p) => p.id), ['c', 'b', 'a']);
  });

  testWidgets('téléphone : on y va depuis l\'onglet BacSen', (tester) async {
    final router = await open(tester, eleve, const Size(390, 1600));
    await tester.tap(find.text('BacSen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DevSen'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/eleve/devsen');
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(find.text('Publier un devoir'), findsNothing);
    expect(find.text('Correction à venir'), findsOneWidget);

    expect(find.byType(ChoiceChip), findsNothing);

    await tester.tap(find.text('Devoir').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Lycée de la Corniche'), findsOneWidget);
    expect(find.textContaining('Page 1 sur 1'), findsOneWidget);
    // La lecture garde aussi l'onglet BacSen allumé.
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('ordinateur : une ligne à part dans le menu', (tester) async {
    final router = await open(tester, prof, const Size(1366, 768));
    await tester.tap(find.text('DevSen'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/prof/devsen');
    expect(find.byType(SegmentedButton<String>), findsNothing);
    expect(find.text('Publier un devoir'), findsOneWidget);
  });

  testWidgets('prof : publier avec une description, modifier, supprimer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> show(String? id) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DevEditorPage(
                    repo: repo,
                    paperId: id,
                    pick: () async => (name: 'd.pdf', bytes: Uint8List(1)),
                    convert: (_) async => [fakePage()],
                  ),
                ),
              ),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
    }

    await show(null);
    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    expect(find.textContaining('la description'), findsOneWidget);

    await tester.enterText(find.byType(TextField), ' Devoir n°2, lycée X ');
    await tester.tap(find.text('Choisir le fichier').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    expect(repo.papers, hasLength(3));
    expect(repo.papers.last.description, 'Devoir n°2, lycée X');

    await show('d2');
    await tester.enterText(find.byType(TextField), 'Composition');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(repo.papers.last.description, 'Composition');
    expect(repo.papers.last.pages, ['1']);

    await show('d2');
    await tester.tap(find.byTooltip('Supprimer le devoir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(repo.papers.any((p) => p.id == 'd2'), isFalse);
  });
}
