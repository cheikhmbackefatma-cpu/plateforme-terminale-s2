import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/data/evaluation_repository.dart';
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

  test('incidents résumés par genre, sans la marque Safari ni le renvoi', () {
    Incident i(String type, [int seconds = 0]) =>
        Incident(type, t0, seconds: seconds);
    expect(
      incidentSummary([
        i('web'),
        i('verrouillage'),
        i('sortie', 42),
        i('sortie', 783),
        i('reseau'),
        i('reseau'),
        i('rouverte', 1500),
      ]),
      [
        '2 sorties (14 min)',
        'Internet réactivé 2 fois',
        'Verrouillage désactivé',
      ],
    );
    expect(incidentSummary([i('web')]), isEmpty);
    expect(dureeLisible(3900), '1 h 05');
  });

  test('temps passé : la veille du téléphone compte', () {
    AttemptRow copie({DateTime? start, List<Incident> incidents = const []}) =>
        AttemptRow(
          id: 'a',
          evaluationId: 'e',
          studentId: 's',
          studentName: 'Élève',
          submittedAt: t0.add(const Duration(minutes: 40)),
          note20: 10,
          late: false,
          submitReason: 'eleve',
          incidents: incidents,
          elapsedSeconds: 90,
          startedAt: start,
        );
    // Le chronomètre de l'app ne voit que 90 s ; l'élève a eu 40 min.
    expect(copie(start: t0).workedSeconds(60), 40 * 60);
    expect(copie(start: t0).workedSeconds(30), 30 * 60);
    expect(copie().workedSeconds(60), 90);
    // Copie renvoyée : le temps entre les deux séances ne compte pas.
    final reprise = Incident('rouverte', t0.add(const Duration(minutes: 35)));
    expect(
      copie(
        start: t0.subtract(const Duration(days: 1)),
        incidents: [reprise],
      ).workedSeconds(60),
      5 * 60,
    );
  });
}
