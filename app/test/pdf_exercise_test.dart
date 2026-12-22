import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/exercise_repository.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/domain/attempt.dart';
import 'package:plateforme_s2/domain/evaluation_package.dart';
import 'package:plateforme_s2/domain/exercise.dart';
import 'package:plateforme_s2/ui/eleve/evaluations/exam_page.dart';
import 'package:plateforme_s2/ui/prof/exercices/pdf_exercise_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'exam_test.dart' show FakeEvalRepo, FakeLockdown;

/// Petite page JPEG blanche, comme celles tirées d'un PDF.
final page = Uint8List.fromList(
  img.encodeJpg(
    img.Image(width: 40, height: 56)..clear(img.ColorRgb8(255, 255, 255)),
  ),
);

class FakeRepo extends ExerciseRepository {
  FakeRepo() : super(SupabaseClient('http://localhost', 'test'));

  final saved = <Map<String, dynamic>>[];
  final uploaded = <String>[];

  /// Base où la migration « Sans chapitre précis » n'est pas encore passée.
  bool ancienneBase = false;

  @override
  Future<List<Chapter>> chapters() async => [
    const Chapter(4, 'Fonctions logarithmes'),
    if (!ancienneBase) const Chapter(99, 'Sans chapitre précis'),
  ];

  @override
  Future<String> uploadImage(Uint8List bytes, String fileName) async {
    uploaded.add(fileName);
    return 'img/$fileName';
  }

  @override
  Future<String> save(Exercise e, {required bool publish}) async {
    saved.add(e.toJson(publish: publish));
    return 'id-pdf';
  }
}

void main() {
  final repo = FakeRepo();
  final ancien = FakeRepo()..ancienneBase = true;
  final client = SupabaseClient('http://localhost', 'test');

  test('un exercice PDF sans question peut être publié', () {
    final pdf = Exercise(chapterId: 4, title: 'Bac 2024', images: ['p1.jpg']);
    expect(pdf.isPdfOnly, isTrue);
    expect(pdf.publishProblems(), isEmpty);
    final vide = Exercise(chapterId: 4, title: 'Vide');
    expect(vide.publishProblems(), ['Aucune question ni énoncé PDF']);
  });

  testWidgets('le prof dépose un PDF : pages envoyées, exercice publié', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: PdfExercisePage(
          repo: repo,
          pick: () async => (name: 'Bac 2024.pdf', bytes: Uint8List(4)),
          convert: (_) async => [page, page],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choisir le PDF de l\'exercice'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 page(s)'), findsOneWidget);
    expect(
      find.text('Ouvrir l\'énoncé en plein écran (2 pages)'),
      findsOneWidget,
    );

    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    expect(repo.uploaded, ['Bac 2024-page1.jpg', 'Bac 2024-page2.jpg']);
    final saved = repo.saved.single;
    expect(saved['title'], 'Bac 2024');
    expect(saved['status'], 'publie');
    expect(saved['questions'], isEmpty);
    // Chapitre non précisé : jamais rangé d'office dans un vrai chapitre.
    expect(saved['chapter_id'], Chapter.noneId);
    expect((saved['images'] as List).length, 2);
  });

  testWidgets('ancienne base : le prof doit choisir le chapitre', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: PdfExercisePage(
          repo: ancien,
          pick: () async => (name: 'Bac.pdf', bytes: Uint8List(4)),
          convert: (_) async => [page],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir le PDF de l\'exercice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    expect(find.text('Choisissez un chapitre.'), findsOneWidget);
    expect(ancien.uploaded, isEmpty);
    expect(ancien.saved, isEmpty);
  });

  testWidgets('en évaluation, l\'élève ouvre le PDF en plein écran', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final b64 = base64Encode(page);
    final package = EvaluationPackage(
      evaluationId: 'ev2',
      title: 'Devoir PDF',
      durationMinutes: 60,
      closesAt: DateTime.now().add(const Duration(days: 1)),
      shuffle: false,
      networkRule: 'soumettre',
      paperPoints: 20,
      images: {'p1.jpg': b64, 'p2.jpg': b64},
      exercises: [
        Exercise(
          id: 'e9',
          chapterId: 4,
          title: 'Sujet du bac',
          images: ['p1.jpg', 'p2.jpg'],
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ExamPage(
          repo: FakeEvalRepo(client, MemoryStore()),
          package: package,
          attempt: LocalAttempt(
            id: 'a9',
            evaluationId: 'ev2',
            startedAt: DateTime.now(),
            durationMinutes: 60,
            questionOrder: const [],
          ),
          lockdown: FakeLockdown(),
          offlineChanges: Stream.value(true),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Sujet du bac'), findsOneWidget);

    await tester.tap(find.text('Ouvrir l\'énoncé en plein écran (2 pages)'));
    await tester.pumpAndSettle();
    expect(find.text('Page 1 / 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Page suivante'));
    await tester.pumpAndSettle();
    expect(find.text('Page 2 / 2'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
