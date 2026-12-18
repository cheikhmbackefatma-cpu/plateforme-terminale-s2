import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/domain/attempt.dart';
import 'package:plateforme_s2/domain/evaluation_package.dart';
import 'package:plateforme_s2/domain/exercise.dart';

EvaluationPackage samplePackage() => EvaluationPackage(
  evaluationId: 'ev1',
  title: 'Devoir 1',
  durationMinutes: 30,
  closesAt: DateTime.utc(2027, 1, 10),
  shuffle: true,
  networkRule: 'soumettre',
  images: {'img.png': 'AAAA'},
  exercises: [
    Exercise(
      id: 'e1',
      chapterId: 4,
      title: 'Log',
      statement: r'Soit $f(x)=\ln x$',
      questions: [
        Question(
          id: 'q1',
          type: QuestionType.qcm,
          prompt: 'ln 1',
          choices: [
            Choice(id: 'a', text: '0'),
            Choice(id: 'b', text: '1'),
          ],
          answer: AnswerKey(choices: {'a'}),
          explanation: 'SECRET-CORRIGE',
        ),
        Question(
          id: 'q2',
          type: QuestionType.numerique,
          prompt: 'ln e',
          answer: AnswerKey(number: 1),
        ),
      ],
    ),
    Exercise(
      id: 'e2',
      chapterId: 5,
      title: 'Exp',
      questions: [
        Question(id: 'q3', type: QuestionType.vraiFaux, prompt: 'exp > 0'),
      ],
    ),
  ],
);

void main() {
  test('paquet : ne contient ni bonnes réponses ni corrigés', () {
    final json = samplePackage().toJson().toString();
    expect(json, isNot(contains('SECRET-CORRIGE')));
    expect(json, isNot(contains('answer')));
  });

  test(
    'chiffrement : la bonne clé ouvre le paquet, saisie tolérante',
    () async {
      final env = await encryptPackage(samplePackage(), 'K7M3PX9A');
      expect(env, isNot(contains('ln 1')));
      final p = await decryptPackage(env, ' k7m3 px9a ');
      expect(p.title, 'Devoir 1');
      expect(p.questions.map((q) => q.id), ['q1', 'q2', 'q3']);
      expect(p.questions.first.choices.length, 2);
      expect(p.questions.first.answer.choices, isEmpty);
      expect(p.images['img.png'], 'AAAA');
    },
  );

  test('chiffrement : une mauvaise clé est refusée', () async {
    final env = await encryptPackage(samplePackage(), 'K7M3PX9A');
    expect(decryptPackage(env, 'K7M3PX9B'), throwsA(isA<WrongAccessCode>()));
  });

  test('clé générée : 8 caractères non ambigus', () {
    final c = generateAccessCode();
    expect(c.length, 8);
    expect(RegExp(r'[01IOL]').hasMatch(c), isFalse);
  });

  test('chrono : le plus grand temps écoulé compte (changement d\'heure)', () {
    final start = DateTime.utc(2027, 1, 1, 10);
    final a = LocalAttempt(
      id: 'a',
      evaluationId: 'ev1',
      startedAt: start,
      durationMinutes: 30,
      questionOrder: const [],
    );
    expect(a.remainingSeconds(start.add(const Duration(minutes: 10))), 1200);
    // L'élève recule l'horloge du téléphone : le chronomètre de l'app fait foi.
    a.elapsedSeconds = 900;
    expect(a.remainingSeconds(start.add(const Duration(minutes: 1))), 900);
    expect(a.remainingSeconds(start.add(const Duration(hours: 2))), 0);
  });

  test('copie : aller-retour JSON avec QCM (ensembles)', () {
    final a = LocalAttempt(
      id: 'a',
      evaluationId: 'ev1',
      startedAt: DateTime.utc(2027),
      durationMinutes: 30,
      questionOrder: const ['q1', 'q2'],
      responses: {
        'q1': {'b', 'a'},
        'q2': '2,5',
        'q3': true,
        'q4': null,
      },
      incidents: [Incident('reseau', DateTime.utc(2027), seconds: 12)],
    );
    expect(a.toSubmission()['responses'], {
      'q1': ['a', 'b'],
      'q2': '2,5',
      'q3': true,
    });
    final b = LocalAttempt.fromJson(a.toJson());
    expect(b.responses['q1'], {'a', 'b'});
    expect(b.incidents.single.seconds, 12);
    expect(b.status, AttemptStatus.enCours);
  });

  test('ordre : mélangé mais stable, questions d\'un énoncé groupées', () {
    final ex = samplePackage().exercises;
    final o1 = buildQuestionOrder(ex, shuffle: true, seed: 'copie-1');
    final o2 = buildQuestionOrder(ex, shuffle: true, seed: 'copie-1');
    expect(o1, o2);
    expect(o1.toSet(), {'q1', 'q2', 'q3'});
    final i1 = o1.indexOf('q1'), i2 = o1.indexOf('q2');
    expect((i1 - i2).abs(), 1);
    expect(buildQuestionOrder(ex, shuffle: false, seed: 'x'), [
      'q1',
      'q2',
      'q3',
    ]);
  });
}
