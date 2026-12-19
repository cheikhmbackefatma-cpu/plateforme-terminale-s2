import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/models.dart';
import 'package:plateforme_s2/core/import_eleves.dart';
import 'package:plateforme_s2/ui/prof/credentials_sheet.dart';
import 'package:plateforme_s2/ui/prof/student_dialogs.dart';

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

  group('Nouveaux mots de passe pour des élèves existants', () {
    test('identifiant enregistré (221…) relu correctement', () {
      const s = StudentRow(
        id: 'u1',
        fullName: 'Awa Ndiaye',
        phone: '221771234567',
      );
      final c = Credentials(
        fullName: s.fullName,
        identifier: s.loginLabel,
        password: 'abcd2345',
      );
      expect(c.displayIdentifier, '+221 77 123 45 67');
      expect(
        c.whatsappUri.toString(),
        startsWith('https://wa.me/221771234567'),
      );
    });

    test('liste complète à copier ou envoyer', () {
      final text = credentialsListText(const [
        Credentials(
          fullName: 'Awa Ndiaye',
          identifier: '771234567',
          password: 'abcd2345',
        ),
        Credentials(
          fullName: 'Moussa Fall',
          identifier: 'moussa@gmail.com',
          password: 'zzzz2345',
        ),
      ]);
      expect(text, contains('Awa Ndiaye : +221 77 123 45 67 / abcd2345'));
      expect(text, contains('Moussa Fall : moussa@gmail.com / zzzz2345'));
    });

    testWidgets('choix des élèves sans classe : tous cochés, décochables', (
      tester,
    ) async {
      const students = [
        StudentRow(id: 'a', fullName: 'Awa Ndiaye', phone: '221771234567'),
        StudentRow(id: 'b', fullName: 'Moussa Fall', email: 'moussa@gmail.com'),
      ];
      List<StudentRow>? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  picked = await askStudentsToAdd(context, students),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('Remettre 2 élève(s)'), findsOneWidget);
      await tester.tap(find.text('Moussa Fall'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remettre 1 élève(s)'));
      await tester.pumpAndSettle();
      expect(picked!.map((s) => s.id), ['a']);
    });
  });
}
