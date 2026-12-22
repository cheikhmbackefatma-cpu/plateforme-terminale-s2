import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/paper_repository.dart';
import '../../domain/bac_paper.dart';
import '../../domain/pdf_paper.dart';
import '../../domain/dev_paper.dart';
import '../desktop.dart';
import '../eleve/eleve_widgets.dart';
import '../widgets/maquette.dart';

/// Sujets d'une partie ([area]), classés en groupes. L'élève les consulte ; le
/// prof ([isProf]) les publie, ajoute la correction, modifie ou supprime.
class PaperListPage<T extends PdfPaper> extends StatefulWidget {
  const PaperListPage({
    super.key,
    required this.repo,
    required this.area,
    this.isProf = false,
  });

  final PaperRepository<T> repo;
  final PaperArea<T> area;
  final bool isProf;

  @override
  State<PaperListPage<T>> createState() => _PaperListPageState<T>();
}

class _PaperListPageState<T extends PdfPaper> extends State<PaperListPage<T>> {
  PaperArea<T> get _area => widget.area;
  String get _base => '${widget.isProf ? '/prof' : '/eleve'}/${_area.path}';

  late Future<(List<T>, bool)> _future = widget.repo.list();
  String? _filter;

  Future<void> _reload() async {
    final f = widget.repo.list();
    setState(() {
      _future = f;
    });
    // L'erreur éventuelle est affichée par le FutureBuilder.
    await f.then((_) {}, onError: (_) {});
  }

  Future<void> _edit(String route) async {
    await context.push(route);
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: TwoLineTitle(
          _area.name,
          widget.isProf ? _area.profSubtitle : _area.studentSubtitle,
        ),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
          if (desktop && widget.isProf)
            HeaderButton(
              icon: Icons.add,
              label: _area.publishTitle,
              onPressed: () => _edit('$_base/nouveau'),
            ),
        ],
      ),
      body: FutureBuilder<(List<T>, bool)>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return MaquettePage(
              onRefresh: _reload,
              children: [if (!desktop) _switch(), _error(snap.error!)],
            );
          }
          final (papers, fromCache) = snap.data!;
          return MaquettePage(
            onRefresh: _reload,
            wide: desktop,
            children: _content(papers, fromCache, desktop),
          );
        },
      ),
    );
  }

  Widget _error(Object e) {
    if (e is PapersNotInstalled) {
      return InfoCard(
        icon: Icons.construction,
        title: widget.isProf
            ? '${_area.name} n\'est pas encore installé'
            : _area.soon,
        subtitle: widget.isProf
            ? 'Collez le fichier ${_area.sqlFile} dans Supabase (SQL Editor), puis '
                  'actualisez cette page.'
            : 'Votre professeur prépare cette partie.',
      );
    }
    return InfoCard(
      icon: Icons.cloud_off,
      title: _area.offline,
      subtitle: 'Connectez-vous une première fois avec internet pour les voir.',
    );
  }

  List<Widget> _content(List<T> papers, bool fromCache, bool desktop) {
    final groups = _area.group(papers);
    final filters = [for (final g in groups) g.filter];
    final filter = filters.contains(_filter) ? _filter : null;
    return [
      if (!desktop) _switch(),
      if (widget.isProf && !desktop)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: FilledButton.icon(
            style: maquetteButton(Maquette.blue),
            icon: const Icon(Icons.add),
            label: Text(_area.publishTitle),
            onPressed: () => _edit('$_base/nouveau'),
          ),
        ),
      if (fromCache)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(_area.offlineNote),
        ),
      if (papers.isEmpty)
        InfoCard(
          icon: Icons.school,
          title: _area.empty,
          subtitle: widget.isProf
              ? 'Touchez « ${_area.publishTitle} » pour commencer.'
              : _area.emptyStudent,
        ),
      if (filters.length > 1)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in <String?>[null, ...filters])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f ?? _area.all),
                    showCheckmark: false,
                    selectedColor: maquetteTint,
                    selected: filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                ),
            ],
          ),
        ),
      for (final g in groups)
        if (filter == null || filter == g.filter) ...[
          if (g.title.isNotEmpty) SectionTitle(g.title),
          if (desktop)
            CardGrid(
              minWidth: 380,
              children: [for (final p in g.papers) _card(p)],
            )
          else
            for (final p in g.papers) _card(p),
        ],
    ];
  }

  /// Sur téléphone, les deux parties partagent un onglet du menu du bas ; sur
  /// ordinateur, chacune a sa ligne dans le menu de gauche.
  Widget _switch() {
    final home = widget.isProf ? '/prof' : '/eleve';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        expandedInsets: EdgeInsets.zero,
        segments: [
          ButtonSegment(value: bacsenArea.path, label: Text(bacsenArea.name)),
          ButtonSegment(value: devsenArea.path, label: Text(devsenArea.name)),
        ],
        selected: {_area.path},
        onSelectionChanged: (s) => context.go('$home/${s.single}'),
      ),
    );
  }

  Widget _card(T p) {
    final base = _base;
    void read({bool correction = false}) =>
        context.push('$base/${p.id}${correction ? '?partie=correction' : ''}');
    return StudentCard(
      onTap: widget.isProf ? read : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardLine(
            leading: const IconTile(Icons.description_outlined),
            title: p.cardTitle,
            detail: p.cardDetail,
            trailing: widget.isProf ? cardChevron : null,
          ),
          const SizedBox(height: 12),
          widget.isProf
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _Tag(_area.publishedTag, ok: true),
                        p.hasCorrection
                            ? const _Tag('Correction publiée', ok: true)
                            : const _Tag('Correction manquante', ok: false),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!p.hasCorrection)
                          PillButton(
                            'Ajouter la correction',
                            onPressed: () => _edit('$base/${p.id}/modifier'),
                          ),
                        PillButton(
                          'Modifier',
                          tonal: true,
                          onPressed: () => _edit('$base/${p.id}/modifier'),
                        ),
                      ],
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: PillButton(_area.paperTitle, onPressed: read),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PillButton(
                        p.hasCorrection ? 'Correction' : 'Correction à venir',
                        tonal: true,
                        onPressed: p.hasCorrection
                            ? () => read(correction: true)
                            : null,
                      ),
                    ),
                  ],
                ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, {required this.ok});
  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: ok ? const Color(0xFFCDEBCF) : const Color(0xFFFCE3B6),
      borderRadius: BorderRadius.circular(7),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        color: ok ? const Color(0xFF1B5E20) : const Color(0xFF7A3D00),
      ),
    ),
  );
}
