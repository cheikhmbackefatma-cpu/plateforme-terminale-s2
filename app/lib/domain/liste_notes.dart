import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/evaluation_repository.dart';
import 'paper.dart';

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

/// Liste des notes au format A4, en noir sur blanc pour l'imprimante. Les
/// titres du tableau sont répétés sur chaque page.
Future<Uint8List> buildNotesPdf(
  List<LigneNote> lignes, {
  required String titre,
  required String classe,
  required DateTime date,
  required ByteData regular,
  required ByteData bold,
}) {
  final doc = pw.Document(
    title: 'Notes : $titre',
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(regular),
      bold: pw.Font.ttf(bold),
    ),
  );
  String two(int n) => n.toString().padLeft(2, '0');
  final notes = [for (final l in lignes) ?l.note];
  final moyenne = notes.isEmpty
      ? '—'
      : '${(notes.reduce((a, b) => a + b) / notes.length).toStringAsFixed(2).replaceAll('.', ',')} / 20';
  const gris = PdfColor.fromInt(0xFF555555);
  const trait = pw.BorderSide(color: PdfColor.fromInt(0xFFBBBBBB), width: 0.6);
  final gras = pw.TextStyle(fontWeight: pw.FontWeight.bold);

  pw.Widget cell(String t, {pw.TextStyle? style, bool center = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: pw.Text(
          t,
          style: style,
          textAlign: center ? pw.TextAlign.center : pw.TextAlign.left,
        ),
      );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(42, 40, 42, 34),
      footer: (c) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 10),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'BacEnPoche',
              style: const pw.TextStyle(fontSize: 9, color: gris),
            ),
            pw.Text(
              'Page ${c.pageNumber} sur ${c.pagesCount}',
              style: const pw.TextStyle(fontSize: 9, color: gris),
            ),
          ],
        ),
      ),
      build: (_) => [
        pw.Text(
          titre,
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          [
            if (classe.isNotEmpty) classe,
            'Évaluation du ${two(date.day)}/${two(date.month)}/${date.year}',
          ].join(' · '),
          style: const pw.TextStyle(fontSize: 12, color: gris),
        ),
        pw.SizedBox(height: 10),
        pw.Text(
          'Moyenne : $moyenne     Élèves notés : ${notes.length} sur ${lignes.length}',
          style: gras,
        ),
        pw.SizedBox(height: 12),
        pw.Table(
          border: const pw.TableBorder(
            top: trait,
            bottom: trait,
            left: trait,
            right: trait,
            horizontalInside: trait,
            verticalInside: trait,
          ),
          columnWidths: const {
            0: pw.FixedColumnWidth(36),
            1: pw.FlexColumnWidth(5),
            2: pw.FixedColumnWidth(74),
            3: pw.FlexColumnWidth(4),
          },
          children: [
            pw.TableRow(
              repeat: true,
              decoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFFEDEFF4),
              ),
              children: [
                cell('N°', style: gras, center: true),
                cell('Élève', style: gras),
                cell('Note / 20', style: gras, center: true),
                cell('Remarque', style: gras),
              ],
            ),
            for (final (i, l) in lignes.indexed)
              pw.TableRow(
                children: [
                  cell('${i + 1}', center: true),
                  cell(l.name),
                  cell(
                    l.note == null ? '—' : formatPoints(l.note!),
                    style: gras,
                    center: true,
                  ),
                  cell(l.remark, style: const pw.TextStyle(color: gris)),
                ],
              ),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}
