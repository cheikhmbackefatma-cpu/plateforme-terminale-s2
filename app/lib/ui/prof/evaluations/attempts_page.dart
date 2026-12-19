import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/exam_guard.dart';
import '../../../domain/paper.dart';
import '../../eleve/evaluations/evaluations_section.dart' show formatDate;

/// Copies reçues pour une évaluation (la grille de suivi complète vient à l'étape 6).
class AttemptsPage extends StatefulWidget {
  const AttemptsPage({
    super.key,
    required this.repo,
    required this.evaluationId,
  });

  final EvaluationRepository repo;
  final String evaluationId;

  @override
  State<AttemptsPage> createState() => _AttemptsPageState();
}

/// Libellé de l'état de la copie papier, ou null s'il n'y en a pas.
String? paperStatusLabel(AttemptRow r) => switch (r.paperStatus) {
  'attendue' => 'copie papier non reçue',
  'recue' => 'copie papier à corriger',
  'corrigee' => 'copie papier corrigée (${formatPoints(r.paperScore ?? 0)} pt)',
  _ => null,
};

class _AttemptsPageState extends State<AttemptsPage> {
  late Future<List<AttemptRow>> _future = _fetch();

  Future<List<AttemptRow>> _fetch() =>
      widget.repo.attempts(evaluationId: widget.evaluationId);

  Future<void> _open(AttemptRow r) async {
    final paper = r.paperStatus == 'recue' || r.paperStatus == 'corrigee';
    await context.push(
      paper ? '/prof/copie/${r.id}/papier' : '/prof/copie/${r.id}',
    );
    if (mounted) setState(() => _future = _fetch());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Copies reçues')),
      body: FutureBuilder<List<AttemptRow>>(
        future: _future,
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
          final notes = [for (final r in rows) ?r.note20];
          final toGrade = rows.where((r) => r.paperStatus == 'recue').length;
          final missing = rows.where((r) => r.paperStatus == 'attendue').length;
          return ListView(
            children: [
              ListTile(
                title: Text('${rows.length} copie(s)'),
                subtitle: Text(
                  [
                    notes.isEmpty
                        ? 'Moyenne : —'
                        : 'Moyenne : ${(notes.reduce((a, b) => a + b) / notes.length).toStringAsFixed(2)} / 20',
                    if (toGrade > 0) '$toGrade copie(s) papier à corriger',
                    if (missing > 0) '$missing copie(s) papier non reçue(s)',
                  ].join(' · '),
                ),
              ),
              for (final r in rows)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: r.note20 == null
                        ? Colors.grey.shade200
                        : r.note20! < 10
                        ? Colors.red.shade100
                        : r.note20! < 14
                        ? Colors.orange.shade100
                        : Colors.green.shade100,
                    child: r.note20 == null
                        ? const Icon(Icons.edit_note)
                        : Text(r.note20!.toStringAsFixed(0)),
                  ),
                  title: Text(r.studentName),
                  subtitle: Text(
                    [
                      'rendue le ${formatDate(r.submittedAt)}',
                      '${r.elapsedSeconds ~/ 60} min',
                      if (r.submitReason == 'temps') 'temps écoulé',
                      if (r.submitReason == 'incident') 'rendue après incident',
                      if (r.late) 'commencée après la fermeture',
                      ?paperStatusLabel(r),
                      if (isWebAttempt(r.incidents)) webAttemptLabel,
                      if (realIncidents(r.incidents).isNotEmpty)
                        '${realIncidents(r.incidents).length} incident(s) : '
                            '${realIncidents(r.incidents).map(incidentLabel).join(' ; ')}',
                    ].join(' · '),
                  ),
                  isThreeLine:
                      r.incidents.isNotEmpty || r.paperStatus != 'aucune',
                  trailing: Text(
                    r.note20 == null
                        ? 'à corriger'
                        : '${formatPoints(r.note20!)} / 20',
                  ),
                  onTap: () => _open(r),
                ),
            ],
          );
        },
      ),
    );
  }
}
