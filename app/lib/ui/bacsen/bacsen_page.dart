import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bac_repository.dart';
import '../../domain/bac_paper.dart';
import '../desktop.dart';
import '../eleve/eleve_widgets.dart';
import '../widgets/maquette.dart';

/// BacSen : épreuves du bac classées par année. L'élève les consulte ; le prof
/// ([isProf]) les publie, ajoute la correction, modifie ou supprime.
class BacsenPage extends StatefulWidget {
  const BacsenPage({super.key, required this.repo, this.isProf = false});

  final BacRepository repo;
  final bool isProf;

  @override
  State<BacsenPage> createState() => _BacsenPageState();
}

class _BacsenPageState extends State<BacsenPage> {
  late Future<(List<BacPaper>, bool)> _future = widget.repo.list();
  int? _year;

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
          'BacSen',
          widget.isProf
              ? 'Épreuves publiées aux élèves'
              : 'Les épreuves du bac, par année',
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
              label: 'Publier une épreuve',
              onPressed: () => _edit('/prof/bacsen/nouvelle'),
            ),
        ],
      ),
      body: FutureBuilder<(List<BacPaper>, bool)>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return MaquettePage(
              onRefresh: _reload,
              children: [_error(snap.error!)],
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
    if (e is BacsenNotInstalled) {
      return InfoCard(
        icon: Icons.construction,
        title: widget.isProf
            ? 'BacSen n\'est pas encore installé'
            : 'Les épreuves arrivent bientôt',
        subtitle: widget.isProf
            ? 'Collez le fichier bacsen.sql dans Supabase (SQL Editor), puis '
                  'actualisez cette page.'
            : 'Votre professeur prépare cette partie.',
      );
    }
    return const InfoCard(
      icon: Icons.cloud_off,
      title: 'Épreuves indisponibles hors ligne',
      subtitle: 'Connectez-vous une première fois avec internet pour les voir.',
    );
  }

  List<Widget> _content(List<BacPaper> papers, bool fromCache, bool desktop) {
    final groups = groupByYear(papers);
    final years = [for (final g in groups) g.year];
    final year = years.contains(_year) ? _year : null;
    return [
      if (widget.isProf && !desktop)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: FilledButton.icon(
            style: maquetteButton(Maquette.blue),
            icon: const Icon(Icons.add),
            label: const Text('Publier une épreuve'),
            onPressed: () => _edit('/prof/bacsen/nouvelle'),
          ),
        ),
      if (fromCache)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(
            'Hors ligne : seules les épreuves gardées sur l\'appareil '
            's\'ouvrent.',
          ),
        ),
      if (papers.isEmpty)
        InfoCard(
          icon: Icons.school,
          title: 'Aucune épreuve pour le moment',
          subtitle: widget.isProf
              ? 'Touchez « Publier une épreuve » pour ajouter la première.'
              : 'Elles apparaîtront ici dès leur publication.',
        ),
      if (years.length > 1)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final y in <int?>[null, ...years])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(y == null ? 'Toutes' : '$y'),
                    showCheckmark: false,
                    selectedColor: maquetteTint,
                    selected: year == y,
                    onSelected: (_) => setState(() => _year = y),
                  ),
                ),
            ],
          ),
        ),
      for (final g in groups)
        if (year == null || year == g.year) ...[
          SectionTitle('Bac ${g.year}'),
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

  Widget _card(BacPaper p) {
    final base = widget.isProf ? '/prof/bacsen' : '/eleve/bacsen';
    void read({bool correction = false}) =>
        context.push('$base/${p.id}${correction ? '?partie=correction' : ''}');
    return StudentCard(
      onTap: widget.isProf ? read : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardLine(
            leading: const IconTile(Icons.description_outlined),
            title: p.session.label,
            detail: '${p.subject} · Terminale S2',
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
                        const _Tag('Épreuve publiée', ok: true),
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
                    Expanded(child: PillButton('Épreuve', onPressed: read)),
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
