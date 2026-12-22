import 'package:material_ui/material_ui.dart';

import '../../domain/tracking.dart';
import '../desktop.dart';
import '../desktop_widgets.dart';
import '../widgets/maquette.dart';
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
    final chart = ProgressChart(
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
    );
    if (isDesktop(context)) return _desktop(avg, done, chart, curve.isEmpty);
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
      chart,
    ];
    final details = <Widget>[
      Text('Détail', style: theme.textTheme.titleMedium),
      for (final e in grid.evaluations.reversed)
        _detail(context, e, grid.cell(student.id, e.id)),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [...summary, const SizedBox(height: 16), ...details],
    );
  }

  /// Ordinateur : chiffres, courbe et tableau. Sans aucune note, la courbe
  /// n'aurait rien à montrer : seul le tableau reste.
  Widget _desktop(double? avg, int done, Widget chart, bool noNote) {
    final evals = grid.evaluations;
    final notes = [for (final e in evals) ?grid.note(student.id, e.id)];
    // L'élève ne voit pas les notes des autres : sa grille n'a qu'une ligne.
    final classe = grid.students.length > 1 ? grid.classAverage() : null;
    String n2(double? n) => n == null ? '—' : note2(n);
    final figures = [
      ('Moyenne', n2(avg), avg == null ? '' : '/ 20'),
      if (classe != null) ('Moyenne de la classe', n2(classe), '/ 20'),
      if (notes.isNotEmpty)
        ('Meilleure note', n2(notes.reduce((a, b) => a > b ? a : b)), '/ 20'),
      ('Évaluations faites', '$done', 'sur ${evals.length}'),
    ];
    final table = evals.isEmpty
        ? const DesktopPanel(
            children: [
              Text(
                'Aucune évaluation pour le moment.',
                style: TextStyle(color: Maquette.grey),
              ),
            ],
          )
        : DesktopTable(
            columns: const [
              ('Évaluation', 6),
              ('Date', 3),
              ('Note / 20', 3),
              ('Moyenne de la classe', 3),
              ('Écart', 2),
            ],
            rows: [
              for (final e in evals.reversed)
                (onTap: null, cells: _cells(e, grid.cell(student.id, e.id))),
            ],
          );
    return ListView(
      padding: const EdgeInsets.all(desktopMargin),
      children: [
        Row(
          children: [
            for (final (i, (label, value, suffix)) in figures.indexed) ...[
              if (i > 0) const SizedBox(width: 14),
              Expanded(
                child: FigureTile(label: label, value: value, suffix: suffix),
              ),
            ],
          ],
        ),
        const SizedBox(height: 18),
        if (noNote)
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Text(
              'Aucune note pour le moment : la courbe apparaîtra avec la '
              'première note.',
              style: TextStyle(color: Maquette.grey),
            ),
          )
        else ...[
          DesktopPanel(children: [const PanelTitle('Évolution'), chart]),
          const SizedBox(height: 18),
        ],
        table,
      ],
    );
  }

  List<Widget> _cells(TrackedEvaluation e, TrackedResult? r) {
    final n = r?.note20;
    final avg = grid.evaluationAverage(e.id);
    final gap = n == null || avg == null ? null : n - avg;
    return [
      Text(
        e.title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      Text(formatDate(e.date)),
      if (n != null)
        NotePill(n)
      else if (r == null)
        const StatusTag.neutral('Non faite')
      else if (r.paperPending)
        const StatusTag.todo('À corriger')
      else
        const StatusTag.neutral('En attente'),
      Text(avg == null ? '—' : note2(avg)),
      Text(
        gap == null ? '—' : '${gap >= 0 ? '+' : '−'}${note2(gap.abs())}',
        style: TextStyle(
          color: gap == null
              ? Maquette.grey
              : gap >= 0
              ? const Color(0xFF1B5E20)
              : const Color(0xFFB3261E),
          fontWeight: FontWeight.w600,
        ),
      ),
    ];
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
