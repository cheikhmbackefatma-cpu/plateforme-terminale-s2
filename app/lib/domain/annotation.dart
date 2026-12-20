/// Annotations à main levée du prof sur une copie (crayon, surligneur).
library;

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Un trait. Les coordonnées sont relatives à la page (0 à 1 sur chaque axe)
/// et l'épaisseur est relative à la largeur de la page : le trait garde la même
/// place quel que soit le zoom ou la taille d'écran.
class Stroke {
  Stroke({
    required this.color,
    required this.width,
    this.highlighter = false,
    List<(double, double)>? points,
  }) : points = points ?? [];

  /// Couleur ARGB (0xAARRGGBB).
  final int color;
  final double width;
  final bool highlighter;
  final List<(double, double)> points;

  /// Le trait passe-t-il à moins de [radius] du point (x, y) ? (gomme)
  bool hits(double x, double y, double radius) {
    final r2 = (radius + width / 2) * (radius + width / 2);
    for (final (px, py) in points) {
      final dx = px - x, dy = py - y;
      if (dx * dx + dy * dy <= r2) return true;
    }
    return false;
  }
}

/// Opacité du surligneur.
const highlighterOpacity = 0.35;

/// Une page de copie : image de fond (JPEG) et ses dimensions en pixels.
class CopyPage {
  CopyPage(this.jpeg, this.width, this.height);

  final Uint8List jpeg;
  final int width;
  final int height;
  final strokes = <Stroke>[];
}

/// Assemble la copie annotée : chaque page garde son image d'origine et les
/// traits sont dessinés par-dessus en vectoriel (nets à tout zoom, fichier léger).
Future<Uint8List> buildAnnotatedPdf(
  List<CopyPage> pages, {
  required String title,
}) async {
  final doc = pw.Document(title: title);
  for (final page in pages) {
    // Largeur A4 (595 pt), hauteur selon les proportions de la page.
    const w = 595.0;
    final h = w * page.height / page.width;
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(w, h),
        margin: pw.EdgeInsets.zero,
        build: (context) => pw.CustomPaint(
          foregroundPainter: (canvas, size) =>
              paintStrokes(canvas, size, page.strokes),
          child: pw.Image(
            pw.MemoryImage(page.jpeg),
            width: w,
            height: h,
            fit: pw.BoxFit.fill,
          ),
        ),
      ),
    );
  }
  return doc.save();
}

/// Dessine les traits dans un PDF (origine en bas à gauche).
void paintStrokes(PdfGraphics canvas, PdfPoint size, List<Stroke> strokes) {
  for (final s in strokes) {
    if (s.points.isEmpty) continue;
    canvas
      ..saveContext()
      ..setStrokeColor(PdfColor.fromInt(s.color | 0xFF000000))
      ..setLineWidth(s.width * size.x)
      ..setLineCap(PdfLineCap.round)
      ..setLineJoin(PdfLineJoin.round);
    if (s.highlighter) {
      canvas.setGraphicState(
        const PdfGraphicState(strokeOpacity: highlighterOpacity),
      );
    }
    final (x0, y0) = s.points.first;
    canvas.moveTo(x0 * size.x, (1 - y0) * size.y);
    if (s.points.length == 1) {
      // Simple point : un trait minuscule pour qu'il soit visible.
      canvas.lineTo(x0 * size.x + 0.01, (1 - y0) * size.y);
    }
    for (final (x, y) in s.points.skip(1)) {
      canvas.lineTo(x * size.x, (1 - y) * size.y);
    }
    canvas
      ..strokePath()
      ..restoreContext();
  }
}
