import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/domain/attempt.dart';
import 'package:plateforme_s2/domain/exam_guard.dart';

LocalAttempt attempt() => LocalAttempt(
  id: 'a',
  evaluationId: 'e',
  startedAt: DateTime.utc(2027),
  durationMinutes: 60,
  questionOrder: const [],
);

void main() {
  final t0 = DateTime.utc(2027, 1, 1, 10);

  test('signaler : durée de la connexion enregistrée', () {
    final g = ExamGuard(rule: 'signaler', attempt: attempt());
    expect(g.networkChanged(online: true, now: t0), GuardAction.warn);
    expect(
      g.networkChanged(online: false, now: t0.add(const Duration(seconds: 42))),
      GuardAction.none,
    );
    expect(g.attempt.incidents.single.seconds, 42);
    expect(
      incidentLabel(g.attempt.incidents.single),
      'Internet réactivé pendant 42 s',
    );
  });

  test('suspendre puis reprendre', () {
    final g = ExamGuard(rule: 'suspendre', attempt: attempt());
    expect(g.networkChanged(online: true, now: t0), GuardAction.suspend);
    expect(g.suspended, isTrue);
    expect(g.networkChanged(online: true, now: t0), GuardAction.none);
    expect(
      g.networkChanged(online: false, now: t0.add(const Duration(seconds: 5))),
      GuardAction.resume,
    );
    expect(g.suspended, isFalse);
  });

  test(
    'sortie de l\'application : durée notée, copie rendue selon la règle',
    () {
      final g = ExamGuard(rule: 'soumettre', attempt: attempt());
      g.left(t0);
      g.left(t0.add(const Duration(seconds: 3))); // reste la première sortie
      expect(
        g.returned(t0.add(const Duration(seconds: 20))),
        GuardAction.submit,
      );
      expect(g.attempt.incidents.single.type, 'sortie');
      expect(g.attempt.incidents.single.seconds, 20);
      expect(
        ExamGuard(rule: 'signaler', attempt: attempt()).returned(t0),
        GuardAction.none,
      );
    },
  );

  test(
    'verrouillage perdu signalé une seule fois, incident ouvert clos au rendu',
    () {
      final g = ExamGuard(rule: 'signaler', attempt: attempt());
      expect(g.lockLost(t0), GuardAction.warn);
      expect(g.lockLost(t0), GuardAction.none);
      g.networkChanged(online: true, now: t0);
      g.close(t0.add(const Duration(seconds: 9)));
      expect(g.attempt.incidents.map((i) => i.type), [
        'verrouillage',
        'reseau',
      ]);
      expect(g.attempt.incidents.last.seconds, 9);
    },
  );
}
