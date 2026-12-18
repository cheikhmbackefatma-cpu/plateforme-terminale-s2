import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/core/import_eleves.dart';
import 'package:plateforme_s2/ui/prof/credentials_sheet.dart';

void main() {
  group('Liste d\'élèves collée par le prof', () {
    test('séparateurs ; tabulation et virgule', () {
      final lines = parseStudentLines(
        'Awa Ndiaye ; 77 123 45 67\n'
        'Moussa\tFall\tmoussa.fall@gmail.com\n'
        '\n'
        'Fatou Sow, +221 78 000 11 22',
      );
      expect(lines.length, 3);
      expect(lines.every((l) => l.ok), isTrue);
      expect(lines[1].fullName, 'Moussa Fall');
      expect(lines[1].identifier, 'moussa.fall@gmail.com');
    });

    test('erreurs signalées avec le numéro de ligne', () {
      final lines = parseStudentLines(
        'Awa ; 77 123 45 67\nSans identifiant\nBob ; 12\nAwa bis ; 771234567',
      );
      expect(lines[0].ok, isTrue);
      expect(lines[1].error, contains('téléphone'));
      expect(lines[2].error, contains('invalide'));
      expect(lines[3].error, contains('double'));
      expect(lines[3].lineNumber, 4);
    });
  });

  group('Envoi des identifiants', () {
    test('numéro : WhatsApp et SMS, pas d\'e-mail', () {
      const c = Credentials(
        fullName: 'Awa Ndiaye',
        identifier: '77 123 45 67',
        password: 'abcd2345',
      );
      expect(
        c.whatsappUri.toString(),
        startsWith('https://wa.me/221771234567?text='),
      );
      expect(c.smsUri.toString(), startsWith('sms:+221771234567?body='));
      expect(c.emailUri, isNull);
      expect(c.message, contains('+221 77 123 45 67'));
      expect(c.message, contains('abcd2345'));
    });

    test('Gmail : e-mail seulement', () {
      const c = Credentials(
        fullName: 'Moussa Fall',
        identifier: 'Moussa.Fall@gmail.com',
        password: 'abcd2345',
      );
      expect(c.whatsappUri, isNull);
      expect(
        c.emailUri.toString(),
        startsWith('mailto:moussa.fall@gmail.com?subject='),
      );
    });
  });
}
