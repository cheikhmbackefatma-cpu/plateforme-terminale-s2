import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/bac_repository.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/data/paper_repository.dart';
import 'package:plateforme_s2/domain/bac_paper.dart';
import 'package:plateforme_s2/ui/bacsen/bac_editor_page.dart';
import 'package:plateforme_s2/ui/epreuves/paper_list_page.dart';
import 'package:plateforme_s2/ui/epreuves/paper_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'faux_services.dart';

/// Les mêmes adresses que l'application, avec un choix de PDF simulé.
Widget app(FauxBac repo, {required bool prof, String? start}) {
  final base = prof ? '/prof/bacsen' : '/eleve/bacsen';
  Widget editor(String? id) => BacEditorPage(
    repo: repo,
    paperId: id,
    pick: () async => (name: 'sujet.pdf', bytes: Uint8List(1)),
    convert: (_) async => [fakePage(), fakePage()],
  );
  return MaterialApp.router(
    routerConfig: GoRouter(
      initialLocation: start ?? base,
      routes: [
        GoRoute(
          path: base,
          builder: (_, _) =>
              PaperListPage(repo: repo, area: bacsenArea, isProf: prof),
          routes: [
            GoRoute(path: 'nouveau', builder: (_, _) => editor(null)),
            GoRoute(
              path: ':id',
              builder: (_, s) => PaperPage(
                repo: repo,
                area: bacsenArea,
                id: s.pathParameters['id']!,
                correctionFirst:
                    s.uri.queryParameters['partie'] == 'correction',
              ),
              routes: [
                GoRoute(
                  path: 'modifier',
                  builder: (_, s) => editor(s.pathParameters['id']),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );
}

void tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Faux serveur Supabase : base et stockage en mémoire.
class FakeServer {
  bool up = true;
  final rows = <Map<String, dynamic>>[];
  final files = <String, List<int>>{};
  bool refuseInsert = false;

  /// Page dont l'envoi échoue.
  String? refusePage;

  late final client = SupabaseClient(
    'http://localhost',
    'test',
    httpClient: MockClient((req) async {
      if (!up) throw http.ClientException('hors ligne');
      http.Response json(Object body, [int status = 200]) => http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
        request: req,
      );
      final path = req.url.path;
      if (path.startsWith('/rest/v1/bac_papers')) {
        if (req.method == 'GET') return json(rows);
        if (refuseInsert) {
          return json({'code': '23505', 'message': 'duplicate key'}, 409);
        }
        final data = jsonDecode(req.body) as Map<String, dynamic>;
        if (req.method == 'POST') {
          rows.add({'id': 'n${rows.length}', ...data});
        } else {
          rows.first.addAll(data);
        }
        return json({'id': rows.first['id']});
      }
      if (path.startsWith('/storage/v1/object/')) {
        final name = path.split('/').last;
        if (req.method == 'POST') {
          if (refusePage != null && name.endsWith(refusePage!)) {
            return json({'message': 'refusé'}, 400);
          }
          files[name] = req.bodyBytes;
          return json({'Key': 'bacsen/$name', 'Id': name});
        }
        if (req.method == 'DELETE') {
          for (final p in (jsonDecode(req.body) as Map)['prefixes'] as List) {
            files.remove(p);
          }
          return json(<Object>[]);
        }
        return http.Response.bytes([1, 2, 3], 200, request: req);
      }
      return json({'message': 'inconnu'}, 404);
    }),
  );
}

void main() {
  setUpAll(loadRealFonts);

  test('classées par année, la plus récente d\'abord', () {
    final groups = groupByYear(const [
      BacPaper(id: 'a', year: 2024, pages: ['1']),
      BacPaper(
        id: 'b',
        year: 2025,
        session: BacSession.remplacement,
        pages: ['1'],
      ),
      BacPaper(id: 'c', year: 2025, pages: ['1']),
    ]);
    expect(groups.map((g) => g.year), [2025, 2024]);
    expect(groups.first.papers.map((p) => p.id), ['c', 'b']);
    final p = groups.first.papers.last;
    expect(BacPaper.fromJson(p.toJson()).session, BacSession.remplacement);
  });

  group('dépôt', () {
    test('longue épreuve : pages dans l\'ordre, rien ne reste si une page '
        'échoue', () async {
      final server = FakeServer();
      final repo = BacRepository(server.client, MemoryStore());
      Future<String> send() => repo.save(
        year: 2025,
        session: BacSession.normale,
        subject: 'Mathématiques',
        pages: [for (var i = 0; i < 11; i++) Uint8List(i + 1)],
      );
      server.refusePage = '-epreuve-3.jpg';
      await expectLater(send(), throwsA(anything));
      expect(server.files, isEmpty);
      expect(server.rows, isEmpty);

      server.refusePage = null;
      await send();
      final pages = (await repo.list()).$1.single.pages;
      expect([
        for (final p in pages) server.files[p]!.isNotEmpty,
      ], everyElement(isTrue));
      expect(
        [for (final p in pages) p.split('-epreuve-').last],
        [for (var i = 1; i <= 11; i++) '$i.jpg'],
      );
    });

    test('publier, ajouter la correction, remplacer l\'épreuve', () async {
      final server = FakeServer();
      final repo = BacRepository(server.client, MemoryStore());
      Future<BacPaper> only() async => (await repo.list()).$1.single;

      await repo.save(
        year: 2025,
        session: BacSession.normale,
        subject: 'Mathématiques',
        pages: [Uint8List(3), Uint8List(3)],
      );
      var p = await only();
      expect(p.pages, hasLength(2));
      expect(p.hasCorrection, isFalse);

      await repo.save(
        previous: p,
        year: 2025,
        session: BacSession.normale,
        subject: 'Mathématiques',
        correction: [Uint8List(3)],
      );
      final old = p.pages;
      p = await only();
      expect(p.pages, old);
      expect(server.files.keys, unorderedEquals(p.allPages));

      // Anciennes pages remplacées : retirées du stockage.
      await repo.save(
        previous: p,
        year: 2025,
        session: BacSession.normale,
        subject: 'Mathématiques',
        pages: [Uint8List(3)],
      );
      p = await only();
      expect(server.files.keys, unorderedEquals(p.allPages));
      expect(p.hasCorrection, isTrue);
    });

    test('épreuve en double : message clair et aucun fichier perdu', () async {
      final server = FakeServer()..refuseInsert = true;
      final repo = BacRepository(server.client, MemoryStore());
      await expectLater(
        repo.save(
          year: 2025,
          session: BacSession.normale,
          subject: 'Mathématiques',
          pages: [Uint8List(3)],
        ),
        throwsA(isA<BacPaperExists>()),
      );
      expect(server.files, isEmpty);
    });

    test('gardée sur l\'appareil : lisible sans internet', () async {
      final server = FakeServer()
        ..rows.add(
          const BacPaper(
            id: 'x',
            year: 2025,
            pages: ['p.jpg'],
            correctionPages: ['c.jpg'],
          ).toJson(),
        );
      final store = MemoryStore();
      final online = BacRepository(server.client, store);
      final p = (await online.list()).$1.single;
      expect(await online.isOffline(p), isFalse);
      await online.keepOffline(p);
      expect(await online.isOffline(p), isTrue);

      // Application relancée en mode avion.
      server.up = false;
      final offline = BacRepository(server.client, store);
      final (papers, fromCache) = await offline.list();
      expect(fromCache, isTrue);
      expect(papers.single.id, 'x');
      expect(await offline.page('c.jpg'), [1, 2, 3]);

      // Épreuve retirée par le prof : la place est libérée.
      server
        ..up = true
        ..rows.clear();
      await online.list();
      expect(await store.keys('bacsen_page_'), isEmpty);
    });
  });

  final client = SupabaseClient('http://localhost', 'test');
  FauxBac repo() => FauxBac(client, MemoryStore());

  testWidgets('élève : filtre par année, épreuve et correction', (
    tester,
  ) async {
    tall(tester);
    await tester.pumpWidget(app(repo(), prof: false));
    await tester.pumpAndSettle();
    expect(find.text('Bac 2026'), findsOneWidget);
    expect(find.text('Correction à venir'), findsOneWidget);
    expect(find.text('Publier une épreuve'), findsNothing);
    expect(find.text('Modifier'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, '2024'));
    await tester.pumpAndSettle();
    expect(find.text('Bac 2026'), findsNothing);
    expect(find.text('Bac 2024'), findsOneWidget);

    await tester.tap(find.text('Correction'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Page 1 sur 1'), findsOneWidget);
    await tester.tap(find.text('Épreuve'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Page 1 sur 1'), findsOneWidget);
  });

  testWidgets('prof : publier sans notification, doublon refusé', (
    tester,
  ) async {
    tall(tester);
    final r = repo();
    await tester.pumpWidget(app(r, prof: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publier une épreuve'));
    await tester.pumpAndSettle();

    expect(find.text('Prévenir les élèves'), findsNothing);

    // Sans PDF : rien n'est envoyé.
    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    expect(r.saves, 0);

    await tester.tap(find.text('Choisir le fichier').first);
    await tester.pumpAndSettle();
    expect(find.text('2 page(s) · prêt à publier'), findsOneWidget);
    // L'année en cours, session normale : pas de doublon si elle est libre.
    r.papers = r.papers.where((p) => p.year != DateTime.now().year).toList();
    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    expect(r.saves, 1);
    expect(find.text('Épreuves publiées aux élèves'), findsOneWidget);

    await tester.tap(find.text('Publier une épreuve'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir le fichier').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    expect(find.textContaining('existe déjà'), findsOneWidget);
    expect(r.saves, 1);
  });

  testWidgets('prof : ajouter la correction plus tard, puis supprimer', (
    tester,
  ) async {
    tall(tester);
    final r = repo();
    await tester.pumpWidget(app(r, prof: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter la correction'));
    await tester.pumpAndSettle();
    expect(find.text('Déjà en ligne'), findsOneWidget);
    await tester.tap(find.text('Choisir le fichier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Correction manquante'), findsNothing);

    await tester.tap(find.text('Modifier').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Supprimer l\'épreuve'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(r.papers.any((p) => p.id == 'b26'), isFalse);
    expect(find.text('Bac 2026'), findsNothing);
  });

  testWidgets('base pas encore mise à jour : consigne pour le prof', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(repo()..error = PapersNotInstalled(), prof: true),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('bacsen.sql'), findsOneWidget);
  });
}
