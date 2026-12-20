import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../../domain/annotation.dart';
import '../../../domain/pdf_pages.dart';
import '../../widgets/common.dart';

enum _Tool { crayon, surligneur, gomme, deplacer }

/// Écrire sur la copie d'un élève, comme dans un lecteur PDF : crayon de
/// plusieurs couleurs et épaisseurs, surligneur, gomme, annuler / rétablir.
/// Renvoie le PDF annoté (ou null si le prof abandonne).
class CopyAnnotatorPage extends StatefulWidget {
  const CopyAnnotatorPage({
    super.key,
    required this.pdf,
    required this.title,
    this.initialPages,
  });

  final Uint8List pdf;
  final String title;

  /// Pages déjà prêtes (tests) : évite la conversion du PDF.
  final List<CopyPage>? initialPages;

  @override
  State<CopyAnnotatorPage> createState() => _CopyAnnotatorPageState();
}

class _CopyAnnotatorPageState extends State<CopyAnnotatorPage> {
  static const _penColors = <(String, int)>[
    ('Rouge', 0xFFD32F2F),
    ('Vert', 0xFF2E7D32),
    ('Bleu', 0xFF1565C0),
    ('Noir', 0xFF212121),
    ('Orange', 0xFFEF6C00),
    ('Violet', 0xFF6A1B9A),
  ];
  static const _highlightColors = <(String, int)>[
    ('Jaune', 0xFFFFEB3B),
    ('Vert clair', 0xFF76FF03),
    ('Rose', 0xFFFF4081),
    ('Bleu clair', 0xFF40C4FF),
  ];
  // Épaisseurs relatives à la largeur de la page.
  static const _penWidths = <(String, double)>[
    ('Fin', 0.0018),
    ('Moyen', 0.0035),
    ('Épais', 0.007),
  ];
  static const _highlightWidth = 0.022;
  static const _eraserRadius = 0.015;

  List<CopyPage>? _pages;
  Object? _error;
  int _index = 0;
  _Tool _tool = _Tool.crayon;
  int _penColor = _penColors.first.$2;
  int _highlightColor = _highlightColors.first.$2;
  double _penWidth = _penWidths[1].$2;
  bool _busy = false;
  bool _changed = false;

  Stroke? _current;
  List<Stroke>? _before;
  final _undo = <(int, List<Stroke>)>[];
  final _redo = <(int, List<Stroke>)>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.initialPages != null) {
      _pages = widget.initialPages;
      return;
    }
    try {
      final pages = <CopyPage>[];
      await for (final r in Printing.raster(widget.pdf, dpi: 150)) {
        final longest = r.width > r.height ? r.width : r.height;
        final scale = longest > 1600 ? 1600 / longest : 1.0;
        pages.add(
          CopyPage(
            pageToJpeg(r.pixels, r.width, r.height),
            (r.width * scale).round(),
            (r.height * scale).round(),
          ),
        );
      }
      if (pages.isEmpty) throw const FormatException('Copie vide');
      setState(() => _pages = pages);
    } catch (e) {
      setState(() => _error = e);
    }
  }

  CopyPage get _page => _pages![_index];

  void _begin(Offset p, Size size) {
    final x = p.dx / size.width, y = p.dy / size.height;
    _before = List.of(_page.strokes);
    switch (_tool) {
      case _Tool.crayon || _Tool.surligneur:
        final hl = _tool == _Tool.surligneur;
        _current = Stroke(
          color: hl ? _highlightColor : _penColor,
          width: hl ? _highlightWidth : _penWidth,
          highlighter: hl,
          points: [(x, y)],
        );
        setState(() => _page.strokes.add(_current!));
      case _Tool.gomme:
        _erase(x, y);
      case _Tool.deplacer:
        _before = null;
    }
  }

  void _move(Offset p, Size size) {
    if (_before == null) return;
    final x = (p.dx / size.width).clamp(0.0, 1.0);
    final y = (p.dy / size.height).clamp(0.0, 1.0);
    if (_tool == _Tool.gomme) {
      _erase(x, y);
    } else if (_current != null) {
      setState(() => _current!.points.add((x, y)));
    }
  }

  void _end() {
    final before = _before;
    _before = null;
    _current = null;
    if (before == null) return;
    if (before.length == _page.strokes.length &&
        before.every(_page.strokes.contains)) {
      return; // gomme passée sans rien toucher
    }
    setState(() {
      _undo.add((_index, before));
      _redo.clear();
      _changed = true;
    });
  }

  void _erase(double x, double y) {
    final hit = _page.strokes.where((s) => s.hits(x, y, _eraserRadius));
    if (hit.isEmpty) return;
    setState(() => _page.strokes.removeWhere(hit.toList().contains));
  }

  void _swap(List<(int, List<Stroke>)> from, List<(int, List<Stroke>)> to) {
    if (from.isEmpty) return;
    final (page, strokes) = from.removeLast();
    final p = _pages![page];
    to.add((page, List.of(p.strokes)));
    setState(() {
      p.strokes
        ..clear()
        ..addAll(strokes);
      _index = page;
      _changed = true;
    });
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      final pdf = await buildAnnotatedPdf(_pages!, title: widget.title);
      if (mounted) Navigator.of(context).pop(pdf);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    if (!_changed) {
      Navigator.of(context).pop();
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Quitter sans envoyer ?'),
        content: const Text('Vos annotations seront perdues.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Rester'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Quitter'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.of(context).pop();
  }

  Widget _toolButton(_Tool tool, IconData icon, String label) => IconButton(
    tooltip: label,
    isSelected: _tool == tool,
    icon: Icon(icon),
    style: IconButton.styleFrom(
      backgroundColor: _tool == tool
          ? Theme.of(context).colorScheme.primaryContainer
          : null,
    ),
    onPressed: () => setState(() => _tool = tool),
  );

  Widget _colorDot(String label, int color, bool selected, VoidCallback onTap) {
    return Tooltip(
      message: label,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Color(color),
            shape: BoxShape.circle,
            border: Border.all(
              width: selected ? 3 : 1,
              color: selected
                  ? Theme.of(context).colorScheme.onSurface
                  : Colors.black26,
            ),
          ),
        ),
      ),
    );
  }

  Widget _toolbar() {
    final pen = _tool == _Tool.crayon;
    final hl = _tool == _Tool.surligneur;
    return Material(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: [
            _toolButton(_Tool.crayon, Icons.edit, 'Crayon'),
            _toolButton(_Tool.surligneur, Icons.border_color, 'Surligneur'),
            _toolButton(_Tool.gomme, Icons.auto_fix_normal, 'Gomme'),
            _toolButton(_Tool.deplacer, Icons.pan_tool, 'Déplacer / zoomer'),
            const SizedBox(width: 8),
            if (pen)
              for (final (label, c) in _penColors)
                _colorDot(
                  label,
                  c,
                  _penColor == c,
                  () => setState(() => _penColor = c),
                ),
            if (hl)
              for (final (label, c) in _highlightColors)
                _colorDot(
                  label,
                  c,
                  _highlightColor == c,
                  () => setState(() => _highlightColor = c),
                ),
            if (pen) ...[
              const SizedBox(width: 8),
              SegmentedButton<double>(
                showSelectedIcon: false,
                segments: [
                  for (final (label, w) in _penWidths)
                    ButtonSegment(
                      value: w,
                      tooltip: label,
                      label: Container(
                        width: 22,
                        height: w * 1400,
                        decoration: BoxDecoration(
                          color: Color(_penColor),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                ],
                selected: {_penWidth},
                onSelectionChanged: (s) => setState(() => _penWidth = s.first),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pageView() {
    final page = _page;
    final drawing = _tool != _Tool.deplacer;
    return InteractiveViewer(
      panEnabled: !drawing,
      scaleEnabled: !drawing,
      minScale: 1,
      maxScale: 5,
      child: Center(
        child: AspectRatio(
          aspectRatio: page.width / page.height,
          child: LayoutBuilder(
            builder: (context, box) {
              final size = box.biggest;
              return Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: drawing
                    ? (e) => _begin(e.localPosition, size)
                    : null,
                onPointerMove: drawing
                    ? (e) => _move(e.localPosition, size)
                    : null,
                onPointerUp: drawing ? (_) => _end() : null,
                onPointerCancel: drawing ? (_) => _end() : null,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(
                      page.jpeg,
                      fit: BoxFit.fill,
                      gaplessPlayback: true,
                    ),
                    RepaintBoundary(
                      child: CustomPaint(
                        painter: _StrokesPainter(
                          page.strokes,
                          // Redessine à chaque point ajouté.
                          page.strokes.fold(0, (n, s) => n + s.points.length),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    Widget body;
    if (_error != null) {
      body = Center(child: Text('Erreur : $_error'));
    } else if (pages == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = Column(
        children: [
          _toolbar(),
          Expanded(
            child: ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: _pageView(),
            ),
          ),
          if (pages.length > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Page précédente',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: _index == 0
                      ? null
                      : () => setState(() => _index--),
                ),
                Text('Page ${_index + 1} / ${pages.length}'),
                IconButton(
                  tooltip: 'Page suivante',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _index == pages.length - 1
                      ? null
                      : () => setState(() => _index++),
                ),
              ],
            ),
        ],
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Annoter la copie'),
          actions: [
            IconButton(
              tooltip: 'Annuler',
              icon: const Icon(Icons.undo),
              onPressed: _undo.isEmpty ? null : () => _swap(_undo, _redo),
            ),
            IconButton(
              tooltip: 'Rétablir',
              icon: const Icon(Icons.redo),
              onPressed: _redo.isEmpty ? null : () => _swap(_redo, _undo),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FilledButton.icon(
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
                label: const Text('Rendre à l\'élève'),
                onPressed: pages == null || _busy ? null : _send,
              ),
            ),
          ],
        ),
        body: body,
      ),
    );
  }
}

class _StrokesPainter extends CustomPainter {
  _StrokesPainter(this.strokes, this.version);

  final List<Stroke> strokes;
  final int version;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      if (s.points.isEmpty) continue;
      final paint = Paint()
        ..color = Color(s.color)
            .withValues(alpha: s.highlighter ? highlighterOpacity : 1)
        ..strokeWidth = s.width * size.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final (x0, y0) = s.points.first;
      final path = Path()..moveTo(x0 * size.width, y0 * size.height);
      if (s.points.length == 1) {
        path.lineTo(x0 * size.width + 0.1, y0 * size.height);
      }
      for (final (x, y) in s.points.skip(1)) {
        path.lineTo(x * size.width, y * size.height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_StrokesPainter old) =>
      old.version != version || old.strokes.length != strokes.length;
}
