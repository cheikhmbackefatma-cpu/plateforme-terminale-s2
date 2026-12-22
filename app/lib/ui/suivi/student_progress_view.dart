import 'package:material_ui/material_ui.dart';

import '../../domain/tracking.dart';
import '../desktop.dart';
import '../eleve/evaluations/evaluations_section.dart' show formatDate;
import 'note_style.dart';
import 'progress_chart.dart';

/// Courbe et détail d'un élève, évaluation par évaluation.
class StudentProgressView extends StatelessWidget {
  const StudentProgressView({
    super.key,
    required this.grid,
    required this.student,
    this.noteLabel = 'Note de l\'élève',
  });

  final TrackingGrid grid;
  final TrackedStudent student;
  final String noteLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avg = grid.studentAverage(student.id);
    final done = grid.evaluations
        .where((e) => grid.cell(student.id, e.id) != null)
        .length;
    final curve = grid.curve(student.id);
    final summary = <Widget>[
      Wrap(
        spacing: 32,
        runSpacing: 8,
        children: [
          _Figure(
            label: 'Moyenne',
            value: avg == null ? '—' : '${formatNote(avg)} / 20',
          ),
          _Figure(
            label: 'Évaluations faites',
            value: '$done / ${grid.evaluations.length}',
          ),
        ],
      ),
      const SizedBox(height: 16),
      Text('Évolution', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      ProgressChart(
        noteLabel: noteLabel,
        points: [
          for (final p in curve)
            (
              title: p.evaluation.title,
              date: p.evaluation.date,
              note: p.note,
              average: p.classAverage,
            ),
        ],
      ),
    ];
    final details = <Widget>[
      Text('Détail', style: theme.textTheme.titleMedium),
      for (final e in grid.evaluations.reversed)
        _detail(context, e, grid.cell(student.id, e.id)),
    ];
    if (isDesktop(context)) {
      return ListView(
        padding: const EdgeInsets.all(desktopMargin),
        children: [TwoColumns(left: summary, right: details)],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [...summary, const SizedBox(height: 16), ...details],
    );
  }

  Widget _detail(BuildContext context, TrackedEvaluation e, TrackedResult? r) {
    final avg = grid.evaluationAverage(e.id);
    final n = r?.note20;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(e.title),
      subtitle: Text(
        [
          formatDate(e.date),
          if (avg != null) 'moyenne de la classe ${formatNote(avg)}',
        ].join(' · '),
      ),
      trailing: Container(
        width: 96,
        padding: const EdgeInsets.symmetric(vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: n == null ? null : noteBackground(n),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          n != null
              ? '${formatNote(n)} / 20'
              : r == null
              ? 'non faite'
              : r.paperPending
              ? 'à corriger'
              : 'en attente',
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(value, style: theme.textTheme.headlineSmall),
      ],
    );
  }
}
