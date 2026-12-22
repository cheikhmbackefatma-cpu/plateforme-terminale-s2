import 'package:material_ui/material_ui.dart';

import '../../domain/tracking.dart';
import '../desktop.dart';
import '../eleve/evaluations/evaluations_section.dart' show formatDate;
import 'note_style.dart';

/// Grille de suivi : noms figés à gauche, évaluations défilant horizontalement,
/// moyenne de l'élève à droite, moyenne de la classe en bas.
class TrackingTable extends StatelessWidget {
  const TrackingTable({super.key, required this.grid, this.onStudent});

  final TrackingGrid grid;
  final void Function(TrackedStudent student)? onStudent;

  static const _rowH = 44.0;
  static const _headH = 64.0;
  static const _minCellW = 92.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (!isDesktop(context)) return _table(context, 170, _minCellW);
      // Ordinateur : les colonnes s'élargissent pour occuper la fenêtre.
      const nameW = 240.0;
      final cellW = (box.maxWidth - nameW - 2) / (grid.evaluations.length + 1);
      return _table(context, nameW, cellW.clamp(_minCellW, 220.0));
    },
  );

  Widget _table(BuildContext context, double nameW, double cellW) {
    final theme = Theme.of(context);
    final line = BorderSide(color: theme.dividerColor);
    final bold = theme.textTheme.labelLarge;

    Widget box(
      Widget child, {
      double? width,
      double height = _rowH,
      Color? color,
      Alignment align = Alignment.center,
    }) => Container(
      width: width ?? cellW,
      height: height,
      alignment: align,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: color,
        border: Border(bottom: line, right: line),
      ),
      child: child,
    );

    Widget noteCell(double? n, {bool pending = false, bool strong = false}) =>
        box(
          n == null
              ? Text(
                  pending ? 'à corriger' : '',
                  style: theme.textTheme.bodySmall,
                )
              : Text(formatNote(n), style: strong ? bold : null),
          color: n == null ? null : noteBackground(n),
        );

    final names = Column(
      children: [
        box(
          Text('Élève', style: bold),
          width: nameW,
          height: _headH,
          align: Alignment.centerLeft,
        ),
        for (final s in grid.students)
          InkWell(
            onTap: onStudent == null ? null : () => onStudent!(s),
            child: box(
              Text(
                s.name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: onStudent == null ? null : theme.colorScheme.primary,
                ),
              ),
              width: nameW,
              align: Alignment.centerLeft,
            ),
          ),
        box(
          Text('Moyenne classe', style: bold),
          width: nameW,
          align: Alignment.centerLeft,
        ),
      ],
    );

    final columns = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final e in grid.evaluations)
              Tooltip(
                message: e.title,
                child: box(
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        e.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall,
                      ),
                      Text(
                        formatDate(e.date).split(' ').first,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  height: _headH,
                ),
              ),
            box(Text('Moyenne', style: bold), height: _headH),
          ],
        ),
        for (final s in grid.students)
          Row(
            children: [
              for (final e in grid.evaluations)
                noteCell(
                  grid.note(s.id, e.id),
                  pending: grid.cell(s.id, e.id)?.paperPending ?? false,
                ),
              noteCell(grid.studentAverage(s.id), strong: true),
            ],
          ),
        Row(
          children: [
            for (final e in grid.evaluations)
              noteCell(grid.evaluationAverage(e.id), strong: true),
            noteCell(grid.classAverage(), strong: true),
          ],
        ),
      ],
    );

    return SingleChildScrollView(
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: line, left: line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            names,
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: columns,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
