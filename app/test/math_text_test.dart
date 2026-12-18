import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/ui/widgets/math_text.dart';

void main() {
  test('découpage texte / formules', () {
    final s = splitMath(r'Soit $f(x)=\ln x$ et $$\int_0^1 f$$ fin');
    expect(s.map((e) => e.isMath), [false, true, false, true, false]);
    expect(s[1].text, r'f(x)=\ln x');
    expect(s[3].display, isTrue);
  });

  test('montant en francs sans formule', () {
    expect(splitMath('Prix : 500 F').single.isMath, isFalse);
  });

  testWidgets('formule invalide affichée sans planter', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: MathText(r'Ok $\frac{1}{$ et $x^2$')),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
