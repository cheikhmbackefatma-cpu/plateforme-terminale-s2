import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/exam_guard.dart';
import '../../eleve/evaluations/evaluations_section.dart' show formatDate;

/// Copies reçues pour une évaluation (la grille de suivi complète vient à l'étape 6).
class AttemptsPage extends StatelessWidget {
  const AttemptsPage({
    super.key,
    required this.repo,
    required this.evaluationId,
  });

  final EvaluationRepository repo;
  final String evaluationId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Copies reçues')),
      body: FutureBuilder<List<AttemptRow>>(
        future: repo.attempts(evaluationId: evaluationId),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Erreur : ${snap.error}'));
          }
          final rows = snap.data!;
          if (rows.isEmpty) {
            return const Center(
              child: Text('Aucune copie reçue pour le moment.'),
            );
          }
          final notes = rows.map((r) => r.note20 ?? 0).toList();
          final avg = notes.reduce((a, b) => a + b) / notes.length;
          return ListView(
            children: [
              ListTile(
                title: Text('${rows.length} copie(s)'),
                subtitle: Text('Moyenne : ${avg.toStringAsFixed(2)} / 20'),
              ),
              for (final r in rows)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: (r.note20 ?? 0) < 10
                        ? Colors.red.shade100
                        : (r.note20 ?? 0) < 14
                        ? Colors.orange.shade100
                        : Colors.green.shade100,
                    child: Text((r.note20 ?? 0).toStringAsFixed(0)),
                  ),
                  title: Text(r.studentName),
                  subtitle: Text(
                    [
                      'rendue le ${formatDate(r.submittedAt)}',
                      '${r.elapsedSeconds ~/ 60} min',
                      if (r.submitReason == 'temps') 'temps écoulé',
                      if (r.submitReason == 'incident') 'rendue après incident',
                      if (r.late) 'commencée après la fermeture',
                      if (r.incidents.isNotEmpty)
                        '${r.incidents.length} incident(s) : '
                            '${r.incidents.map(incidentLabel).join(' ; ')}',
                    ].join(' · '),
                  ),
                  isThreeLine: r.incidents.isNotEmpty,
                  trailing: Text('${r.note20?.toStringAsFixed(2) ?? '—'} / 20'),
                  onTap: () => context.push('/prof/copie/${r.id}'),
                ),
            ],
          );
        },
      ),
    );
  }
}
