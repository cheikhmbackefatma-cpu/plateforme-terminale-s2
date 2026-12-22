import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/router.dart';
import 'package:plateforme_s2/ui/app_shell.dart';
import 'package:plateforme_s2/ui/auth/login_page.dart';
import 'package:plateforme_s2/ui/desktop.dart';
import 'package:plateforme_s2/ui/theme.dart';

import 'faux_services.dart';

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

void main() {
  setUpAll(loadRealFonts);
  final prof = Faux(prof: true);
  final eleve = Faux(prof: false);
  final profMenuReduit = Faux(prof: true);
  final logout = find.byTooltip('Se déconnecter');

  testWidgets('ordinateur : menu à gauche, gardé sur les écrans de détail', (
    tester,
  ) async {
    final router = await open(tester, prof, const Size(1366, 768));
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('M. Diop'), findsOneWidget);
    expect(logout, findsOneWidget);

    await tester.tap(find.text('Évaluations'));
    await tester.pumpAndSettle();
    expect(find.byType(DesktopTable), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

    await tester.tap(find.text('Connectivité'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/prof/connectivite');
    expect(find.text('M. Diop'), findsOneWidget);

    // Éditeur : plein écran, pour ne pas perdre la saisie d'un clic.
    router.go('/prof/evaluations/nouveau');
    await tester.pumpAndSettle();
    expect(find.text('M. Diop'), findsNothing);
  });

  testWidgets('menu de gauche : réduit aux icônes, choix gardé', (
    tester,
  ) async {
    final f = profMenuReduit;
    for (final size in const [Size(1366, 768), Size(1000, 600)]) {
      final router = await open(tester, f, size);
      if (size.width > 1300) {
        await tester.tap(find.byTooltip('Réduire le menu'));
        await tester.pumpAndSettle();
      }
      // Deuxième ouverture de l'application : le menu est resté réduit.
      expect(find.text('M. Diop'), findsNothing);
      await tester.tap(find.byTooltip('Connectivité'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/prof/connectivite');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
    await open(tester, f, const Size(1366, 768));
    await tester.tap(find.byTooltip('Ouvrir le menu'));
    await tester.pumpAndSettle();
    expect(find.text('M. Diop'), findsOneWidget);
  });

  testWidgets('téléphone, même couché : menu du bas', (tester) async {
    for (final size in const [Size(390, 844), Size(1000, 430)]) {
      await open(tester, eleve, size);
      expect(find.byType(NavigationBar), findsOneWidget, reason: '$size');
      expect(find.text('Moussa Fall'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('changer la taille de la fenêtre garde la saisie', (
    tester,
  ) async {
    final router = await open(tester, eleve, const Size(1366, 768));
    router.go('/eleve/mot-de-passe');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'brouillon-1');
    for (final size in const [Size(500, 900), Size(1366, 768)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.text('brouillon-1'), findsOneWidget, reason: '$size');
    }
  });

  testWidgets('connexion : la saisie survit au changement de taille', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: LoginPage(auth: eleve.auth),
      ),
    );
    expect(find.text('Connexion'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('login-id')), '771234567');
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('Connexion'), findsNothing);
    expect(find.text('771234567'), findsOneWidget);
  });

  testWidgets('BacSen : épreuve et correction côte à côte', (tester) async {
    final router = await open(tester, eleve, const Size(1366, 768));
    router.go('/eleve/bacsen/b25');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Épreuve et correction'));
    await tester.pumpAndSettle();
    expect(find.byType(TabBarView), findsNothing);
    expect(find.textContaining('Page 1 sur'), findsNWidgets(2));
    // Sans correction publiée, rien à mettre à côté.
    router.go('/eleve/bacsen/b26');
    await tester.pumpAndSettle();
    expect(find.text('Épreuve et correction'), findsNothing);
  });

  testWidgets('banque : recherche et vues', (tester) async {
    final router = await open(tester, prof, const Size(1366, 768));
    router.go('/prof/exercices');
    await tester.pumpAndSettle();
    expect(find.text('Exercice 0'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'exercice 2');
    await tester.pumpAndSettle();
    expect(find.text('Exercice 0'), findsNothing);
    expect(find.text('Exercice 2'), findsOneWidget);
    await tester.tap(find.text('Archives'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun exercice ne correspond.'), findsOneWidget);
  });

  testWidgets('connectivité : les chiffres filtrent le tableau', (
    tester,
  ) async {
    final router = await open(tester, prof, const Size(1366, 768));
    router.go('/prof/connectivite');
    await tester.pumpAndSettle();
    expect(find.text('Awa Ndiaye'), findsOneWidget);
    await tester.tap(find.text('Jamais connectés'));
    await tester.pumpAndSettle();
    expect(find.text('Awa Ndiaye'), findsNothing);
    expect(find.text('Moussa Fall'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('copies reçues : incidents résumés, détail à la demande', (
    tester,
  ) async {
    final router = await open(tester, prof, const Size(1366, 768));
    router.go('/prof/evaluations/e5/copies');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avec incidents'));
    await tester.pumpAndSettle();
    expect(
      find.text('12 sorties (4 min) · Verrouillage désactivé'),
      findsOneWidget,
    );
    expect(find.textContaining('Passée dans Safari'), findsOneWidget);
    await tester.tap(find.byTooltip('Actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Détail des incidents'));
    await tester.pumpAndSettle();
    expect(find.text('Sortie de l\'application'), findsWidgets);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Imprimer les notes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('4 élèves, par ordre'), findsOneWidget);
    expect(find.text('Enregistrer en PDF'), findsOneWidget);
  });

  testWidgets('copie rendue après incident : « Renvoyer » sur la ligne', (
    tester,
  ) async {
    for (final size in const [Size(1366, 768), Size(390, 3000)]) {
      final router = await open(tester, prof, size);
      router.go('/prof/evaluations/e5/copies');
      await tester.pumpAndSettle();
      if (size.width > 1000) {
        await tester.tap(find.text('Avec incidents'));
        await tester.pumpAndSettle();
      }
      // Une seule copie est concernée ; les autres gardent le menu ⋮.
      await tester.tap(find.text('Renvoyer à l\'élève'));
      await tester.pumpAndSettle();
      expect(find.text('Renvoyer la copie de Fatou Sarr ?'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('réglage : durée tapée au clavier, vérifiée', (tester) async {
    final router = await open(tester, prof, const Size(1366, 900));
    router.go('/prof/evaluations/nouveau');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Devoir');
    await tester.enterText(find.byKey(const Key('duree')), '400');
    await tester.tap(find.text('Enregistrer'));
    await tester.pump();
    expect(find.text('La durée va de 10 à 300 minutes.'), findsOneWidget);
    await tester.tap(find.text('Épreuve blanche'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '240'), findsOneWidget);
    expect(find.text('10 à 300'), findsNothing);
  });

  for (final size in const [
    Size(1000, 600),
    Size(1280, 680),
    Size(1920, 1080),
  ]) {
    testWidgets('aucun débordement en $size', (tester) async {
      for (final (f, routes) in [
        (
          prof,
          [
            for (final t in [...profTabs, ...profShortcuts]) t.route,
            '/prof/classe/c1',
            '/prof/evaluations/e5/copies',
            '/prof/bacsen/b25',
            '/prof/evaluations/nouveau',
          ],
        ),
        (
          eleve,
          [
            for (final t in eleveTabs) t.route,
            '/eleve/mot-de-passe',
            '/eleve/bacsen/b25',
          ],
        ),
      ]) {
        final router = await open(tester, f, size);
        for (final r in routes) {
          router.go(r);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$r $size');
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
