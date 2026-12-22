import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';

import '../domain/page_jpeg.dart';

/// Pages compressées en même temps : un cœur reste libre pour l'affichage.
/// Trois au plus, pour ménager la mémoire des petits téléphones.
final int encoderCount = min(3, max(1, Platform.numberOfProcessors - 1));

/// Compresse une page en JPEG hors du fil d'affichage.
Future<Uint8List> encodePage(PdfRaster page) => page is PngPdfRaster
    ? compute(pngPageToJpeg, page.png)
    : compute(_rawPage, (page.pixels, page.width, page.height));

Uint8List _rawPage((Uint8List, int, int) p) => pageToJpeg(p.$1, p.$2, p.$3);
