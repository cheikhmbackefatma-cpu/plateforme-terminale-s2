import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/exercise_repository.dart';
import 'package:plateforme_s2/domain/ai_import.dart';
import 'package:plateforme_s2/domain/exercise.dart';
import 'package:plateforme_s2/ui/prof/exercices/exercise_editor_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Dépôt factice : aucun appel réseau, enregistre ce qui serait envoyé.
class FakeRepo extends ExerciseRepository {
  FakeRepo() : super(SupabaseClient('http://localhost', 'test'));

  final saved = <Map<String, dynamic>>[];

  @override
  Future<List<Chapter>> chapters() async => const [
    Chapter(4, 'Fonctions logarithmes'),
    Chapter(5, 'Fonctions exponentielles'),
  ];

  @override
  Future<String> save(Exercise e, {required bool publish}) async {
    saved.add(e.toJson(publish: publish));
    return 'id-1';
  }
}

void main() {
  // Créé hors du test : le client Supabase lance ses propres minuteries.
  final repo = FakeRepo();

  testWidgets(
    'QCM IA : publication bloquée tant que les réponses ne sont pas vérifiées',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final r = parseAiResponse(
        '{"titre":"Log","chapitre":"Fonctions logarithmes","questions":['
        '{"type":"vrai_faux","enonce":"ln est croissante","reponse":true,"corrige":"car 1/x > 0"}]}',
        chapters: await repo.chapters(),
        defaultChapterId: 4,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ExerciseEditorPage(repo: repo, draft: r.exercise),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('QCM généré par une IA'), findsOneWidget);

      await tester.tap(find.text('Valider et publier'));
      await tester.pumpAndSettle();
      expect(find.text('Publication impossible'), findsOneWidget);
      expect(find.textContaining('bonne réponse non vérifiée'), findsOneWidget);
      await tester.tap(find.text('Compris'));
      await tester.pumpAndSettle();
      expect(repo.saved, isEmpty);

      await tester.tap(find.text('J\'ai vérifié la bonne réponse'));
      await tester.pump();
      await tester.tap(find.text('Valider et publier'));
      await tester.pumpAndSettle();
      expect(repo.saved.single['status'], 'publie');
      expect(repo.saved.single['source'], 'ia');
      expect(repo.saved.single['questions'][0]['answer'], {'value': true});
      expect(find.text('Exercice publié'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5)); // fin du message
    },
  );
}
