import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:printing/printing.dart';

/// Nombre maximal de pages gardées d'un PDF d'énoncé.
const maxPdfPages = 10;

/// Transforme chaque page d'un PDF d'énoncé en image JPEG légère.
///
/// Les pages deviennent des images ordinaires de l'exercice : elles passent
/// ainsi dans le paquet d'évaluation chiffré (mode hors ligne) et s'affichent
/// partout, y compris dans Safari sur iPhone, sans lecteur PDF.
Future<List<Uint8List>> pdfToPageImages(
  Uint8List pdf, {
  int maxPages = maxPdfPages,
}) async {
  final pages = <Uint8List>[];
  await for (final page in Printing.raster(pdf, dpi: 130)) {
    pages.add(pageToJpeg(page.pixels, page.width, page.height));
    if (pages.length >= maxPages) break;
  }
  return pages;
}

/// Page rendue (pixels RGBA) → JPEG sur fond blanc, 1600 px au plus.
Uint8List pageToJpeg(Uint8List rgba, int width, int height) {
  final page = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgba.buffer,
    bytesOffset: rgba.offsetInBytes,
    numChannels: 4,
  );
  // Les zones transparentes deviendraient noires en JPEG : fond blanc.
  var image = img.Image(width: width, height: height)
    ..clear(img.ColorRgb8(255, 255, 255));
  image = img.compositeImage(image, page);
  final longest = width > height ? width : height;
  if (longest > 1600) {
    image = width >= height
        ? img.copyResize(image, width: 1600)
        : img.copyResize(image, height: 1600);
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 75));
}
