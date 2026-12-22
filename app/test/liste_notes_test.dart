import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/data/evaluation_repository.dart';
import 'package:plateforme_s2/domain/liste_notes.dart';

AttemptRow copie(
  String id,
  String eleve, {
  double? note,
  int jour = 1,
  String papier = 'aucune',
}) => AttemptRow(
  id: id,
  evaluationId: 'e',
  studentId: eleve,
  studentName: 'Élève $eleve',
  submittedAt: DateTime(2027, 1, jour),
  note20: note,
  late: false,
  submitReason: 'eleve',
  incidents: const [],
  elapsedSeconds: 60,
  paperStatus: papier,
);

void main() {
  test('toute la classe, triée, sans copie ≠ zéro', () {
    final l = listeNotes(
      classe: {'1': 'Fatou', '2': 'Élise', '3': 'Awa', '4': 'Zoé', '5': 'Gora'},
      copies: [
        copie('a', '1', note: 8),
        copie('b', '1', note: 12.5, jour: 2),
        copie('c', '3', note: 0),
        copie('d', '4', papier: 'recue'),
        copie('e', '5', note: 9),
        copie('f', '9', note: 7),
      ],
      renvoyees: {'e'},
    );
    expect(l, [
      (name: 'Awa', note: 0.0, remark: ''),
      // Retiré de la classe après avoir rendu sa copie.
      (name: 'Élève 9', note: 7.0, remark: ''),
      (name: 'Élise', note: null, remark: 'Pas de copie'),
      (name: 'Fatou', note: 12.5, remark: ''),
      (name: 'Gora', note: null, remark: 'Copie renvoyée à l\'élève'),
      (name: 'Zoé', note: null, remark: 'À corriger'),
    ]);
  });

  testWidgets('feuille de notes sur plusieurs pages', (tester) async {
    final pdf = await tester.runAsync(
      () async => buildNotesPdf(
        [
          for (var i = 0; i < 40; i++)
            (
              name: 'Élève Exemple ${i + 1}',
              note: i % 9 == 4 ? null : (i % 21).toDouble(),
              remark: i % 9 == 4 ? 'Pas de copie' : '',
            ),
        ],
        enTete: (
          etablissement: 'Lycée Exemple',
          professeur: 'M. Diop',
          classe: 'Terminale S2 A',
          annee: '2026-2027',
          titre: 'Devoir n°3 – Suites',
          date: DateTime(2027, 1, 15),
          dureeMinutes: 90,
        ),
        logo: Uint8List.sublistView(
          await rootBundle.load('assets/marque/logo.png'),
        ),
        regular: await rootBundle.load('assets/pdf/Roboto-Regular.ttf'),
        bold: await rootBundle.load('assets/pdf/Roboto-Bold.ttf'),
      ),
    );
    expect(String.fromCharCodes(pdf!.take(5)), '%PDF-');
    final out = Platform.environment['NOTES_PDF'];
    if (out != null) File(out).writeAsBytesSync(pdf);
  });
}
