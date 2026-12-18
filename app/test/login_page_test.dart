import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/ui/prof/student_dialogs.dart';
import 'package:plateforme_s2/ui/widgets/common.dart';

void main() {
  test('mot de passe provisoire : 8 caractères non ambigus', () {
    final p = generateTemporaryPassword();
    expect(p.length, 8);
    expect(RegExp(r'[01ilo]').hasMatch(p), isFalse);
    expect(validatePassword(p), isNull);
  });

  testWidgets('NarrowPage affiche son contenu', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NarrowPage(child: Text('ok'))),
      ),
    );
    expect(find.text('ok'), findsOneWidget);
  });
}
