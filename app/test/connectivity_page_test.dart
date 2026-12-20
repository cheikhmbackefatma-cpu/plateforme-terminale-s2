import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plateforme_s2/data/class_repository.dart';
import 'package:plateforme_s2/data/models.dart';
import 'package:plateforme_s2/ui/prof/connectivity_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FakeClasses extends ClassRepository {
  FakeClasses() : super(SupabaseClient('http://localhost', 'test'));

  List<StudentRow> rows = [];
  int calls = 0;

  @override
  Future<List<StudentRow>> students({String? classId}) async {
    calls++;
    return rows;
  }
}

void main() {
  // Créé hors du test : le client Supabase démarre un minuteur interne.
  final repo = FakeClasses();

  testWidgets('espace Connectivité : élèves en ligne en premier', (
    tester,
  ) async {
    final now = DateTime.now();
    repo.rows = [
      StudentRow(
        id: 'a',
        fullName: 'Awa Ndiaye',
        classId: 'c1',
        className: 'TS2 A',
        lastSeenAt: now.subtract(const Duration(minutes: 2)),
        lastPlatform: 'android',
      ),
      StudentRow(
        id: 'b',
        fullName: 'Moussa Fall',
        classId: 'c2',
        className: 'TS2 B',
      ),
      StudentRow(
        id: 'c',
        fullName: 'Fatou Sow',
        classId: 'c1',
        className: 'TS2 A',
        lastSeenAt: now.subtract(const Duration(days: 3)),
      ),
    ];
    await tester.pumpWidget(MaterialApp(home: ConnectivityPage(classes: repo)));
    await tester.pump();
    expect(find.text('1 élève en ligne'), findsOneWidget);
    expect(find.text('En ligne maintenant (1)'), findsOneWidget);
    expect(find.text('Awa Ndiaye'), findsOneWidget);
    expect(find.text('En ligne · Android'), findsOneWidget);
    expect(find.text('Jamais connectés (1)'), findsOneWidget);
    // Sections repliées : Moussa n'apparaît qu'après ouverture.
    expect(find.text('Moussa Fall'), findsNothing);
    await tester.tap(find.text('Jamais connectés (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Moussa Fall'), findsOneWidget);

    // Actualisation automatique chaque minute.
    await tester.pump(const Duration(minutes: 1));
    expect(repo.calls, 2);
    await tester.pumpWidget(const SizedBox());
  });
}
