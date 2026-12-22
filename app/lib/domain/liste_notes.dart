import 'dart:math';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/evaluation_repository.dart';

/// Ligne de la liste des notes. Sans note, [remark] dit pourquoi : un élève
/// sans copie n'est jamais noté 0.
typedef LigneNote = ({String name, double? note, String remark});

/// Clé de tri alphabétique : « Élise » se range avec les E.
String cleAlphabetique(String s) {
  const de = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿ';
  const a = 'aaaaaaceeeeiiiinooooouuuuyy';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : a[i]);
  }
  return b.toString();
}

/// Toute la classe par ordre alphabétique, avec la dernière copie de chacun.
/// Un élève retiré de la classe depuis garde sa ligne s'il a rendu une copie.
List<LigneNote> listeNotes({
  required Map<String, String> classe,
  required List<AttemptRow> copies,
  required Set<String> renvoyees,
}) {
  final derniere = <String, AttemptRow>{};
  for (final r in copies) {
    final prev = derniere[r.studentId];
    if (prev == null || r.submittedAt.isAfter(prev.submittedAt)) {
      derniere[r.studentId] = r;
    }
  }
  final noms = {
    for (final r in derniere.values) r.studentId: r.studentName,
    ...classe,
  };
  LigneNote ligne(String id, String name) {
    final r = derniere[id];
    if (r == null) return (name: name, note: null, remark: 'Pas de copie');
    if (renvoyees.contains(r.id)) {
      return (name: name, note: null, remark: 'Copie renvoyée à l\'élève');
    }
    if (r.note20 != null) return (name: name, note: r.note20, remark: '');
    return (
      name: name,
      note: null,
      remark: r.paperStatus == 'attendue'
          ? 'Copie papier non reçue'
          : 'À corriger',
    );
  }

  return [
    for (final e in noms.entries) ligne(e.key, e.value),
  ]..sort((a, b) => cleAlphabetique(a.name).compareTo(cleAlphabetique(b.name)));
}

/// Ce qui figure en tête de la feuille. Une valeur vide n'est pas imprimée :
/// rien n'est inventé.
typedef EnTeteNotes = ({
  String etablissement,
  String professeur,
  String classe,
  String annee,
  String titre,
  DateTime date,
  int dureeMinutes,
});

/// Feuille de notes A4, lisible aussi en noir et blanc. Les titres du tableau
/// sont répétés sur chaque page.
Future<Uint8List> buildNotesPdf(
  List<LigneNote> lignes, {
  required EnTeteNotes enTete,
  required Uint8List logo,
  required ByteData regular,
  required ByteData bold,
}) {
  const bleu = PdfColor.fromInt(0xFF3557A7);
  const encre = PdfColor.fromInt(0xFF1F2638);
  const gris = PdfColor.fromInt(0xFF5A6275);
  const fond = PdfColor.fromInt(0xFFF2F4F8);
  const trait = pw.BorderSide(color: PdfColor.fromInt(0xFFC9D0E0), width: 0.6);
  final gras = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  final doc = pw.Document(
    title: 'Feuille de notes : ${enTete.titre}',
    author: enTete.professeur.isEmpty ? null : enTete.professeur,
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(regular),
      bold: pw.Font.ttf(bold),
    ),
  );
  String two(int n) => n.toString().padLeft(2, '0');
  String deux(double n) => n.toStringAsFixed(2).replaceAll('.', ',');
  final d = enTete.date;
  final notes = [for (final l in lignes) ?l.note];
  String stat(double Function() f) => notes.isEmpty ? '—' : deux(f());

  pw.Widget info(String label, String value) => pw.Expanded(
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 8.5, color: gris)),
        pw.SizedBox(height: 2),
        pw.Text(value, style: gras.copyWith(fontSize: 11, color: encre)),
      ],
    ),
  );
  final infos = [
    if (enTete.classe.isNotEmpty) info('Classe', enTete.classe),
    info('Date', '${two(d.day)}/${two(d.month)}/${d.year}'),
    info('Durée', dureeEpreuve(enTete.dureeMinutes)),
    if (enTete.annee.isNotEmpty) info('Année scolaire', enTete.annee),
    if (enTete.professeur.isNotEmpty) info('Professeur', enTete.professeur),
  ];

  pw.Widget chiffre(String label, String value) => pw.Expanded(
    child: pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: const pw.BoxDecoration(
        color: fond,
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(5)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: gris)),
          pw.SizedBox(height: 2),
          pw.Text(value, style: gras.copyWith(fontSize: 14, color: encre)),
        ],
      ),
    ),
  );
  final reussite = notes.where((n) => n >= 10).length;
  final chiffres = [
    chiffre('Effectif', '${lignes.length}'),
    chiffre('Élèves notés', '${notes.length}'),
    chiffre(
      'Moyenne',
      stat(() => notes.reduce((a, b) => a + b) / notes.length),
    ),
    chiffre('Plus haute note', stat(() => notes.reduce(max))),
    chiffre('Plus basse note', stat(() => notes.reduce(min))),
    chiffre('10 et plus', '$reussite'),
  ];

  pw.Widget cell(
    String t, {
    pw.TextStyle? style,
    pw.TextAlign align = pw.TextAlign.left,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 4.6),
    child: pw.Text(
      t,
      textAlign: align,
      style: const pw.TextStyle(fontSize: 10.5, color: encre).merge(style),
    ),
  );
  final titreColonne = gras.copyWith(color: PdfColors.white, fontSize: 10);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(42, 36, 42, 30),
      header: (c) => c.pageNumber == 1
          ? pw.SizedBox()
          : pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 10),
              child: pw.Text(
                [
                  enTete.titre,
                  if (enTete.classe.isNotEmpty) enTete.classe,
                ].join(' · '),
                style: const pw.TextStyle(fontSize: 10, color: gris),
              ),
            ),
      footer: (c) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 10),
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: const pw.BoxDecoration(border: pw.Border(top: trait)),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Document produit avec BacEnPoche',
              style: const pw.TextStyle(fontSize: 8.5, color: gris),
            ),
            pw.Text(
              'Page ${c.pageNumber} sur ${c.pagesCount}',
              style: const pw.TextStyle(fontSize: 8.5, color: gris),
            ),
          ],
        ),
      ),
      build: (_) => [
        pw.Row(
          children: [
            pw.Image(pw.MemoryImage(logo), width: 46, height: 46),
            pw.SizedBox(width: 14),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (enTete.etablissement.isNotEmpty)
                    pw.Text(
                      enTete.etablissement,
                      style: gras.copyWith(fontSize: 11, color: encre),
                    ),
                  pw.Text(
                    'Feuille de notes',
                    style: gras.copyWith(fontSize: 21, color: bleu),
                  ),
                  pw.Text(
                    enTete.titre,
                    style: const pw.TextStyle(fontSize: 13, color: encre),
                  ),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 12),
        pw.Container(height: 1.6, color: bleu),
        pw.SizedBox(height: 11),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: infos,
        ),
        pw.SizedBox(height: 13),
        pw.Row(
          children: [
            for (final (i, c) in chiffres.indexed) ...[
              if (i > 0) pw.SizedBox(width: 7),
              c,
            ],
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Table(
          border: const pw.TableBorder(
            top: trait,
            bottom: trait,
            left: trait,
            right: trait,
            horizontalInside: trait,
          ),
          columnWidths: const {
            0: pw.FixedColumnWidth(38),
            1: pw.FlexColumnWidth(5),
            2: pw.FixedColumnWidth(78),
            3: pw.FlexColumnWidth(4),
          },
          children: [
            pw.TableRow(
              repeat: true,
              decoration: const pw.BoxDecoration(color: bleu),
              children: [
                cell('N°', style: titreColonne, align: pw.TextAlign.right),
                cell('Nom de l\'élève', style: titreColonne),
                cell(
                  'Note / 20',
                  style: titreColonne,
                  align: pw.TextAlign.right,
                ),
                cell('Observation', style: titreColonne),
              ],
            ),
            for (final (i, l) in lignes.indexed)
              pw.TableRow(
                decoration: i.isOdd
                    ? const pw.BoxDecoration(color: fond)
                    : null,
                children: [
                  cell(
                    '${i + 1}',
                    style: const pw.TextStyle(color: gris),
                    align: pw.TextAlign.right,
                  ),
                  cell(l.name),
                  cell(
                    l.note == null ? '—' : deux(l.note!),
                    style: gras,
                    align: pw.TextAlign.right,
                  ),
                  cell(l.remark, style: const pw.TextStyle(color: gris)),
                ],
              ),
          ],
        ),
        // D'un seul tenant : jamais coupé entre deux pages.
        pw.Container(
          height: 92,
          padding: const pw.EdgeInsets.only(top: 18),
          alignment: pw.Alignment.topRight,
          child: pw.SizedBox(
            width: 210,
            child: pw.Text(
              'Date et signature du professeur',
              style: gras.copyWith(fontSize: 10.5, color: encre),
            ),
          ),
        ),
      ],
    ),
  );
  return doc.save();
}

/// « 45 min », « 1 h », « 2 h 30 ».
String dureeEpreuve(int minutes) => minutes < 60
    ? '$minutes min'
    : minutes % 60 == 0
    ? '${minutes ~/ 60} h'
    : '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
