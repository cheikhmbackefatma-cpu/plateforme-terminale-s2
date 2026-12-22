import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'note_style.dart';

/// Un point de la courbe : une évaluation.
typedef ChartPoint = ({
  String title,
  DateTime date,
  double note,
  double? average,
});

/// Courbe des notes sur 20 (une évaluation par point) avec, en pointillés gris,
/// la moyenne de la classe. Survol ou toucher : détail du point.
class ProgressChart extends StatefulWidget {
  const ProgressChart({
    super.key,
    required this.points,
    this.noteLabel = 'Note de l\'élève',
    this.showAverage = true,
    this.height = 240,
  });

  final List<ChartPoint> points;
  final String noteLabel;
  final bool showAverage;
  final double height;

  @override
  State<ProgressChart> createState() => _ProgressChartState();
}

class _ProgressChartState extends State<ProgressChart> {
  int? _selected;

  static const _left = 32.0, _right = 16.0, _top = 12.0, _bottom = 24.0;

  double _x(int i, double w) {
    final n = widget.points.length;
    final plot = w - _left - _right;
    return n == 1 ? _left + plot / 2 : _left + plot * i / (n - 1);
  }

  void _pick(Offset p, double w) {
    if (widget.points.isEmpty) return;
    var best = 0;
    for (var i = 1; i < widget.points.length; i++) {
      if ((_x(i, w) - p.dx).abs() < (_x(best, w) - p.dx).abs()) best = i;
    }
    setState(() => _selected = best);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final muted = theme.colorScheme.onSurfaceVariant;
    final hasAvg =
        widget.showAverage && widget.points.any((p) => p.average != null);
    if (widget.points.isEmpty) {
      return SizedBox(
        height: 80,
        child: Center(
          child: Text(
            'Aucune note pour le moment.',
            style: TextStyle(color: muted),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasAvg)
          Wrap(
            spacing: 16,
            children: [
              _LegendItem(color: primary, label: widget.noteLabel),
              _LegendItem(
                color: muted,
                label: 'Moyenne de la classe',
                dashed: true,
              ),
            ],
          ),
        const SizedBox(height: 8),
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth;
              final sel = _selected;
              return MouseRegion(
                onHover: (e) => _pick(e.localPosition, w),
                onExit: (_) => setState(() => _selected = null),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (e) => _pick(e.localPosition, w),
                  onHorizontalDragUpdate: (e) => _pick(e.localPosition, w),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CustomPaint(
                        size: Size(w, widget.height),
                        painter: _ChartPainter(
                          points: widget.points,
                          showAverage: hasAvg,
                          selected: sel,
                          x: (i) => _x(i, w),
                          top: _top,
                          bottom: _bottom,
                          left: _left,
                          line: primary,
                          muted: muted,
                          grid: const Color(0xFFE6EAF3),
                          surface: theme.colorScheme.surface,
                          labelStyle: theme.textTheme.labelSmall!.copyWith(
                            color: muted,
                          ),
                        ),
                      ),
                      if (sel != null)
                        Positioned(
                          left: math.min(math.max(_x(sel, w) - 90, 0), w - 180),
                          top: 0,
                          child: IgnorePointer(
                            child: _tooltip(context, widget.points[sel]),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _tooltip(BuildContext context, ChartPoint p) {
    final theme = Theme.of(context);
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(8),
      color: theme.colorScheme.inverseSurface,
      child: Container(
        width: 180,
        padding: const EdgeInsets.all(8),
        child: DefaultTextStyle(
          style: theme.textTheme.bodySmall!.copyWith(
            color: theme.colorScheme.onInverseSurface,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                p.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text('${widget.noteLabel} : ${formatNote(p.note)} / 20'),
              if (widget.showAverage && p.average != null)
                Text('Moyenne de la classe : ${formatNote(p.average)} / 20'),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    this.dashed = false,
  });

  final Color color;
  final String label;
  final bool dashed;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      CustomPaint(
        size: const Size(20, 10),
        painter: _LegendLine(color, dashed),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _LegendLine extends CustomPainter {
  _LegendLine(this.color, this.dashed);
  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    if (dashed) {
      for (var x = 0.0; x < size.width; x += 7) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 4, size.width), y),
          p,
        );
      }
    } else {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_LegendLine old) =>
      old.color != color || old.dashed != dashed;
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.points,
    required this.showAverage,
    required this.selected,
    required this.x,
    required this.top,
    required this.bottom,
    required this.left,
    required this.line,
    required this.muted,
    required this.grid,
    required this.surface,
    required this.labelStyle,
  });

  final List<ChartPoint> points;
  final bool showAverage;
  final int? selected;
  final double Function(int) x;
  final double top, bottom, left;
  final Color line, muted, grid, surface;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    double y(double note) =>
        top + (size.height - top - bottom) * (1 - note / 20);

    // Grille discrète : 0, 5, 10, 15, 20 ; la ligne 10 (moyenne) un peu plus marquée.
    for (final v in [0, 5, 10, 15, 20]) {
      final gy = y(v.toDouble());
      canvas.drawLine(
        Offset(left, gy),
        Offset(size.width - 8, gy),
        Paint()
          ..color = v == 10 ? muted.withValues(alpha: 0.5) : grid
          ..strokeWidth = 1,
      );
      final tp = TextPainter(
        text: TextSpan(text: '$v', style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(left - tp.width - 6, gy - tp.height / 2));
    }

    if (selected != null) {
      canvas.drawLine(
        Offset(x(selected!), top),
        Offset(x(selected!), size.height - bottom),
        Paint()
          ..color = muted.withValues(alpha: 0.4)
          ..strokeWidth = 1,
      );
    }

    // Moyenne de la classe : pointillés gris.
    if (showAverage) {
      final avg = Paint()
        ..color = muted
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      Offset? prev;
      for (var i = 0; i < points.length; i++) {
        final a = points[i].average;
        if (a == null) {
          prev = null;
          continue;
        }
        final cur = Offset(x(i), y(a));
        if (prev != null) _dashed(canvas, prev, cur, avg);
        prev = cur;
      }
    }

    // Notes de l'élève : trait plein 2 px, points de 8 px cerclés.
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final o = Offset(x(i), y(points[i].note));
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
    for (var i = 0; i < points.length; i++) {
      final o = Offset(x(i), y(points[i].note));
      final r = i == selected ? 6.0 : 4.0;
      canvas.drawCircle(o, r + 2, Paint()..color = surface);
      canvas.drawCircle(o, r, Paint()..color = line);
    }

    // Étiquette directe : seulement la dernière note.
    final last = points.length - 1;
    final tp = TextPainter(
      text: TextSpan(
        text: formatNote(points[last].note),
        style: labelStyle.copyWith(fontWeight: FontWeight.w600, color: null),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final lo = Offset(x(last), y(points[last].note));
    tp.paint(
      canvas,
      Offset(
        math.min(lo.dx - tp.width / 2, size.width - tp.width),
        lo.dy - tp.height - 8 < 0 ? lo.dy + 8 : lo.dy - tp.height - 8,
      ),
    );
  }

  void _dashed(Canvas c, Offset a, Offset b, Paint p) {
    final d = b - a;
    final len = d.distance;
    final dir = d / len;
    for (var t = 0.0; t < len; t += 8) {
      c.drawLine(a + dir * t, a + dir * math.min(t + 4, len), p);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.points != points || old.selected != selected || old.line != line;
}
