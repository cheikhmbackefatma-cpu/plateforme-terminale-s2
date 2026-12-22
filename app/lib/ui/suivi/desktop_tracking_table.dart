import 'package:material_ui/material_ui.dart';

import '../../domain/tracking.dart';
import '../desktop.dart';
import '../desktop_widgets.dart';
import '../eleve/evaluations/evaluations_section.dart' show formatDate;
import '../eleve/profil_page.dart' show initials;
import '../widgets/maquette.dart';
import 'note_style.dart';

/// Grille de suivi sur ordinateur : toute la largeur, titres et moyenne de la
/// classe toujours visibles, noms figés quand les évaluations défilent.
class DesktopTrackingTable extends StatefulWidget {
  const DesktopTrackingTable({super.key, required this.grid, this.onStudent});

  final TrackingGrid grid;
  final void Function(TrackedStudent student)? onStudent;

  @override
  State<DesktopTrackingTable> createState() => _DesktopTrackingTableState();
}

class _DesktopTrackingTableState extends State<DesktopTrackingTable> {
  static const _rowH = 52.0;
  static const _headH = 62.0;
  static const _line = BorderSide(color: Color(0xFFE6EAF3));

  // Titres, notes et moyennes défilent ensemble vers la droite.
  late final _scrolls = List.generate(3, (_) => ScrollController());
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    for (final c in _scrolls) {
      c.addListener(() => _follow(c));
    }
  }

  void _follow(ScrollController from) {
    if (_syncing) return;
    _syncing = true;
    for (final c in _scrolls) {
      if (c != from && c.hasClients && c.offset != from.offset) {
        c.jumpTo(from.offset);
      }
    }
    _syncing = false;
  }

  @override
  void dispose() {
    for (final c in _scrolls) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _box(double width, double height, Widget child, {bool left = false}) =>
      Container(
        width: width,
        height: height,
        alignment: left ? Alignment.centerLeft : Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: left ? 18 : 8),
        child: child,
      );

  Widget _note(double? n, {TrackedResult? result, bool bold = false}) {
    if (n == null) {
      return result == null
          ? const Text('—', style: TextStyle(color: Color(0xFF9AA3B5)))
          : Text(
              result.paperPending ? 'à corriger' : 'en attente',
              style: const TextStyle(fontSize: 13, color: Color(0xFFB85200)),
            );
    }
    return Container(
      width: 64,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: noteBackground(n),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        formatNote(n),
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: bold ? FontWeight.bold : FontWeight.w500,
        ),
      ),
    );
  }

  Widget _band(int scroll, Widget name, Widget cells, {Color? color}) =>
      ColoredBox(
        color: color ?? Colors.white,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            name,
            Expanded(
              child: SingleChildScrollView(
                controller: _scrolls[scroll],
                scrollDirection: Axis.horizontal,
                child: cells,
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final g = widget.grid;
      final columns = g.evaluations.length + 1;
      final cellW = ((box.maxWidth - 280) / columns).clamp(112.0, 190.0);
      final nameW = (box.maxWidth - 2 - cellW * columns).clamp(
        240.0,
        double.infinity,
      );
      const strong = TextStyle(fontWeight: FontWeight.bold);
      const head = TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Maquette.grey,
      );

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: Material(
              color: Colors.white,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                side: desktopLine,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _band(
                    0,
                    color: Maquette.greyBg,
                    _box(
                      nameW,
                      _headH,
                      Text(compte(g.students.length, 'élève'), style: head),
                      left: true,
                    ),
                    Row(
                      children: [
                        for (final e in g.evaluations)
                          Tooltip(
                            message: e.title,
                            child: _box(
                              cellW,
                              _headH,
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    e.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: head.copyWith(
                                      color: maquetteTintText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    formatDate(e.date).split(' ').first,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Maquette.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        _box(cellW, _headH, const Text('Moyenne', style: head)),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFD5DAEA)),
                  Flexible(
                    child: SingleChildScrollView(
                      child: _band(
                        1,
                        Column(
                          children: [
                            for (final s in g.students)
                              InkWell(
                                onTap: widget.onStudent == null
                                    ? null
                                    : () => widget.onStudent!(s),
                                child: DecoratedBox(
                                  decoration: const BoxDecoration(
                                    border: Border(bottom: _line),
                                  ),
                                  child: _box(
                                    nameW,
                                    _rowH,
                                    left: true,
                                    Row(
                                      children: [
                                        RowBadge(text: initials(s.name)),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            nomPropre(s.name),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        Column(
                          children: [
                            for (final s in g.students)
                              DecoratedBox(
                                decoration: const BoxDecoration(
                                  border: Border(bottom: _line),
                                ),
                                child: Row(
                                  children: [
                                    for (final e in g.evaluations)
                                      _box(
                                        cellW,
                                        _rowH,
                                        _note(
                                          g.note(s.id, e.id),
                                          result: g.cell(s.id, e.id),
                                        ),
                                      ),
                                    _box(
                                      cellW,
                                      _rowH,
                                      _note(g.studentAverage(s.id), bold: true),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Scrollbar(
                    controller: _scrolls[2],
                    thumbVisibility: true,
                    child: _band(
                      2,
                      color: Maquette.greyBg,
                      _box(
                        nameW,
                        _rowH,
                        const Text('Moyenne de la classe', style: strong),
                        left: true,
                      ),
                      Row(
                        children: [
                          for (final e in g.evaluations)
                            _box(
                              cellW,
                              _rowH,
                              _note(g.evaluationAverage(e.id), bold: true),
                            ),
                          _box(
                            cellW,
                            _rowH,
                            _note(g.classAverage(), bold: true),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Wrap(
            spacing: 20,
            runSpacing: 6,
            children: [
              _Legend(8, 'moins de 10'),
              _Legend(12, '10 à 14'),
              _Legend(16, 'plus de 14'),
              Text(
                '—  aucune copie reçue',
                style: TextStyle(fontSize: 13, color: Maquette.grey),
              ),
            ],
          ),
        ],
      );
    },
  );
}

class _Legend extends StatelessWidget {
  const _Legend(this.note, this.label);

  final double note;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: noteBackground(note),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 13, color: Maquette.grey)),
    ],
  );
}
