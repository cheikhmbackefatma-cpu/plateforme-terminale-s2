import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Plus grand côté gardé pour une page d'énoncé, en pixels.
const maxPageSide = 1600;

/// Qualité JPEG des pages d'énoncé, sur 100.
const pageJpegQuality = 75;

/// Page rendue (pixels RGBA) → JPEG sur fond blanc, 1600 px au plus.
Uint8List pageToJpeg(Uint8List rgba, int width, int height) {
  // Les zones transparentes deviendraient noires en JPEG : fond blanc.
  final rgb = Uint8List(width * height * 3);
  for (var from = 0, to = 0; to < rgb.length; from += 4, to += 3) {
    final alpha = rgba[from + 3];
    if (alpha == 255) {
      rgb[to] = rgba[from];
      rgb[to + 1] = rgba[from + 1];
      rgb[to + 2] = rgba[from + 2];
    } else {
      final white = 255 * (255 - alpha);
      rgb[to] = (rgba[from] * alpha + white) ~/ 255;
      rgb[to + 1] = (rgba[from + 1] * alpha + white) ~/ 255;
      rgb[to + 2] = (rgba[from + 2] * alpha + white) ~/ 255;
    }
  }
  var image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgb.buffer,
    numChannels: 3,
  );
  if (width > maxPageSide || height > maxPageSide) {
    image = width >= height
        ? img.copyResize(image, width: maxPageSide)
        : img.copyResize(image, height: maxPageSide);
  }
  return img.encodeJpg(image, quality: pageJpegQuality);
}

/// Même chose pour une page déjà compressée en PNG (Android, navigateur).
Uint8List pngPageToJpeg(Uint8List png) {
  final page = img.decodePng(png);
  if (page == null) throw const FormatException('Page illisible');
  final rgba = page.convert(format: img.Format.uint8, numChannels: 4);
  return pageToJpeg(rgba.toUint8List(), rgba.width, rgba.height);
}
