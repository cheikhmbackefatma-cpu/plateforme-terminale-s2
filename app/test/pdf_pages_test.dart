import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:plateforme_s2/domain/page_jpeg.dart';
import 'package:plateforme_s2/domain/parallel.dart';
import 'package:plateforme_s2/platform/page_encoder.dart';
import 'package:printing/printing.dart';

void main() {
  test('page transparente → JPEG blanc, réduite à 1600 px', () {
    const w = 2000, h = 1000;
    final rgba = Uint8List(w * h * 4); // entièrement transparent
    final jpeg = pageToJpeg(rgba, w, h);
    final out = img.decodeJpg(jpeg)!;
    expect(out.width, 1600);
    expect(out.height, 800);
    expect(out.getPixel(10, 10).r, greaterThan(250));
  });

  test('couleurs gardées, demi-transparence mélangée au blanc', () {
    const w = 32, h = 16;
    final rgba = Uint8List(w * h * 4);
    for (var i = 0; i < w * h; i++) {
      // Moitié gauche rouge opaque, moitié droite noire à demi transparente.
      final left = i % w < w ~/ 2;
      rgba[i * 4] = left ? 255 : 0;
      rgba[i * 4 + 3] = left ? 255 : 128;
    }
    final out = img.decodeJpg(pageToJpeg(rgba, w, h))!;
    final red = out.getPixel(4, 8), grey = out.getPixel(28, 8);
    expect(red.r, greaterThan(240));
    expect(red.g, lessThan(15));
    expect(grey.r, closeTo(127, 6));
    expect(grey.b, closeTo(127, 6));
  });

  test('page brute (Windows) et page PNG (Android) : même JPEG', () async {
    const w = 40, h = 56;
    final image = img.Image(width: w, height: h, numChannels: 4)
      ..clear(img.ColorRgba8(255, 255, 255, 0));
    img.fillRect(
      image,
      x1: 8,
      y1: 8,
      x2: 24,
      y2: 24,
      color: img.ColorRgba8(20, 60, 160, 255),
    );
    final raw = await encodePage(PdfRaster(w, h, image.toUint8List()));
    final png = await encodePage(PngPdfRaster(w, h, img.encodePng(image)));
    expect(png, raw);
    expect(img.decodeJpg(raw)!.width, w);
  });

  group('envois menés de front', () {
    test('ordre gardé, jamais plus que la limite', () async {
      var running = 0, most = 0;
      final out = await mapParallel(List.generate(9, (i) => i), 4, (
        i,
        v,
      ) async {
        running++;
        if (running > most) most = running;
        // Les premiers finissent en dernier.
        await Future<void>.delayed(Duration(milliseconds: 30 - 3 * i));
        running--;
        return 'p$v';
      });
      expect(out, [for (var i = 0; i < 9; i++) 'p$i']);
      expect(most, 4);
    });

    test(
      'échec : les envois en cours se terminent, aucun autre ne part',
      () async {
        final done = <int>[];
        await expectLater(
          mapParallel(List.generate(8, (i) => i), 3, (i, _) async {
            if (i == 0) throw StateError('coupure');
            await Future<void>.delayed(const Duration(milliseconds: 20));
            done.add(i);
          }),
          throwsStateError,
        );
        expect(done, [1, 2]);
      },
    );
  });
}
