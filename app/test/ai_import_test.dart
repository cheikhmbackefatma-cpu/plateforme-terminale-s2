import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/domain/ai_import.dart';
import 'package:plateforme_s2/domain/exercise.dart';

const chapters = [
  Chapter(4, 'Fonctions logarithmes'),
  Chapter(5, 'Fonctions exponentielles'),
  Chapter(10, 'Nombres complexes'),
];

AiImportResult parse(String s) =>
    parseAiResponse(s, chapters: chapters, defaultChapterId: 1);

void main() {
  test('consigne : contient l\'exercice et le format JSON', () {
    final p = buildAiPrompt(
      exercise: 'Étudier f(x) = ln(x)/x',
      chapter: 'Fonctions logarithmes',
    );
    expect(p, contains('Étudier f(x) = ln(x)/x'));
    expect(p, contains('"bonnes_reponses"'));
    expect(p, contains('Chapitre : Fonctions logarithmes'));
  });

  test('réponse complète dans un bloc ```json avec texte autour', () {
    final r = parse('''
Voici le QCM demandé :
```json
{
  "titre": "Logarithme népérien",
  "chapitre": "Logarithmes",
  "difficulte": 5,
  "enonce": "Soit \$f(x) = \\\\ln x\$.",
  "questions": [
    {"type": "qcm", "enonce": "\$\\\\ln 1\$ vaut", "choix": ["0", "1", "e", "-1"], "bonnes_reponses": [0], "points": 2, "corrige": "\$\\\\ln 1 = 0\$"},
    {"type": "vrai_faux", "enonce": "ln est croissante", "reponse": "vrai"},
    {"type": "numerique", "enonce": "\$\\\\ln(e^2)\$", "valeur": "2", "tolerance": 0},
    {"type": "courte", "enonce": "Dérivée de ln", "reponses_acceptees": ["1/x"]}
  ]
}
```
Bonne révision !''');
    final e = r.exercise;
    expect(e.title, 'Logarithme népérien');
    expect(e.chapterId, 4);
    expect(e.difficulty, 3);
    expect(e.source, 'ia');
    expect(e.statement, r'Soit $f(x) = \ln x$.');
    expect(e.questions.length, 4);
    expect(e.questions[0].answer.choices, {'a'});
    expect(e.questions[0].choices.map((c) => c.id), ['a', 'b', 'c', 'd']);
    expect(e.questions[1].answer.boolValue, isTrue);
    expect(e.questions[2].answer.number, 2);
    expect(e.questions[3].answer.accepted, ['1/x']);
    expect(
      e.questions.every((q) => !q.verified),
      isTrue,
      reason: 'le prof doit vérifier chaque réponse',
    );
    expect(r.warnings, isEmpty);
  });

  test('LaTeX non échappé par l\'IA (\\frac, \\ln, \\times) réparé', () {
    final r = parse(
      r'''{"titre":"t","questions":[
      {"type":"courte","enonce":"Calculer $\frac{1}{2} \times \ln e$\nsur une ligne","reponses_acceptees":["1/2"]}]}''',
    );
    expect(
      r.exercise.questions.single.prompt,
      'Calculer \$\\frac{1}{2} \\times \\ln e\$\nsur une ligne',
    );
  });

  test('questions invalides ignorées avec avertissement', () {
    final r = parse(
      '{"questions":[{"type":"qcm","enonce":"x","choix":["a","b"]},'
      '{"type":"vrai_faux","enonce":"y","reponse":false},{"type":"dessin","enonce":"z"}]}',
    );
    expect(r.exercise.questions.length, 1);
    expect(r.warnings.length, 2);
    expect(r.warnings.first, contains('bonne réponse absente'));
  });

  test('chapitre inconnu signalé', () {
    final r = parse(
      '{"chapitre":"Géométrie dans l\'espace","questions":[{"type":"vrai_faux","enonce":"y","reponse":true}]}',
    );
    expect(r.suggestedChapter, isNull);
    expect(r.exercise.chapterId, 1);
    expect(r.warnings.single, contains('non reconnu'));
  });

  test('réponse illisible', () {
    expect(() => parse('Je ne peux pas'), throwsFormatException);
    expect(() => parse('{"questions": [}'), throwsFormatException);
    expect(() => parse('{"questions": []}'), throwsFormatException);
  });

  test('publication bloquée tant que les réponses ne sont pas vérifiées', () {
    final e = parse(
      '{"titre":"t","questions":[{"type":"vrai_faux","enonce":"y","reponse":true}]}',
    ).exercise;
    expect(
      e.publishProblems(),
      contains('Question 1 : bonne réponse non vérifiée'),
    );
    e.questions.single.verified = true;
    expect(e.publishProblems(), isEmpty);
  });

  group('fichiers joints à l\'IA', () {
    AiFile file(String name, int size) => AiFile(
      name: name,
      mimeType: aiMimeType(name)!,
      bytes: Uint8List(size),
    );

    test('type déduit du nom : PDF et photos acceptés, le reste refusé', () {
      expect(aiMimeType('Sujet Bac 2024.PDF'), 'application/pdf');
      expect(aiMimeType('photo.jpeg'), 'image/jpeg');
      expect(aiMimeType('IMG_0001.HEIC'), 'image/heic');
      expect(aiMimeType('exercice.docx'), isNull);
    });

    test('limite de nombre et de taille', () {
      expect(checkAiFile([], 'a.pdf', 1000), isNull);
      expect(checkAiFile([], 'a.docx', 10), contains('photo ou un PDF'));
      final four = [for (var i = 0; i < maxAiFiles; i++) file('p$i.jpg', 10)];
      expect(checkAiFile(four, 'b.jpg', 10), contains('au plus'));
      expect(
        checkAiFile([file('gros.pdf', maxAiBytes - 5)], 'b.jpg', 10),
        contains('trop lourds'),
      );
    });

    test('réponse de l\'IA du serveur : JSON pur lu comme le copier-coller', () {
      final r = parse('''
{"titre": "Limites", "chapitre": "Fonctions logarithmes", "difficulte": 1,
 "enonce": "Soit \$f(x)=\\ln x\$", "questions": [
  {"type": "vrai_faux", "enonce": "\$\\lim_{x\\to+\\infty} f(x) = +\\infty\$", "reponse": true, "points": 1, "corrige": "croissance"}
 ]}
''');
      expect(r.exercise.questions.single.answer.boolValue, isTrue);
      expect(r.suggestedChapter?.id, 4);
      expect(r.exercise.source, 'ia');
    });
  });
}
