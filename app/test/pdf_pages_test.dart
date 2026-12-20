import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:plateforme_s2/domain/pdf_pages.dart';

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
}
