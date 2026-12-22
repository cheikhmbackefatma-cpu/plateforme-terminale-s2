import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/domain/attempt.dart';
import 'package:plateforme_s2/ui/eleve/evaluations/paper_capture_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'exam_test.dart' show FakeEvalRepo;

void main() {
  final repo = FakeEvalRepo(
    SupabaseClient('http://localhost', 'test'),
    MemoryStore(),
  );

  testWidgets('« Passer » reste lisible dans une barre de titre bleue', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF3557A7),
            foregroundColor: Colors.white,
          ),
        ),
        home: PaperCapturePage(
          repo: repo,
          attempt: LocalAttempt(
            id: 'a1',
            evaluationId: 'ev1',
            startedAt: DateTime.now(),
            durationMinutes: 30,
            questionOrder: const [],
          ),
          title: 'Devoir 1',
          studentName: 'Awa',
        ),
      ),
    );
    final text = tester.widget<RichText>(
      find.descendant(
        of: find.widgetWithText(TextButton, 'Passer'),
        matching: find.byType(RichText),
      ),
    );
    expect(text.text.style!.color, Colors.white);
  });
}
