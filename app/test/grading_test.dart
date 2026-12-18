import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/domain/exercise.dart';
import 'package:plateforme_s2/domain/grading.dart';

void main() {
  test('QCM : toutes les bonnes cases et seulement elles', () {
    final q = Question(
      type: QuestionType.qcm,
      points: 2,
      choices: [
        Choice(id: 'a'),
        Choice(id: 'b'),
        Choice(id: 'c'),
      ],
      answer: AnswerKey(choices: {'a', 'c'}),
    );
    expect(gradeQuestion(q, {'a', 'c'}), 2);
    expect(gradeQuestion(q, {'a'}), 0);
    expect(gradeQuestion(q, {'a', 'b', 'c'}), 0);
    expect(gradeQuestion(q, null), 0);
  });

  test('vrai / faux', () {
    final q = Question(
      type: QuestionType.vraiFaux,
      answer: AnswerKey(boolValue: false),
    );
    expect(isCorrect(q, false), isTrue);
    expect(isCorrect(q, true), isFalse);
  });

  test('numérique : virgule, fraction, tolérance', () {
    final q = Question(
      type: QuestionType.numerique,
      answer: AnswerKey(number: 2.5, tolerance: 0.01),
    );
    for (final ok in ['2,5', '2.5', ' 5/2 ', '2,505']) {
      expect(isCorrect(q, ok), isTrue, reason: ok);
    }
    for (final ko in ['2,52', 'deux', '', '5/0']) {
      expect(isCorrect(q, ko), isFalse, reason: ko);
    }
    final exact = Question(
      type: QuestionType.numerique,
      answer: AnswerKey(number: 0.3),
    );
    expect(isCorrect(exact, '0,3'), isTrue);
  });

  test('réponse courte normalisée', () {
    final q = Question(
      type: QuestionType.courte,
      answer: AnswerKey(accepted: [r'$\ln 2$', 'ln(2)']),
    );
    expect(isCorrect(q, 'LN 2'), isTrue);
    expect(isCorrect(q, r'\ln2'), isTrue);
    expect(isCorrect(q, 'ln 3'), isFalse);
    expect(isCorrect(q, 'ln(2).'), isTrue);
    expect(isCorrect(q, ''), isFalse);
  });

  test('fractions et racines écrites en LaTeX ou au clavier', () {
    expect(normalizeShortAnswer(r'\frac{1}{x}'), normalizeShortAnswer('1/x'));
    expect(
      normalizeShortAnswer(r'$\sqrt{3}$'),
      normalizeShortAnswer('sqrt(3)'),
    );
    expect(
      normalizeShortAnswer('(x+1)^2'),
      isNot(normalizeShortAnswer('x+1^2')),
    );
  });

  test('note sur 20 arrondie au quart de point', () {
    expect(noteSur20(7, 9), 15.5);
    expect(noteSur20(0, 0), 0);
  });
}
