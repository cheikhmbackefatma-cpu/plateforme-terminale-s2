import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/models.dart';
import 'package:plateforme_s2/domain/connexion.dart';
import 'package:plateforme_s2/ui/prof/connexion_eleve.dart';

void main() {
  final now = DateTime(2026, 12, 20, 15, 0);

  StudentRow eleve({
    String nom = 'Awa Ndiaye',
    DateTime? vu,
    String? appareil,
    bool mdp = false,
    int copies = 0,
    DateTime? copie,
  }) => StudentRow(
    id: nom,
    fullName: nom,
    lastSeenAt: vu,
    lastPlatform: appareil,
    mustChangePassword: mdp,
    pendingCopies: copies,
    lastCopyAt: copie,
  );

  group('Connexion des élèves', () {
    test('lecture des colonnes du serveur', () {
      final s = StudentRow.fromJson({
        'id': 'x',
        'full_name': 'Awa',
        'must_change_password': true,
        'last_seen_at': '2026-12-20T10:00:00+00:00',
        'last_platform': 'android',
        'pending_copies': 2,
        'last_copy_at': null,
      });
      expect(s.mustChangePassword, isTrue);
      expect(s.lastSeenAt!.toUtc(), DateTime.utc(2026, 12, 20, 10));
      expect(s.pendingCopies, 2);
      expect(s.lastCopyAt, isNull);
    });

    test('serveur pas encore mis à jour : pas d\'erreur', () {
      final s = StudentRow.fromJson({'id': 'x', 'full_name': 'Awa'});
      expect(s.lastSeenAt, isNull);
      expect(s.pendingCopies, 0);
      expect(libelleConnexion(s, now), 'Jamais connecté');
    });

    test('états et libellés', () {
      expect(
        libelleConnexion(
          eleve(
            vu: now.subtract(const Duration(minutes: 3)),
            appareil: 'android',
          ),
          now,
        ),
        'En ligne · Android',
      );
      expect(
        libelleConnexion(
          eleve(vu: now.subtract(const Duration(minutes: 20))),
          now,
        ),
        'Vu il y a 20 min',
      );
      expect(
        libelleConnexion(
          eleve(vu: DateTime(2026, 12, 20, 8, 5), appareil: 'iphone-web'),
          now,
        ),
        'Vu aujourd\'hui à 08:05 · iPhone (Safari)',
      );
      expect(quand(DateTime(2026, 12, 19, 22, 30), now), 'hier à 22:30');
      expect(quand(DateTime(2026, 12, 16, 9, 0), now), 'il y a 4 jours');
      expect(quand(DateTime(2026, 11, 2, 9, 0), now), 'le 02/11/2026');
      expect(
        etatConnexion(eleve(vu: DateTime(2026, 11, 2)), now),
        EtatConnexion.ancien,
      );
    });

    test('filtres', () {
      final liste = [
        eleve(nom: 'A', vu: now.subtract(const Duration(minutes: 1))),
        eleve(nom: 'B', vu: DateTime(2026, 12, 20, 7), mdp: true),
        eleve(nom: 'C', copies: 1, vu: DateTime(2026, 12, 1)),
        eleve(nom: 'D', mdp: true),
      ];
      List<String> noms(FiltreConnexion f) => [
        for (final s in liste)
          if (correspond(s, f, now)) s.fullName,
      ];
      expect(noms(FiltreConnexion.enLigne), ['A']);
      expect(noms(FiltreConnexion.aujourdhui), ['A', 'B']);
      expect(noms(FiltreConnexion.jamais), ['D']);
      expect(noms(FiltreConnexion.motDePasse), ['B', 'D']);
      expect(noms(FiltreConnexion.copies), ['C']);
    });

    testWidgets('le prof voit l\'état, le mot de passe et les copies', (
      tester,
    ) async {
      final s = eleve(
        vu: now.subtract(const Duration(minutes: 2)),
        appareil: 'windows',
        mdp: true,
        copies: 2,
        copie: DateTime(2026, 12, 19, 10, 15),
      );
      var filtre = FiltreConnexion.tous;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ResumeConnexion(
                  students: [
                    s,
                    eleve(nom: 'Moussa'),
                  ],
                  now: now,
                  filtre: filtre,
                  onFiltre: (f) => filtre = f,
                ),
                DetailsConnexion(student: s, now: now, premiereLigne: 'TS2 A'),
              ],
            ),
          ),
        ),
      );
      expect(find.text('En ligne · Windows'), findsOneWidget);
      expect(
        find.text('Mot de passe provisoire pas encore changé'),
        findsOneWidget,
      );
      expect(
        find.text('2 copies terminées pas encore envoyées'),
        findsOneWidget,
      );
      expect(find.text('Dernière copie reçue hier à 10:15'), findsOneWidget);
      expect(find.text('Jamais connectés (1)'), findsOneWidget);
      await tester.tap(find.text('En ligne (1)'));
      expect(filtre, FiltreConnexion.enLigne);
    });
  });
}
