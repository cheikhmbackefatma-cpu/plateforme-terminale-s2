import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/prof_dashboard.dart';
import 'package:plateforme_s2/router.dart';
import 'package:plateforme_s2/ui/app_shell.dart';
import 'package:plateforme_s2/ui/eleve/profil_page.dart';
import 'package:plateforme_s2/ui/theme.dart';

import 'faux_services.dart';

Future<GoRouter> open(WidgetTester tester, Faux f, {double width = 390}) async {
  tester.view.physicalSize = Size(width, 2600);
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
  final eleveHorsLigne = Faux(prof: false)..classes.offline = true;

  test('onglet actif selon l\'adresse', () {
    expect(tabIndexFor('/prof', profTabs), 0);
    expect(tabIndexFor('/prof/bacsen/x/modifier', profTabs), 3);
    expect(tabIndexFor('/prof/classe/1', profTabs), 0);
    expect(tabIndexFor('/eleve/profil', phoneTabs(eleveTabs)), 4);
    expect(phoneTabs(profTabs), hasLength(5));
  });

  test('titres courts des colonnes', () {
    expect(shortEvaluationTitle('Devoir n°2 – Limites'), 'Dev. 2');
    expect(shortEvaluationTitle('Interro 12'), 'Int. 12');
    expect(shortEvaluationTitle('Évaluation n° 3'), 'Éva. 3');
    expect(shortEvaluationTitle('Bac blanc'), 'Bac bl…');
  });

  test('initiales et numéro lisible', () {
    expect(initials('Moussa Fall'), 'MF');
    expect(initials(' Awa '), 'A');
    expect(readablePhone('221771234567'), '77 123 45 67');
    expect(readablePhone('+33612345678'), '+33612345678');
  });

  test('chiffres du tableau de bord du prof', () async {
    final s = prof.services;
    final b = ProfDashboard.build(
      classes: await s.classes.myClasses(),
      students: await s.classes.students(),
      evaluations: evaluations,
      attempts: allAttempts,
      reopened: {'p3'},
      now: now,
    );
    expect(b.studentCount, 4);
    expect((b.online, b.never), (2, 1));
    // La copie renvoyée n'est ni à corriger, ni comptée comme rendue.
    expect(b.toGradeCount, 2);
    expect(b.returned.single.student, 'Moussa Fall');
    expect(b.running.single.info.id, 'e5');
    expect((b.running.single.received, b.running.single.expected), (2, 4));
    expect(b.average, closeTo((13.625 + 11.5 + 8.625 + 10.5) / 4, 1e-9));
    expect(b.tracked!.id, 'c1');
    expect(b.toWatch(2).map((e) => e.name), ['Ibrahima Ba', 'Moussa Fall']);
  });

  testWidgets('prof : accueil, menu du bas et retour à l\'accueil', (
    tester,
  ) async {
    final router = await open(tester, prof);
    expect(find.text('2 copies papier à corriger'), findsOneWidget);
    expect(find.text('1 copie renvoyée en attente'), findsOneWidget);
    expect(find.text('2 copies rendues sur 4'), findsOneWidget);
    expect(find.text('Dev. 2'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('BacSen'));
    await tester.pumpAndSettle();
    expect(find.text('Publier une épreuve'), findsOneWidget);
    expect(router.state.uri.path, '/prof/bacsen');

    // « Retour » d'Android sur un onglet : l'accueil, pas la sortie de l'app.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Espace prof'), findsOneWidget);

    // Les écrans ouverts depuis l'accueil couvrent le menu.
    await tester.tap(find.text('Tous les élèves'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Espace prof'), findsOneWidget);
  });

  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('aucun débordement en largeur $width', (tester) async {
      for (final (f, tabs) in [(prof, profTabs), (eleve, eleveTabs)]) {
        final router = await open(tester, f, width: width);
        for (final t in tabs) {
          router.go(t.route);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '${t.route} $width');
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('élève : accueil complet, puis profil et mot de passe', (
    tester,
  ) async {
    await open(tester, eleve);
    expect(find.text('À reprendre'), findsOneWidget);
    expect(find.text('Reprendre'), findsOneWidget);
    expect(find.text('Commencer'), findsOneWidget);
    expect(find.text('Télécharger'), findsOneWidget);
    expect(find.text('10,50 / 20', findRichText: true), findsOneWidget);
    expect(find.text('Suites numériques'), findsOneWidget);

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('MF'), findsOneWidget);
    expect(find.text('77 000 00 00'), findsOneWidget);
    expect(find.text('Non renseigné'), findsOneWidget);

    await tester.tap(find.text('Changer mon mot de passe'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'nouveau-123');
    await tester.enterText(find.byType(TextFormField).at(1), 'autre');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(eleve.auth.newPassword, isNull);
    await tester.enterText(find.byType(TextFormField).at(1), 'nouveau-123');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(eleve.auth.newPassword, 'nouveau-123');
    expect(find.text('Mon profil'), findsOneWidget);
  });

  testWidgets('élève sans internet : les évaluations restent accessibles', (
    tester,
  ) async {
    await open(tester, eleveHorsLigne);
    expect(find.text('Commencer'), findsOneWidget);
  });

  testWidgets('rafraîchir le profil ne fait pas quitter l\'écran', (
    tester,
  ) async {
    final router = await open(tester, eleve);
    router.go('/eleve/profil');
    await tester.pumpAndSettle();
    final refresh = eleve.services.session.refresh();
    await tester.pump();
    await refresh;
    await tester.pumpAndSettle();
    expect(find.text('Mon profil'), findsOneWidget);
  });
}
