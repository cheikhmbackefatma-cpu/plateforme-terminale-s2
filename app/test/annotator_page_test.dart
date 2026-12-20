import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/domain/annotation.dart';
import 'package:plateforme_s2/domain/pdf_pages.dart';
import 'package:plateforme_s2/ui/prof/evaluations/copy_annotator_page.dart';

void main() {
  testWidgets('dessiner, annuler, rétablir, gommer', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final white = Uint8List(100 * 140 * 4)..fillRange(0, 100 * 140 * 4, 255);
    final page = CopyPage(pageToJpeg(white, 100, 140), 100, 140);
    await tester.pumpWidget(
      MaterialApp(
        home: CopyAnnotatorPage(
          pdf: Uint8List(0),
          title: 'Test',
          initialPages: [page, CopyPage(page.jpeg, 100, 140)],
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Page 1 / 2'), findsOneWidget);

    final center = tester.getCenter(find.byType(Image));
    final g = await tester.startGesture(center);
    await g.moveBy(const Offset(40, 20));
    await g.moveBy(const Offset(40, 20));
    await g.up();
    await tester.pump();
    expect(page.strokes, hasLength(1));
    expect(page.strokes.single.points.length, 3);

    await tester.tap(find.byTooltip('Annuler'));
    await tester.pump();
    expect(page.strokes, isEmpty);
    await tester.tap(find.byTooltip('Rétablir'));
    await tester.pump();
    expect(page.strokes, hasLength(1));

    await tester.tap(find.byTooltip('Gomme'));
    await tester.pump();
    final e = await tester.startGesture(center);
    await e.up();
    await tester.pump();
    expect(page.strokes, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
