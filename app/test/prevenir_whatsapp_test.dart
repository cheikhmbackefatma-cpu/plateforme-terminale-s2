import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/evaluation_repository.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/domain/paper.dart';
import 'package:plateforme_s2/ui/prof/evaluations/evaluation_editor_page.dart';
import 'package:plateforme_s2/ui/prof/evaluations/evaluations_page.dart';
import 'package:plateforme_s2/ui/prof/evaluations/prevenir_whatsapp.dart';
import 'package:plateforme_s2/ui/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'faux_services.dart';

const cle = 'K7M3PX9A';

EvaluationInfo devoir({
  String kind = 'evaluation',
  int minutes = 90,
  DateTime? opens,
  DateTime? closes,
}) => EvaluationInfo(
  id: 'n1',
  classId: 'c1',
  title: 'Devoir n°4 – Suites & limites',
  kind: kind,
  durationMinutes: minutes,
  opensAt: opens ?? DateTime(2027, 1, 4, 8),
  closesAt: closes ?? DateTime(2027, 2, 1, 18, 5),
  shuffle: false,
  maxAttempts: 1,
  networkRule: 'signaler',
);

class EvalsPublication extends FauxEvals {
  EvalsPublication(super.c, super.store) : super(prof: true);

  EvaluationInfo current = devoir(
    opens: now.add(const Duration(days: 1)),
    closes: now.add(const Duration(days: 2)),
  );

  @override
  Future<List<EvaluationInfo>> listAll() async => [
    EvaluationInfo.fromJson({
      ...current.toJson(),
      'published_at': now.toIso8601String(),
    }),
  ];
  @override
  Future<EvaluationInfo> get(String id) async => current;
  @override
  Future<String?> accessCode(String id) async => cle;
  @override
  Future<List<String>> exerciseIds(String evaluationId) async => ['x0'];
  @override
  Future<String> save({
    String? id,
    required String classId,
    required String title,
    required String kind,
    required int durationMinutes,
    required DateTime opensAt,
    required DateTime closesAt,
    required bool shuffle,
    required String networkRule,
    required String accessCode,
    double paperPoints = 0,
    List<RubricCriterion> rubric = const [],
  }) async => 'n1';
  @override
  Future<int> publish(
    EvaluationInfo e,
    List<String> exerciseIds,
    String accessCode,
  ) async => 48 * 1024;
  @override
  Future<String?> notifyStudents(String evaluationId) async => null;
}

/// Le bouton « Publier » tourne derrière la fenêtre : pumpAndSettle n'en
/// verrait jamais la fin.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  setUpAll(loadRealFonts);

  group('message', () {
    test('titre, dates, durée et rappel de télécharger le sujet', () {
      expect(
        messageEvaluation(devoir()),
        'Bonjour à tous, une évaluation de maths est prévue sur BacEnPoche.\n'
        '\n'
        'Devoir n°4 – Suites & limites\n'
        'Ouverture : lundi 4 janvier à 8h00\n'
        'Fermeture : lundi 1er février à 18h05\n'
        'Durée : 1 h 30\n'
        '\n'
        'Avant l\'épreuve, ouvrez l\'application avec internet et '
        'téléchargez le sujet.\n'
        'La clé d\'accès sera donnée au début de l\'épreuve.',
      );
    });

    test('durées et épreuve blanche', () {
      expect(
        messageEvaluation(devoir(minutes: 45)),
        contains('Durée : 45 min'),
      );
      final m = messageEvaluation(
        devoir(kind: 'epreuve_blanche', minutes: 240),
      );
      expect(m, contains('une épreuve blanche de maths'));
      expect(m, contains('Durée : 4 h\n'));
    });
  });

  test('message de la clé', () {
    expect(
      messageCle(devoir(), 'k7m3-px9a'),
      'BacEnPoche, Devoir n°4 – Suites & limites\n'
      'Clé d\'accès : $cle\n'
      '\n'
      '1. Vérifiez que le sujet est téléchargé.\n'
      '2. Notez la clé, puis coupez internet (mode avion).\n'
      '3. Dans l\'application, touchez « Commencer » et saisissez la clé.\n'
      '\n'
      'Durée : 1 h 30. Fermeture : lundi 1er février à 18h05.',
    );
  });

  final client = SupabaseClient('http://localhost', 'test');
  final evals = EvalsPublication(client, MemoryStore());
  final faux = Faux(prof: true);

  for (final size in const [Size(390, 844), Size(1366, 768)]) {
    group('$size', () {
      late List<Uri> opened;
      late String? copied;
      late bool whatsApp;

      Future<void> show(WidgetTester tester, Widget page) async {
        opened = [];
        copied = null;
        whatsApp = true;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          (call) async {
            opened.add(Uri.parse((call.arguments as Map)['url'] as String));
            if (!whatsApp) throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
            return true;
          },
        );
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: page));
        await tester.pumpAndSettle();
      }

      Widget editor() => EvaluationEditorPage(
        repo: evals,
        exercises: faux.services.exercises,
        classes: faux.classes,
        evaluationId: 'n1',
      );

      testWidgets('après la publication', (tester) async {
        await show(tester, editor());
        await tester.tap(find.text('Publier'));
        await settle(tester);
        expect(find.text('Évaluation publiée'), findsOneWidget);
        expect(opened, isEmpty, reason: 'rien ne part sans le prof');

        await tester.tap(find.text('Prévenir sur WhatsApp'));
        await settle(tester);
        expect(opened.single.host, 'wa.me');
        expect(opened.single.path, '/');
        final text = opened.single.queryParameters['text']!;
        expect(text, messageEvaluation(evals.current));
        expect(text, isNot(contains(cle)));
        expect(copied, isNull);
        // La clé reste affichée au retour de WhatsApp.
        expect(find.text('Évaluation publiée'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('sans WhatsApp, le message est copié', (tester) async {
        await show(tester, editor());
        await tester.tap(find.text('Publier'));
        await settle(tester);
        whatsApp = false;
        await tester.tap(find.text('Prévenir sur WhatsApp'));
        await settle(tester);
        expect(find.text('WhatsApp ne s\'est pas ouvert'), findsOneWidget);
        expect(copied, messageEvaluation(evals.current));
      });

      testWidgets('depuis la liste, si elle n\'est pas fermée', (tester) async {
        await show(tester, EvaluationsPage(repo: faux.services.evaluations));
        // Fermée : rien à annoncer.
        await tester.tap(find.byTooltip('Autres actions').first);
        await tester.pumpAndSettle();
        expect(find.text('Retirer de la publication'), findsOneWidget);
        expect(find.textContaining('WhatsApp'), findsNothing);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Autres actions').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Prévenir sur WhatsApp'));
        await tester.pumpAndSettle();
        expect(
          opened.single.queryParameters['text'],
          contains('Devoir n°3 – Suites'),
        );
        expect(tester.takeException(), isNull);
      });

      Future<void> sendKey(WidgetTester tester) async {
        await tester.tap(find.byTooltip('Autres actions'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Envoyer la clé sur WhatsApp'));
        await tester.pumpAndSettle();
      }

      testWidgets('clé : un seul geste pendant l\'épreuve', (tester) async {
        final before = evals.current;
        addTearDown(() => evals.current = before);
        evals.current = devoir(
          opens: now.subtract(const Duration(hours: 1)),
          closes: now.add(const Duration(hours: 3)),
        );
        await show(tester, EvaluationsPage(repo: evals));
        await sendKey(tester);
        expect(find.byType(AlertDialog), findsNothing);
        expect(
          opened.single.queryParameters['text'],
          contains('Clé d\'accès : $cle'),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('clé : confirmation avant l\'ouverture', (tester) async {
        await show(tester, EvaluationsPage(repo: evals));
        await sendKey(tester);
        expect(find.textContaining('pas encore ouverte'), findsOneWidget);
        await tester.tap(find.text('Attendre'));
        await tester.pumpAndSettle();
        expect(opened, isEmpty);

        await sendKey(tester);
        await tester.tap(find.text('Envoyer quand même'));
        await tester.pumpAndSettle();
        expect(opened, hasLength(1));
        expect(tester.takeException(), isNull);
      });
    });
  }
}
