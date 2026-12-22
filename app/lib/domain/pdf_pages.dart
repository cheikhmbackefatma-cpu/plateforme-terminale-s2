import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';

import '../platform/page_encoder.dart';

/// Nombre maximal de pages gardées d'un PDF d'énoncé.
const maxPdfPages = 20;

/// Transforme chaque page d'un PDF d'énoncé en image JPEG légère.
///
/// Les pages deviennent des images ordinaires de l'exercice : elles passent
/// ainsi dans le paquet d'évaluation chiffré (mode hors ligne) et s'affichent
/// partout, y compris dans Safari sur iPhone, sans lecteur PDF.
Future<List<Uint8List>> pdfToPageImages(
  Uint8List pdf, {
  int maxPages = maxPdfPages,
}) async {
  // Sur Windows, tout le PDF serait dessiné avant la première page : on ne
  // demande que les pages gardées. Ailleurs, demander une page qui n'existe
  // pas est une erreur ; on s'arrête en route.
  final wanted = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
      ? List.generate(maxPages, (i) => i)
      : null;
  final pages = <Future<Uint8List>>[];
  await for (final page in Printing.raster(pdf, pages: wanted, dpi: 130)) {
    // Pas plus de [encoderCount] pages compressées en même temps.
    if (pages.length >= encoderCount) await pages[pages.length - encoderCount];
    pages.add(encodePage(page)..ignore());
    if (pages.length >= maxPages) break;
  }
  return Future.wait(pages);
}
