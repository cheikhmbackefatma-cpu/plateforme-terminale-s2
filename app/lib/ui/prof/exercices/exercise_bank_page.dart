import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/exercise_repository.dart';
import '../../../domain/exercise.dart';
import '../../desktop.dart';
import '../../desktop_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/maquette.dart';
import '../../widgets/math_text.dart';

/// Banque d'exercices du prof, filtrée par chapitre et par statut.
class ExerciseBankPage extends StatefulWidget {
  const ExerciseBankPage({super.key, required this.repo});

  final ExerciseRepository repo;

  @override
  State<ExerciseBankPage> createState() => _ExerciseBankPageState();
}

class _ExerciseBankPageState extends State<ExerciseBankPage> {
  List<Chapter> _chapters = [];
  int? _chapterId;
  ExerciseStatus? _status;
  bool _archives = false;

  /// Recherche par titre (ordinateur).
  String _search = '';
  late Future<List<ExerciseSummary>> _future = _fetch();

  Future<List<ExerciseSummary>> _fetch() async {
    _chapters = await widget.repo.chapters();
    // Toute la banque d'un coup : filtres et nombres sont immédiats.
    return widget.repo.list(archived: null);
  }

  bool _visible(ExerciseSummary e) =>
      e.archived == _archives &&
      (_chapterId == null || e.chapterId == _chapterId) &&
      (_status == null || e.status == _status);

  void _reload() => setState(() => _future = _fetch());

  String _chapterTitle(int id) =>
      _chapters.where((c) => c.id == id).firstOrNull?.title ?? '';

  Future<void> _delete(ExerciseSummary e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Supprimer « ${e.title} » ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.repo.delete(e.id);
      _reload();
    } catch (err) {
      if (mounted) showError(context, err);
    }
  }

  Future<void> _setArchived(ExerciseSummary e, bool archived) async {
    try {
      await widget.repo.setArchived(e.id, archived);
      if (mounted) {
        showInfo(
          context,
          archived
              ? '« ${e.title} » rangé dans les archives.'
              : '« ${e.title} » remis dans la banque.',
        );
      }
      _reload();
    } catch (err) {
      if (mounted) showError(context, err);
    }
  }

  Future<void> _open(String route) async {
    await context.push(route);
    _reload();
  }

  Widget _actions(ExerciseSummary e) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: e.archived
            ? 'Remettre dans la banque'
            : 'Archiver (exercice déjà traité)',
        icon: Icon(e.archived ? Icons.unarchive : Icons.archive_outlined),
        onPressed: () => _setArchived(e, !e.archived),
      ),
      IconButton(
        tooltip: 'Supprimer',
        icon: const Icon(Icons.delete_outline),
        onPressed: () => _delete(e),
      ),
    ],
  );

  Widget _menu(ExerciseSummary e) => PopupMenuButton<VoidCallback>(
    tooltip: 'Actions',
    color: Colors.white,
    icon: const Icon(Icons.more_vert, color: Maquette.grey),
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      _item(Icons.edit_outlined, 'Modifier', () => _openExercise(e)),
      _item(
        e.archived ? Icons.unarchive_outlined : Icons.archive_outlined,
        e.archived ? 'Remettre dans la banque' : 'Archiver',
        () => _setArchived(e, !e.archived),
      ),
      const PopupMenuDivider(),
      _item(
        Icons.delete_outline,
        'Supprimer',
        () => _delete(e),
        color: Maquette.red,
      ),
    ],
  );

  PopupMenuItem<VoidCallback> _item(
    IconData icon,
    String label,
    VoidCallback action, {
    Color? color,
  }) => PopupMenuItem(
    value: action,
    child: Row(
      children: [
        Icon(icon, size: 20, color: color ?? Maquette.blue),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(color: color)),
      ],
    ),
  );

  void _openExercise(ExerciseSummary e) => _open('/prof/exercices/${e.id}');

  Widget _table(List<ExerciseSummary> list) => DesktopTable(
    scrollable: true,
    columns: const [
      ('Exercice', 7),
      ('Chapitre', 4),
      ('Contenu', 3),
      ('Niveau', 3),
      ('État', 2),
    ],
    rows: [
      for (final e in list)
        (
          onTap: () => _openExercise(e),
          cells: [
            Row(
              children: [
                RowBadge(
                  round: false,
                  icon: e.isPdfOnly ? Icons.picture_as_pdf : Icons.checklist,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MathTitle(
                        e.title,
                        style: DefaultTextStyle.of(context).style.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (e.source == 'ia' || !e.practice)
                        Text(
                          [
                            if (e.source == 'ia') 'Créé avec l\'IA',
                            if (!e.practice) 'Évaluations seulement',
                          ].join(' · '),
                          style: const TextStyle(
                            fontSize: 13,
                            color: Maquette.grey,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            Text(_chapterTitle(e.chapterId)),
            Text(
              e.isPdfOnly
                  ? 'PDF, ${compte(e.pageCount, 'page')}'
                  : compte(e.questionCount, 'question'),
            ),
            _Level(e.difficulty),
            e.status == ExerciseStatus.publie
                ? const StatusTag.ok('Publié')
                : const StatusTag.todo('Brouillon'),
          ],
        ),
    ],
    actions: [for (final e in list) _menu(e)],
  );

  Widget _desktop(AsyncSnapshot<List<ExerciseSummary>> snap) {
    if (snap.hasError) return Center(child: Text('Erreur : ${snap.error}'));
    // Pendant une actualisation, le tableau précédent reste affiché.
    if (!snap.hasData) return const Center(child: CircularProgressIndicator());
    final all = snap.data!
        .where((e) => _chapterId == null || e.chapterId == _chapterId)
        .where((e) => e.title.toLowerCase().contains(_search))
        .toList();
    final list = all.where(_visible).toList();
    int count(bool archives, [ExerciseStatus? status]) => all
        .where((e) => e.archived == archives)
        .where((e) => status == null || e.status == status)
        .length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        desktopMargin,
        20,
        desktopMargin,
        desktopMargin,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopToolbar(
            children: [
              SearchBox(
                hint: 'Rechercher un exercice',
                onChanged: (v) =>
                    setState(() => _search = v.trim().toLowerCase()),
              ),
              FilterMenu<int?>(
                icon: Icons.menu_book,
                value: _chapterId,
                items: [
                  (null, 'Tous les chapitres'),
                  for (final c in _chapters) (c.id, c.title),
                ],
                onChanged: (v) => setState(() => _chapterId = v),
              ),
              FilterTabs<(bool, ExerciseStatus?)>(
                value: (_archives, _archives ? null : _status),
                items: [
                  ((false, null), 'Tous', count(false)),
                  (
                    (false, ExerciseStatus.publie),
                    'Publiés',
                    count(false, ExerciseStatus.publie),
                  ),
                  (
                    (false, ExerciseStatus.brouillon),
                    'Brouillons',
                    count(false, ExerciseStatus.brouillon),
                  ),
                  ((true, null), 'Archives', count(true)),
                ],
                onChanged: (v) => setState(() {
                  _archives = v.$1;
                  _status = v.$2;
                }),
              ),
            ],
          ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(48),
              child: Text(
                snap.data!.isEmpty
                    ? 'Aucun exercice. Créez un QCM ou déposez un PDF.'
                    : 'Aucun exercice ne correspond.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Maquette.grey),
              ),
            )
          else
            Flexible(child: _table(list)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _archives && !desktop ? 'Exercices archivés' : 'Banque d\'exercices',
        ),
        actions: [
          if (desktop) ...[
            ToolbarButton(
              icon: Icons.auto_awesome,
              label: 'QCM avec une IA',
              onPressed: () => _open('/prof/exercices/import'),
            ),
            const SizedBox(width: 10),
            ToolbarButton(
              icon: Icons.picture_as_pdf,
              label: 'Exercice PDF',
              onPressed: () => _open('/prof/exercices/pdf'),
            ),
            HeaderButton(
              icon: Icons.add,
              label: 'Nouvel exercice',
              onPressed: () => _open('/prof/exercices/nouveau'),
            ),
          ],
        ],
      ),
      body: FutureBuilder<List<ExerciseSummary>>(
        future: _future,
        builder: (context, snap) {
          if (desktop) return _desktop(snap);
          final filters = Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.library_books),
                      label: Text('Banque'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.inventory_2),
                      label: Text('Archives'),
                    ),
                  ],
                  selected: {_archives},
                  onSelectionChanged: (s) {
                    setState(() => _archives = s.first);
                  },
                ),
                DropdownMenu<int?>(
                  label: const Text('Chapitre'),
                  initialSelection: _chapterId,
                  dropdownMenuEntries: [
                    const DropdownMenuEntry(value: null, label: 'Tous'),
                    for (final c in _chapters)
                      DropdownMenuEntry(value: c.id, label: c.title),
                  ],
                  onSelected: (v) {
                    setState(() => _chapterId = v);
                  },
                ),
                SegmentedButton<ExerciseStatus?>(
                  segments: const [
                    ButtonSegment(value: null, label: Text('Tous')),
                    ButtonSegment(
                      value: ExerciseStatus.brouillon,
                      label: Text('Brouillons'),
                    ),
                    ButtonSegment(
                      value: ExerciseStatus.publie,
                      label: Text('Publiés'),
                    ),
                  ],
                  selected: {_status},
                  onSelectionChanged: (s) {
                    setState(() => _status = s.first);
                  },
                ),
              ],
            ),
          );
          if (snap.connectionState != ConnectionState.done) {
            return Column(
              children: [
                filters,
                const Expanded(
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
            );
          }
          if (snap.hasError) {
            return Center(child: Text('Erreur : ${snap.error}'));
          }
          final list = snap.data!.where(_visible).toList();
          return ListView(
            children: [
              filters,
              if (!_archives)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.auto_awesome),
                        label: const Text('Créer un QCM avec une IA'),
                        onPressed: () => _open('/prof/exercices/import'),
                      ),
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.picture_as_pdf),
                        label: const Text('Déposer un exercice PDF'),
                        onPressed: () => _open('/prof/exercices/pdf'),
                      ),
                    ],
                  ),
                ),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    _archives
                        ? 'Aucun exercice archivé. Archivez les exercices déjà '
                              'traités pour alléger la banque.'
                        : 'Aucun exercice. Créez un QCM ou déposez un PDF.',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final e in list)
                ListTile(
                  leading: Icon(
                    e.isPdfOnly
                        ? Icons.picture_as_pdf
                        : e.status == ExerciseStatus.publie
                        ? Icons.check_circle
                        : Icons.edit_note,
                    color: e.status == ExerciseStatus.publie
                        ? Colors.green.shade700
                        : Colors.orange.shade800,
                  ),
                  title: Text(e.title),
                  subtitle: Text(
                    [
                      _chapterTitle(e.chapterId),
                      if (e.isPdfOnly)
                        'PDF · ${e.pageCount} page(s)'
                      else
                        '${e.questionCount} question(s)',
                      ['Facile', 'Moyen', 'Difficile'][e.difficulty - 1],
                      if (e.status == ExerciseStatus.brouillon) 'brouillon',
                      if (!e.practice) 'évaluations seulement',
                      if (e.source == 'ia') 'IA',
                    ].join(' · '),
                  ),
                  onTap: () => _open('/prof/exercices/${e.id}'),
                  trailing: _actions(e),
                ),
            ],
          );
        },
      ),
      floatingActionButton: _archives || desktop
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.add),
              label: const Text('Nouvel exercice'),
              onPressed: () => _open('/prof/exercices/nouveau'),
            ),
    );
  }
}

/// Niveau en trois traits, avec son nom.
class _Level extends StatelessWidget {
  const _Level(this.level);

  final int level;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 1; i <= 3; i++)
        Container(
          width: 5,
          height: 6.0 + 4 * i,
          margin: const EdgeInsets.only(right: 3),
          decoration: BoxDecoration(
            color: i <= level ? Maquette.blue : maquetteTint,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      const SizedBox(width: 7),
      Flexible(child: Text(['Facile', 'Moyen', 'Difficile'][level - 1])),
    ],
  );
}
