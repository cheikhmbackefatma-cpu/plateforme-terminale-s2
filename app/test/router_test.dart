import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/router.dart';

String? r(
  String loc, {
  bool signedIn = true,
  bool loading = false,
  bool recovering = false,
  bool? isProf,
  bool pagesReady = true,
}) => redirectFor(
  location: loc,
  signedIn: signedIn,
  loading: loading,
  recovering: recovering,
  isProf: isProf,
  pagesReady: pagesReady,
);

void main() {
  test('non connecté : vers la connexion, pages publiques autorisées', () {
    expect(r('/prof', signedIn: false), '/connexion');
    expect(r('/mot-de-passe-oublie', signedIn: false), isNull);
    expect(r('/inscription', signedIn: false), '/connexion');
  });

  test('un élève ne peut pas ouvrir l\'espace prof', () {
    expect(r('/prof/eleves', isProf: false), '/eleve');
    expect(r('/eleve', isProf: false), isNull);
  });

  test('le prof va sur son espace', () {
    expect(r('/connexion', isProf: true), '/prof');
    expect(r('/prof/classe/abc', isProf: true), isNull);
  });

  test('pages pas encore chargées : on attend, sauf pour la connexion', () {
    expect(r('/connexion', signedIn: false, pagesReady: false), isNull);
    expect(r('/prof', isProf: true, pagesReady: false), '/chargement');
    expect(r('/chargement', isProf: true, pagesReady: false), isNull);
    expect(r('/chargement', isProf: true), '/prof');
  });

  test('profil en chargement et récupération de mot de passe', () {
    expect(r('/eleve', loading: true), '/chargement');
    expect(
      r('/eleve', recovering: true, isProf: false),
      '/nouveau-mot-de-passe',
    );
  });
}
