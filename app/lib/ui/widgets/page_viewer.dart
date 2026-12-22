import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Charge l'image d'une page d'énoncé (stockage, cache ou paquet hors ligne).
typedef PageLoader = Future<Uint8List> Function(int index);

/// Ouvre l'énoncé en plein écran, dans l'application (aucun lecteur externe).
Future<void> openPageViewer(
  BuildContext context, {
  required String title,
  required int count,
  required PageLoader load,
  int initialPage = 0,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => PageViewerPage(
      title: title,
      count: count,
      load: load,
      initialPage: initialPage,
    ),
  ),
);

/// Énoncé en pages (PDF converti en images) dans le fil de l'exercice :
/// bouton « Ouvrir l'énoncé » et pages lisibles directement ; toucher une
/// page l'ouvre en plein écran.
class StatementPages extends StatelessWidget {
  const StatementPages({
    super.key,
    required this.title,
    required this.count,
    required this.load,
  });

  final String title;
  final int count;
  final PageLoader load;

  void _open(BuildContext context, int page) => openPageViewer(
    context,
    title: title,
    count: count,
    load: load,
    initialPage: page,
  );

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: FilledButton.tonalIcon(
            icon: const Icon(Icons.picture_as_pdf),
            label: Text(
              count == 1
                  ? 'Ouvrir l\'énoncé en plein écran'
                  : 'Ouvrir l\'énoncé en plein écran ($count pages)',
            ),
            onPressed: () => _open(context, 0),
          ),
        ),
        for (var i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Semantics(
              button: true,
              label: 'Page ${i + 1}, ouvrir en plein écran',
              child: InkWell(
                onTap: () => _open(context, i),
                child: PageImage(load: load, index: i),
              ),
            ),
          ),
      ],
    );
  }
}

/// Visionneuse : une page par écran, glisser pour tourner les pages,
/// pincer ou toucher deux fois pour zoomer.
class PageViewerPage extends StatefulWidget {
  const PageViewerPage({
    super.key,
    required this.title,
    required this.count,
    required this.load,
    this.initialPage = 0,
  });

  final String title;
  final int count;
  final PageLoader load;
  final int initialPage;

  @override
  State<PageViewerPage> createState() => _PageViewerPageState();
}

class _PageViewerPageState extends State<PageViewerPage> {
  late final _pages = PageController(initialPage: widget.initialPage);
  late int _page = widget.initialPage;
  bool _zoomed = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int page) => _pages.animateToPage(
    page,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade900,
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('Page ${_page + 1} / ${widget.count}'),
            ),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pages,
        // Page zoomée : le doigt déplace la page au lieu de la tourner.
        physics: _zoomed
            ? const NeverScrollableScrollPhysics()
            : const PageScrollPhysics(),
        itemCount: widget.count,
        onPageChanged: (p) => setState(() {
          _page = p;
          _zoomed = false;
        }),
        itemBuilder: (_, i) => _ZoomablePage(
          key: ValueKey(i),
          child: PageImage(load: widget.load, index: i),
          onZoomChanged: (z) {
            if (z != _zoomed) setState(() => _zoomed = z);
          },
        ),
      ),
      bottomNavigationBar: widget.count < 2
          ? null
          : SafeArea(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Page précédente',
                    color: Colors.white,
                    icon: const Icon(Icons.chevron_left),
                    onPressed: _page > 0 ? () => _go(_page - 1) : null,
                  ),
                  Text(
                    '${_page + 1} / ${widget.count}',
                    style: const TextStyle(color: Colors.white),
                  ),
                  IconButton(
                    tooltip: 'Page suivante',
                    color: Colors.white,
                    icon: const Icon(Icons.chevron_right),
                    onPressed: _page < widget.count - 1
                        ? () => _go(_page + 1)
                        : null,
                  ),
                ],
              ),
            ),
    );
  }
}

class _ZoomablePage extends StatefulWidget {
  const _ZoomablePage({
    super.key,
    required this.child,
    required this.onZoomChanged,
  });

  final Widget child;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomablePage> createState() => _ZoomablePageState();
}

class _ZoomablePageState extends State<_ZoomablePage> {
  final _transform = TransformationController();
  Offset _tap = Offset.zero;

  bool get _isZoomed => _transform.value.getMaxScaleOnAxis() > 1.01;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (_isZoomed) {
      _transform.value = Matrix4.identity();
    } else {
      const scale = 2.5;
      _transform.value = Matrix4.identity()
        ..translateByDouble(
          -_tap.dx * (scale - 1),
          -_tap.dy * (scale - 1),
          0,
          1,
        )
        ..scaleByDouble(scale, scale, 1, 1);
    }
    widget.onZoomChanged(_isZoomed);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (d) => _tap = d.localPosition,
      onDoubleTap: _toggleZoom,
      child: InteractiveViewer(
        transformationController: _transform,
        minScale: 1,
        maxScale: 6,
        onInteractionEnd: (_) => widget.onZoomChanged(_isZoomed),
        child: Center(child: widget.child),
      ),
    );
  }
}

/// Une page d'énoncé (image), avec attente et erreur.
class PageImage extends StatefulWidget {
  const PageImage({super.key, required this.load, required this.index});

  final PageLoader load;
  final int index;

  @override
  State<PageImage> createState() => _PageImageState();
}

class _PageImageState extends State<PageImage> {
  late final _future = widget.load(widget.index);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasData) {
          return Image.memory(
            snap.data!,
            fit: BoxFit.contain,
            gaplessPlayback: true,
          );
        }
        return SizedBox(
          height: 200,
          child: Center(
            child: snap.hasError
                ? const Icon(Icons.broken_image, color: Colors.grey)
                : const CircularProgressIndicator(),
          ),
        );
      },
    );
  }
}
