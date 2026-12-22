import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Critère de la grille de correction d'une partie rédigée.
class RubricCriterion {
  RubricCriterion({
    required this.id,
    required this.label,
    required this.points,
  });

  String id;
  String label;
  double points;

  factory RubricCriterion.fromJson(Map<String, dynamic> j) => RubricCriterion(
    id: j['id'] as String,
    label: j['label'] as String,
    points: (j['points'] as num).toDouble(),
  );

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'points': points};
}

/// Grille par défaut d'une étude de fonction (cahier des charges).
List<RubricCriterion> defaultStudyRubric() => [
  RubricCriterion(id: 'limites', label: 'Justification des limites', points: 2),
  RubricCriterion(id: 'derivee', label: 'Calcul de la dérivée', points: 2),
  RubricCriterion(id: 'signe', label: 'Étude du signe', points: 2),
  RubricCriterion(
    id: 'tableau',
    label: 'Cohérence du tableau de variations',
    points: 2,
  ),
  RubricCriterion(id: 'redaction', label: 'Rédaction', points: 2),
];

/// Améliore la photo d'une page : redressement selon l'orientation de l'appareil,
/// réduction (1600 px au plus), niveaux de gris, contraste renforcé, JPEG léger.
/// Le recadrage et la correction de perspective sont faits par le scanner du
/// téléphone (ML Kit sur Android, VisionKit sur iPhone).
Uint8List enhancePage(Uint8List photo) {
  var image = img.decodeImage(photo);
  if (image == null) throw const FormatException('Image illisible');
  image = img.bakeOrientation(image);
  final longest = image.width > image.height ? image.width : image.height;
  if (longest > 1600) {
    image = image.width >= image.height
        ? img.copyResize(image, width: 1600)
        : img.copyResize(image, height: 1600);
  }
  image = img.grayscale(image);
  image = img.normalize(image, min: 0, max: 255);
  image = img.adjustColor(image, contrast: 1.25);
  return Uint8List.fromList(img.encodeJpg(image, quality: 60));
}

/// Assemble les pages (déjà améliorées) en un seul PDF au format A4.
Future<Uint8List> buildPaperPdf(
  List<Uint8List> pages, {
  required String title,
  required String student,
}) async {
  final doc = pw.Document(title: title, author: student);
  for (final (i, bytes) in pages.indexed) {
    final image = pw.MemoryImage(bytes);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(16),
        build: (context) => pw.Column(
          children: [
            pw.Text(
              '$title · $student · page ${i + 1}/${pages.length}',
              style: const pw.TextStyle(fontSize: 9),
            ),
            pw.SizedBox(height: 6),
            pw.Expanded(
              child: pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
            ),
          ],
        ),
      ),
    );
  }
  return doc.save();
}

/// 2 → "2", 1.5 → "1,5", 0.25 → "0,25".
String formatPoints(double v) {
  final s = v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  return s.replaceAll('.', ',');
}

/// Note sur 20, même formule que le serveur (arrondie au quart de point).
double note20(double auto, double autoTotal, double paper, double paperTotal) {
  final total = autoTotal + paperTotal;
  if (total <= 0) return 0;
  return ((auto + paper) / total * 80).round() / 4;
}

/// « 45 min », « 1 h », « 2 h 30 ».
String dureeEpreuve(int minutes) => minutes < 60
    ? '$minutes min'
    : minutes % 60 == 0
    ? '${minutes ~/ 60} h'
    : '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
