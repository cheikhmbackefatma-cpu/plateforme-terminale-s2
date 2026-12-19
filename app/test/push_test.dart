import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/platform/push.dart';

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
}
