import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/core/identifiant.dart';

void main() {
  group('Identifiant.parse', () {
    test('e-mail mis en minuscules', () {
      final id = Identifiant.parse('  Awa.Ndiaye@Gmail.com ')!;
      expect(id.email, 'awa.ndiaye@gmail.com');
      expect(id.isPhone, isFalse);
    });

    test('numéro local à 9 chiffres', () {
      final id = Identifiant.parse('77 123 45 67', phoneDomain: 'd.test')!;
      expect(id.phone, '221771234567');
      expect(id.email, '221771234567@d.test');
    });

    test('formats internationaux', () {
      for (final raw in [
        '+221 77 123 45 67',
        '00221771234567',
        '221-77-123-45-67',
      ]) {
        expect(Identifiant.parse(raw)?.phone, '221771234567', reason: raw);
      }
    });

    test('saisies refusées', () {
      for (final raw in [
        '',
        'awa@',
        '33 123 45 67',
        '7712345',
        '+33612345678',
      ]) {
        expect(Identifiant.parse(raw), isNull, reason: raw);
      }
    });

    test('affichage du numéro', () {
      expect(Identifiant.formatPhone('221771234567'), '+221 77 123 45 67');
    });
  });
}
