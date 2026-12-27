import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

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
