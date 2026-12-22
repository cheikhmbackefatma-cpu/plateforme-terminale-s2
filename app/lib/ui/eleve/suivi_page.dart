import 'package:material_ui/material_ui.dart';

import '../../data/tracking_repository.dart';
import '../../domain/tracking.dart';
import '../desktop.dart';
import '../suivi/student_progress_view.dart';

/// « Mon suivi » : la ligne de l'élève dans la grille et sa courbe.
class MyProgressPage extends StatelessWidget {
  const MyProgressPage({
    super.key,
    required this.repo,
    required this.studentId,
    required this.studentName,
  });

  final TrackingRepository repo;
  final String studentId;
  final String studentName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mon suivi')),
      body: FutureBuilder<TrackingData>(
        future: repo.mine(studentId, studentName),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Votre suivi s\'affiche quand vous êtes connecté à internet.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final d = snap.data!;
          final grid = TrackingGrid.build(
            evaluations: d.evaluations,
            students: d.students,
            results: d.results,
          );
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isDesktop(context) ? desktopWidth : 760,
              ),
              child: StudentProgressView(
                grid: grid,
                student: d.students.first,
                noteLabel: 'Ma note',
              ),
            ),
          );
        },
      ),
    );
  }
}
