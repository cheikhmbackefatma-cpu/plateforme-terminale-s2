import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/ui/auth/login_page.dart';
import 'package:plateforme_s2/ui/prof/credentials_sheet.dart';
import 'package:plateforme_s2/ui/widgets/marque.dart';

import 'faux_services.dart';

void main() {
  final f = Faux(prof: false);

  testWidgets('connexion : le nom est écrit sur trois lignes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: LoginPage(auth: f.services.session.auth)),
    );
    expect(find.byType(MarqueBacEnPoche), findsOneWidget);
    expect(find.text('Bac\nEn\nPoche', findRichText: true), findsOneWidget);
  });

  test('le message envoyé aux élèves porte le nouveau nom', () {
    const c = Credentials(
      fullName: 'Awa Diop',
      identifier: '771234567',
      password: 'abc',
    );
    expect(c.message, contains(appName));
    expect(credentialsListText([c]), contains(appName));
  });
}
