import 'package:material_ui/material_ui.dart';

import '../../data/paper_repository.dart';
import '../../domain/pdf_paper.dart';
import '../desktop.dart';
import '../widgets/common.dart';
import '../widgets/maquette.dart';
import '../widgets/page_viewer.dart';

/// Lecture d'un sujet : onglets « Épreuve » (ou « Devoir ») et « Correction ».
class PaperPage extends StatefulWidget {
  const PaperPage({
    super.key,
    required this.repo,
    required this.area,
    required this.id,
    this.correctionFirst = false,
  });

  final PaperRepository repo;
  final PaperArea area;
  final String id;
  final bool correctionFirst;

  @override
  State<PaperPage> createState() => _PaperPageState();
}

class _PaperPageState extends State<PaperPage> {
  late final Future<PdfPaper?> _future = _load();
  bool _offline = false;
  bool _saving = false;

  PaperArea get _area => widget.area;

  /// Ordinateur : sujet à gauche, correction à droite.
  bool _sideBySide = false;

  Future<PdfPaper?> _load() async {
    final p = await widget.repo.byId(widget.id);
    if (p != null) _offline = await widget.repo.isOffline(p);
    return p;
  }

  Future<void> _keep(PdfPaper p) async {
    setState(() => _saving = true);
    try {
      await widget.repo.keepOffline(p);
      _offline = true;
      if (mounted) {
        showInfo(context, _area.kept);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PdfPaper?>(
      future: _future,
      builder: (context, snap) {
        final p = snap.data;
        if (p == null) {
          return Scaffold(
            appBar: AppBar(title: Text(_area.name)),
            body: Center(
              child: snap.connectionState != ConnectionState.done
                  ? const CircularProgressIndicator()
                  : Text(_area.unavailable),
            ),
          );
        }
        final canSplit = isDesktop(context) && p.hasCorrection;
        final split = canSplit && _sideBySide;
        return DefaultTabController(
          length: 2,
          initialIndex: widget.correctionFirst ? 1 : 0,
          child: Scaffold(
            backgroundColor: const Color(0xFFE9ECF3),
            appBar: AppBar(
              toolbarHeight: 64,
              title: TwoLineTitle(p.heading, p.subheading),
              actions: [
                if (canSplit)
                  TextButton.icon(
                    style: appBarButtonStyle(context),
                    icon: Icon(
                      split ? Icons.article_outlined : Icons.vertical_split,
                    ),
                    label: Text(
                      split
                          ? 'Une seule page'
                          : '${_area.paperTitle} et correction',
                    ),
                    onPressed: () => setState(() => _sideBySide = !split),
                  ),
                if (_saving)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Theme.of(context).appBarTheme.foregroundColor,
                      ),
                    ),
                  )
                else
                  IconButton(
                    tooltip: _offline
                        ? 'Lisible sans internet'
                        : 'Garder pour lire sans internet',
                    icon: Icon(_offline ? Icons.offline_pin : Icons.download),
                    onPressed: _offline
                        ? () => showInfo(context, _area.alreadyKept)
                        : () => _keep(p),
                  ),
              ],
            ),
            body: split
                ? Row(
                    children: [
                      Expanded(
                        child: _pages(
                          '${_area.paperTitle} · ${p.heading}',
                          p.pages,
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: _pages(
                          'Correction · ${p.heading}',
                          p.correctionPages,
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      Material(
                        color: Maquette.greyBg,
                        child: TabBar(
                          labelColor: Maquette.blue,
                          unselectedLabelColor: Maquette.grey,
                          indicatorColor: Maquette.blue,
                          indicatorSize: TabBarIndicatorSize.tab,
                          tabs: [
                            Tab(text: _area.paperTitle),
                            const Tab(text: 'Correction'),
                          ],
                        ),
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _pages(
                              '${_area.paperTitle} · ${p.heading}',
                              p.pages,
                            ),
                            p.hasCorrection
                                ? _pages(
                                    'Correction · ${p.heading}',
                                    p.correctionPages,
                                  )
                                : const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Text(
                                        'La correction sera publiée plus tard.',
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _pages(String title, List<String> paths) => ListView.builder(
    padding: const EdgeInsets.all(14),
    itemCount: paths.length,
    itemBuilder: (context, i) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Column(
          children: [
            Semantics(
              button: true,
              label: 'Page ${i + 1}, ouvrir en plein écran',
              child: InkWell(
                onTap: () => openPageViewer(
                  context,
                  title: title,
                  count: paths.length,
                  initialPage: i,
                  load: (n) => widget.repo.page(paths[n]),
                ),
                child: ColoredBox(
                  color: Colors.white,
                  child: PageImage(
                    key: ValueKey(paths[i]),
                    index: i,
                    load: (n) => widget.repo.page(paths[n]),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
              child: Text(
                'Page ${i + 1} sur ${paths.length} · touchez pour agrandir',
                style: const TextStyle(color: Maquette.grey),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
