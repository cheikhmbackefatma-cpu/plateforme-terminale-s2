import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/domain/paper.dart';
import 'package:plateforme_s2/ui/prof/evaluations/evaluation_editor_page.dart';
import 'package:plateforme_s2/ui/theme.dart';
import 'package:plateforme_s2/ui/widgets/date_heure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'faux_services.dart';
import 'prevenir_whatsapp_test.dart' show EvalsPublication, devoir;

class _Evals extends EvalsPublication {
  _Evals(super.c, super.store);

  DateTime? opens, closes;

  @override
  Future<String> save({
    String? id,
    required String classId,
    required String title,
    required String kind,
    required int durationMinutes,
    required DateTime opensAt,
    required DateTime closesAt,
    required bool shuffle,
    required String networkRule,
    required String accessCode,
    double paperPoints = 0,
    List<RubricCriterion> rubric = const [],
  }) async {
    opens = opensAt;
    closes = closesAt;
    return 'n1';
  }
}

void main() {
  setUpAll(loadRealFonts);
  final client = SupabaseClient('http://localhost', 'test');
  final faux = Faux(prof: true);

  for (final size in const [
    Size(320, 640),
    Size(390, 844),
    Size(1000, 700),
    Size(1366, 768),
  ]) {
    testWidgets('16 h et 17 h 30 choisis dans la grille, $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final evals = _Evals(client, MemoryStore());
      // 8h07 : une minute hors des choix de 5 en 5 reste affichée.
      evals.current = devoir(
        opens: DateTime(2027, 1, 4, 8, 7),
        closes: DateTime(2027, 1, 4, 9),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: EvaluationEditorPage(
            repo: evals,
            exercises: faux.services.exercises,
            classes: faux.classes,
            evaluationId: 'n1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> choose(String field, String list, String item) async {
        final f = find.descendant(
          of: find.byKey(Key(field)),
          matching: find.byKey(Key(list)),
        );
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
        expect(find.textContaining(RegExp(r'\b(AM|PM)\b')), findsNothing);
        // Toutes les heures sont visibles sans défiler.
        expect(find.text(item).last.hitTestable(), findsOneWidget);
        await tester.tap(find.text(item).last);
        await tester.pumpAndSettle();
      }

      expect(find.text('07 min'), findsOneWidget);
      await choose('Ouverture', 'Heure', '16 h');
      await choose('Ouverture', 'Minutes', '00 min');
      await choose('Fermeture', 'Heure', '17 h');
      await choose('Fermeture', 'Minutes', '30 min');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(evals.opens, DateTime(2027, 1, 4, 16));
      expect(evals.closes, DateTime(2027, 1, 4, 17, 30));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('calendrier en français, heure gardée, date passée acceptée', (
    tester,
  ) async {
    var value = DateTime(2025, 12, 23, 17, 30);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => DateHeureField(
              value: value,
              onChanged: (d) => setState(() => value = d),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('Jour')));
    await tester.pumpAndSettle();
    expect(find.text('décembre 2025'), findsOneWidget);
    await tester.tap(find.text('25'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(value, DateTime(2025, 12, 25, 17, 30));
    expect(find.text('25/12/2025'), findsOneWidget);
  });
}
