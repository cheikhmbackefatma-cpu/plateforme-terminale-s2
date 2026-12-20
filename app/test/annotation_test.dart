import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:plateforme_s2/domain/annotation.dart';
import 'package:plateforme_s2/domain/pdf_pages.dart';

void main() {
  test('la gomme touche un trait proche, pas un trait lointain', () {
    final s = Stroke(
      color: 0xFFD32F2F,
      width: 0.004,
      points: [(0.1, 0.1), (0.2, 0.1)],
    );
    expect(s.hits(0.2, 0.105, 0.01), isTrue);
    expect(s.hits(0.6, 0.6, 0.01), isFalse);
  });

  test('copie annotée : un PDF valide, une page par page de copie', () async {
    final white = Uint8List(100 * 140 * 4)..fillRange(0, 100 * 140 * 4, 255);
    final page = CopyPage(pageToJpeg(white, 100, 140), 100, 140);
    page.strokes
      ..add(
        Stroke(
          color: 0xFFD32F2F,
          width: 0.004,
          points: [(0.1, 0.1), (0.5, 0.5)],
        ),
      )
      ..add(
        Stroke(
          color: 0xFFFFEB3B,
          width: 0.02,
          highlighter: true,
          points: [(0.2, 0.3)],
        ),
      );
    final pdf = await buildAnnotatedPdf([
      page,
      CopyPage(page.jpeg, 100, 140),
    ], title: 'Test');
    final text = String.fromCharCodes(pdf);
    expect(text.startsWith('%PDF'), isTrue);
    expect(RegExp(r'/Type\s*/Page[^s]').allMatches(text).length, 2);
  });
}
