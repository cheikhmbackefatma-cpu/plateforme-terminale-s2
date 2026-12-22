import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/exercise_repository.dart';
import '../../../domain/exercise.dart';
import '../../desktop.dart';
import '../../widgets/common.dart';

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
  late Future<List<ExerciseSummary>> _future = _fetch();

  Future<List<ExerciseSummary>> _fetch() async {
    _chapters = await widget.repo.chapters();
    return widget.repo.list(
      chapterId: _chapterId,
      status: _status,
      archived: _archives,
    );
  }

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

  Widget _table(List<ExerciseSummary> list) => DesktopTable(
    columns: const [
      ('Exercice', 6),
      ('Chapitre', 4),
      ('Contenu', 3),
      ('Niveau', 2),
      ('État', 2),
    ],
    rows: [
      for (final e in list)
        (
          onTap: () => _open('/prof/exercices/${e.id}'),
          cells: [
            Text(
              e.title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            Text(_chapterTitle(e.chapterId)),
            Text(
              [
                e.isPdfOnly
                    ? 'PDF · ${e.pageCount} page(s)'
                    : '${e.questionCount} question(s)',
                if (e.source == 'ia') 'IA',
                if (!e.practice) 'évaluations seulement',
              ].join(' · '),
            ),
            Text(['Facile', 'Moyen', 'Difficile'][e.difficulty - 1]),
            e.status == ExerciseStatus.publie
                ? const StatusTag.ok('Publié')
                : const StatusTag.todo('Brouillon'),
            Align(alignment: Alignment.centerRight, child: _actions(e)),
          ],
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final side = desktop ? desktopMargin : 16.0;
    // Ordinateur : boutons côte à côte, à la largeur de leur texte.
    final buttons = desktop
        ? FilledButton.styleFrom(minimumSize: const Size(0, 44))
        : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(_archives ? 'Exercices archivés' : 'Banque d\'exercices'),
        actions: [
          if (desktop && !_archives)
            HeaderButton(
              icon: Icons.add,
              label: 'Nouvel exercice',
              onPressed: () => _open('/prof/exercices/nouveau'),
            ),
        ],
      ),
      body: FutureBuilder<List<ExerciseSummary>>(
        future: _future,
        builder: (context, snap) {
          final filters = Padding(
            padding: EdgeInsets.fromLTRB(side, 16, side, 0),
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
                    _archives = s.first;
                    _reload();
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
                    _chapterId = v;
                    _reload();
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
                    _status = s.first;
                    _reload();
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
          final list = snap.data!;
          return ListView(
            children: [
              filters,
              if (!_archives)
                Padding(
                  padding: EdgeInsets.fromLTRB(side, 12, side, 0),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        style: buttons,
                        icon: const Icon(Icons.auto_awesome),
                        label: const Text('Créer un QCM avec une IA'),
                        onPressed: () => _open('/prof/exercices/import'),
                      ),
                      FilledButton.tonalIcon(
                        style: buttons,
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
              if (desktop && list.isNotEmpty)
                Padding(
                  padding: EdgeInsets.fromLTRB(side, 18, side, 24),
                  child: _table(list),
                )
              else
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
