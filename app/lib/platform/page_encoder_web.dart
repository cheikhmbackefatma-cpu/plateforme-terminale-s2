import 'dart:async';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:printing/printing.dart';
import 'package:web/web.dart' as web;

import '../domain/page_jpeg.dart';

/// Une page à la fois : le navigateur n'a qu'un fil pour l'application.
const int encoderCount = 1;

/// Compresse une page en JPEG avec le navigateur, bien plus rapide que le
/// calcul en Dart ; ce dernier reste en secours.
Future<Uint8List> encodePage(PdfRaster page) async {
  final png = await page.toPng();
  try {
    return await _browserJpeg(png);
  } catch (_) {
    return pngPageToJpeg(png);
  }
}

Future<Uint8List> _browserJpeg(Uint8List png) async {
  final blob = web.Blob(
    [png.toJS].toJS,
    web.BlobPropertyBag(type: 'image/png'),
  );
  final bitmap = await web.window.createImageBitmap(blob).toDart;
  final scale = min(1.0, maxPageSide / max(bitmap.width, bitmap.height));
  final width = (bitmap.width * scale).round();
  final height = (bitmap.height * scale).round();
  final canvas = web.HTMLCanvasElement()
    ..width = width
    ..height = height;
  try {
    // Les zones transparentes deviendraient noires en JPEG : fond blanc.
    (canvas.getContext('2d')! as web.CanvasRenderingContext2D)
      ..fillStyle = '#ffffff'.toJS
      ..fillRect(0, 0, width, height)
      ..imageSmoothingQuality = 'high'
      ..drawImage(bitmap, 0, 0, width, height);
    final done = Completer<web.Blob?>();
    canvas.toBlob(
      ((web.Blob? b) => done.complete(b)).toJS,
      'image/jpeg',
      (pageJpegQuality / 100).toJS,
    );
    final jpeg = await done.future;
    if (jpeg == null) throw StateError('Image refusée par le navigateur');
    return (await jpeg.arrayBuffer().toDart).toDart.asUint8List();
  } finally {
    bitmap.close();
    // Safari garde sinon la mémoire de la toile un long moment.
    canvas
      ..width = 0
      ..height = 0;
  }
}
