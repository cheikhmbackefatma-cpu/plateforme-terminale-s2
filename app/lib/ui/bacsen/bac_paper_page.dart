import 'package:material_ui/material_ui.dart';

import '../../data/bac_repository.dart';
import '../../domain/bac_paper.dart';
import '../desktop.dart';
import '../widgets/common.dart';
import '../widgets/maquette.dart';
import '../widgets/page_viewer.dart';

/// Lecture d'une épreuve du bac : onglets « Épreuve » et « Correction ».
class BacPaperPage extends StatefulWidget {
  const BacPaperPage({
    super.key,
    required this.repo,
    required this.id,
    this.correctionFirst = false,
  });

  final BacRepository repo;
  final String id;
  final bool correctionFirst;

  @override
  State<BacPaperPage> createState() => _BacPaperPageState();
}

class _BacPaperPageState extends State<BacPaperPage> {
  late final Future<BacPaper?> _future = _load();
  bool _offline = false;
  bool _saving = false;

  /// Ordinateur : épreuve à gauche, correction à droite.
  bool _sideBySide = false;

  Future<BacPaper?> _load() async {
    final p = await widget.repo.byId(widget.id);
    if (p != null) _offline = await widget.repo.isOffline(p);
    return p;
  }

  Future<void> _keep(BacPaper p) async {
    setState(() => _saving = true);
    try {
      await widget.repo.keepOffline(p);
      _offline = true;
      if (mounted) {
        showInfo(context, 'Épreuve gardée : elle s\'ouvre sans internet.');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<BacPaper?>(
      future: _future,
      builder: (context, snap) {
        final p = snap.data;
        if (p == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('BacSen')),
            body: Center(
              child: snap.connectionState != ConnectionState.done
                  ? const CircularProgressIndicator()
                  : const Text('Épreuve indisponible.'),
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
              title: TwoLineTitle(
                'Bac ${p.year}',
                '${p.session.label} · ${p.subject}',
              ),
              actions: [
                if (canSplit)
                  TextButton.icon(
                    style: appBarButtonStyle(context),
                    icon: Icon(
                      split ? Icons.article_outlined : Icons.vertical_split,
                    ),
                    label: Text(
                      split ? 'Une seule page' : 'Épreuve et correction',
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
                        ? 'Gardée sur l\'appareil'
                        : 'Garder pour lire sans internet',
                    icon: Icon(_offline ? Icons.offline_pin : Icons.download),
                    onPressed: _offline
                        ? () => showInfo(
                            context,
                            'Cette épreuve s\'ouvre déjà sans internet.',
                          )
                        : () => _keep(p),
                  ),
              ],
            ),
            body: split
                ? Row(
                    children: [
                      Expanded(
                        child: _pages('Épreuve · Bac ${p.year}', p.pages),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: _pages(
                          'Correction · Bac ${p.year}',
                          p.correctionPages,
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      const Material(
                        color: Maquette.greyBg,
                        child: TabBar(
                          labelColor: Maquette.blue,
                          unselectedLabelColor: Maquette.grey,
                          indicatorColor: Maquette.blue,
                          indicatorSize: TabBarIndicatorSize.tab,
                          tabs: [
                            Tab(text: 'Épreuve'),
                            Tab(text: 'Correction'),
                          ],
                        ),
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _pages('Épreuve · Bac ${p.year}', p.pages),
                            p.hasCorrection
                                ? _pages(
                                    'Correction · Bac ${p.year}',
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
