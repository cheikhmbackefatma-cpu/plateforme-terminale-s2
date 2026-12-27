import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:plateforme_s2/domain/paper.dart';
import 'package:plateforme_s2/domain/paper_pages.dart';

/// Fausse photo de copie : 3000 x 4000, fond gris clair, lignes sombres.
Uint8List fakePhoto() {
  final page = img.Image(width: 3000, height: 4000);
  img.fill(page, color: img.ColorRgb8(200, 190, 170));
  for (var y = 200; y < 3800; y += 120) {
    img.drawLine(
      page,
      x1: 200,
      y1: y,
      x2: 2800,
      y2: y,
      color: img.ColorRgb8(60, 60, 90),
      thickness: 6,
    );
  }
  return Uint8List.fromList(img.encodeJpg(page, quality: 95));
}

void main() {
  test('page améliorée : réduite, en gris, légère', () {
    final photo = fakePhoto();
    final out = enhancePage(photo);
    final decoded = img.decodeJpg(out)!;
    expect(decoded.height, 1600);
    expect(decoded.width, 1200);
    expect(out.length, lessThan(photo.length));
    expect(out.length, lessThan(400 * 1024));
    final p = decoded.getPixel(10, 10);
    expect(p.r, p.g); // niveaux de gris
    expect(p.r, greaterThan(200)); // fond éclairci par la normalisation
  });

  test('PDF de 3 pages, léger', () async {
    final page = enhancePage(fakePhoto());
    final pdf = await buildPaperPdf(
      [page, page, page],
      title: 'Devoir 1',
      student: 'Awa',
    );
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(
      RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(pdf)).length,
      3,
    );
    expect(pdf.length, lessThan(3 * 400 * 1024));
  });

  test(
    'grille par défaut d\'une étude de fonction : 5 critères sur 10 points',
    () {
      final r = defaultStudyRubric();
      expect(r.length, 5);
      expect(r.fold<double>(0, (s, c) => s + c.points), 10);
      expect(
        RubricCriterion.fromJson(r.first.toJson()).label,
        'Justification des limites',
      );
    },
  );

  test('note sur 20 identique au serveur (quart de point)', () {
    // 6/10 en automatique + 5/10 sur papier = 11/20 (test SQL équivalent).
    expect(note20(6, 10, 5, 10), 11);
    expect(note20(7, 12, 3.5, 8), 10.5);
    expect(note20(0, 0, 0, 0), 0);
    expect(formatPoints(2), '2');
    expect(formatPoints(1.5), '1,5');
    expect(formatPoints(0.25), '0,25');
  });
}
