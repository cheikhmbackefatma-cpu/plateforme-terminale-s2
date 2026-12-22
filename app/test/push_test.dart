import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:plateforme_s2/core/erreurs.dart';
import 'package:plateforme_s2/platform/push.dart';
import 'package:plateforme_s2/ui/widgets/push_test.dart';

void main() {
  test('abonnements : ajoute les nouvelles classes, retire les anciennes', () {
    final c = topicChanges(
      {classTopic('a'), classTopic('b')},
      {classTopic('b'), classTopic('c')},
    );
    expect(c.add, {'classe_c'});
    expect(c.remove, {'classe_a'});
  });

  test('déconnexion : tout est retiré', () {
    final c = topicChanges({classTopic('a')}, {});
    expect(c.add, isEmpty);
    expect(c.remove, {'classe_a'});
  });

  test('sans configuration Firebase, pas de notifications', () {
    expect(PushService.supported, isFalse);
  });

  test('état montré à l\'élève', () {
    expect(pushStatusText(denied: true, classes: 1), startsWith('Refusées'));
    expect(pushStatusText(denied: false, classes: 0), startsWith('Aucune classe'));
    expect(pushStatusText(denied: false, classes: 1), 'Activées pour votre classe');
  });

  test('sans projet Firebase connu, pas de faux avertissement', () {
    expect(wrongFirebaseProject({'sent': true, 'project_id': 'autre'}), isNull);
    expect(wrongFirebaseProject({'sent': true}), isNull);
  });

  test('raison d\'échec lisible pour le prof', () {
    expect(
      notifyErrorMessage(const FunctionException(status: 404)),
      contains('pas en ligne'),
    );
    expect(
      notifyErrorMessage(
        const FunctionException(status: 502, details: {'error': 'FCM : 403'}),
      ),
      'FCM : 403',
    );
  });

  test('essai : ancienne fonction notify-class détectée', () {
    expect(testResponseProblem({'sent': true}), contains('pas à jour'));
    expect(testResponseProblem({'sent': true, 'test': true}), isNull);
    expect(
      testCallErrorMessage(
        const FunctionException(status: 403, details: {'error': 'Réservé au prof'}),
      ),
      contains('pas à jour'),
    );
    expect(testTopic('u1'), 'essai_u1');
  });
}
