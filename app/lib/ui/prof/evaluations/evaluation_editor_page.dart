import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/class_repository.dart';
import '../../../data/evaluation_repository.dart';
import '../../../data/exercise_repository.dart';
import '../../../data/models.dart';
import '../../../domain/evaluation_package.dart';
import '../../../domain/exercise.dart';
import '../../../domain/paper.dart';
import '../../eleve/evaluations/evaluations_section.dart' show formatDate;
import '../../widgets/common.dart';

/// Composition d'une évaluation : classe, dates, durée, exercices, clé d'accès.
class EvaluationEditorPage extends StatefulWidget {
  const EvaluationEditorPage({
    super.key,
    required this.repo,
    required this.exercises,
    required this.classes,
    this.evaluationId,
  });

  final EvaluationRepository repo;
  final ExerciseRepository exercises;
  final ClassRepository classes;
  final String? evaluationId;

  @override
  State<EvaluationEditorPage> createState() => _EvaluationEditorPageState();
}

class _EvaluationEditorPageState extends State<EvaluationEditorPage> {
  String? _id;
  final _title = TextEditingController();
  final _code = TextEditingController(text: generateAccessCode());
  List<SchoolClass> _classList = [];
  List<ExerciseSummary> _bank = [];
  List<Chapter> _chapters = [];
  String? _classId;
  String _kind = 'evaluation';
  int _duration = 60;
  DateTime _opens = DateTime.now().add(const Duration(days: 1));
  DateTime _closes = DateTime.now().add(const Duration(days: 2));
  bool _shuffle = true;
  String _rule = 'soumettre';
  bool _paper = false;
  List<RubricCriterion> _rubric = defaultStudyRubric();
  final _selected = <String>[];

  /// Exercices proposés : la banque courante, plus les exercices archivés
  /// déjà choisis pour cette évaluation.
  Iterable<ExerciseSummary> get _choices =>
      _bank.where((e) => !e.archived || _selected.contains(e.id));
  bool _published = false;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _id = widget.evaluationId;
    _load();
  }

  Future<void> _load() async {
    try {
      _classList = await widget.classes.myClasses();
      _chapters = await widget.exercises.chapters();
      // Archives comprises : une évaluation existante peut en utiliser.
      _bank = await widget.exercises.list(
        status: ExerciseStatus.publie,
        archived: null,
      );
      _classId = _classList.firstOrNull?.id;
      if (_id != null) {
        final e = await widget.repo.get(_id!);
        _title.text = e.title;
        _classId = e.classId;
        _kind = e.kind;
        _duration = e.durationMinutes;
        _opens = e.opensAt;
        _closes = e.closesAt;
        _shuffle = e.shuffle;
        _rule = e.networkRule;
        _published = e.published;
        _paper = e.hasPaper;
        if (e.rubric.isNotEmpty) _rubric = [...e.rubric];
        _code.text = await widget.repo.accessCode(_id!) ?? _code.text;
        _selected.addAll(await widget.repo.exerciseIds(_id!));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d == null || !mounted) return null;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  String? _problem() {
    if (_title.text.trim().isEmpty) return 'Donnez un titre.';
    if (_classId == null) return 'Créez d\'abord une classe.';
    if (!_closes.isAfter(_opens)) {
      return 'La fermeture doit suivre l\'ouverture.';
    }
    if (normalizeAccessCode(_code.text).length < 6) {
      return 'La clé d\'accès doit avoir au moins 6 caractères.';
    }
    if (!_paper && _bank.any((e) => e.isPdfOnly && _selected.contains(e.id))) {
      return 'Un exercice PDF se rédige sur papier : activez la partie '
          'rédigée sur papier et sa grille.';
    }
    if (_paper) {
      if (_rubric.isEmpty) return 'Ajoutez au moins un critère à la grille.';
      if (_rubric.any((r) => r.label.trim().isEmpty || r.points <= 0)) {
        return 'Chaque critère doit avoir un intitulé et des points.';
      }
    }
    return null;
  }

  Future<void> _save({required bool publish}) async {
    final problem =
        _problem() ??
        (publish && _selected.isEmpty
            ? 'Choisissez au moins un exercice.'
            : null);
    if (problem != null) {
      showInfo(context, problem);
      return;
    }
    setState(() => _busy = true);
    try {
      _id = await widget.repo.save(
        id: _id,
        classId: _classId!,
        title: _title.text,
        kind: _kind,
        durationMinutes: _duration,
        opensAt: _opens,
        closesAt: _closes,
        shuffle: _shuffle,
        networkRule: _rule,
        accessCode: _code.text,
        paperPoints: _paper ? _paperTotal : 0,
        rubric: _paper ? _rubric : const [],
      );
      if (publish) {
        final info = await widget.repo.get(_id!);
        final firstPublish = !_published;
        final size = await widget.repo.publish(info, _selected, _code.text);
        _published = true;
        final notified =
            firstPublish && await widget.repo.notifyStudents(info.id);
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Évaluation publiée'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Les élèves peuvent la télécharger dès maintenant '
                    '(${(size / 1024).ceil()} Ko). Donnez-leur la clé d\'accès '
                    'le jour de l\'épreuve, en classe :',
                  ),
                  if (notified)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        '🔔 Les élèves de la classe ont reçu une notification.',
                      ),
                    ),
                  const SizedBox(height: 12),
                  SelectableText(
                    normalizeAccessCode(_code.text),
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(letterSpacing: 4),
                  ),
                ],
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Compris'),
                ),
              ],
            ),
          );
        }
      } else if (mounted) {
        showInfo(context, 'Évaluation enregistrée');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  double get _paperTotal => _rubric.fold(0, (s, r) => s + r.points);

  Future<void> _editCriterion([RubricCriterion? c]) async {
    final label = TextEditingController(text: c?.label ?? '');
    final points = TextEditingController(
      text: c == null ? '2' : formatPoints(c.points),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(c == null ? 'Nouveau critère' : 'Critère'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: label,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Intitulé'),
            ),
            TextField(
              controller: points,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Points'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final p = double.tryParse(points.text.replaceAll(',', '.')) ?? 0;
    setState(() {
      if (c == null) {
        _rubric.add(
          RubricCriterion(
            id: 'c${DateTime.now().microsecondsSinceEpoch}',
            label: label.text.trim(),
            points: p,
          ),
        );
      } else {
        c.label = label.text.trim();
        c.points = p;
      }
    });
  }

  Widget _paperSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Partie rédigée sur papier (étude de fonction)'),
          subtitle: const Text(
            'Après l\'épreuve, l\'élève photographie sa copie. '
            'Vous la corrigez avec la grille ci-dessous.',
          ),
          value: _paper,
          onChanged: (v) => setState(() => _paper = v),
        ),
        if (_paper) ...[
          for (final c in _rubric)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 16),
              title: Text(c.label),
              subtitle: Text('${formatPoints(c.points)} pt'),
              onTap: () => _editCriterion(c),
              trailing: IconButton(
                tooltip: 'Retirer',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _rubric.remove(c)),
              ),
            ),
          Row(
            children: [
              TextButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Ajouter un critère'),
                onPressed: () => _editCriterion(),
              ),
              const Spacer(),
              Text(
                'Total papier : ${formatPoints(_paperTotal)} pt',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(
        title: Text(_id == null ? 'Nouvelle évaluation' : 'Évaluation'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_published)
                      const Card(
                        child: ListTile(
                          leading: Icon(Icons.info_outline),
                          title: Text('Évaluation déjà publiée'),
                          subtitle: Text(
                            'Republier remplace le sujet téléchargé par les élèves, '
                            'tant qu\'aucune copie n\'est arrivée.',
                          ),
                        ),
                      ),
                    TextField(
                      controller: _title,
                      decoration: const InputDecoration(labelText: 'Titre'),
                    ),
                    gap,
                    Wrap(
                      spacing: 16,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        DropdownMenu<String>(
                          label: const Text('Classe'),
                          initialSelection: _classId,
                          dropdownMenuEntries: [
                            for (final c in _classList)
                              DropdownMenuEntry(value: c.id, label: c.name),
                          ],
                          onSelected: (v) => setState(() => _classId = v),
                        ),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'evaluation',
                              label: Text('Évaluation'),
                            ),
                            ButtonSegment(
                              value: 'epreuve_blanche',
                              label: Text('Épreuve blanche'),
                            ),
                          ],
                          selected: {_kind},
                          onSelectionChanged: (s) => setState(() {
                            _kind = s.first;
                            if (_kind == 'epreuve_blanche') _duration = 240;
                          }),
                        ),
                      ],
                    ),
                    gap,
                    Row(
                      children: [
                        const Text('Durée : '),
                        Expanded(
                          child: Slider(
                            value: _duration.toDouble(),
                            min: 10,
                            max: 300,
                            divisions: 58,
                            label: '$_duration min',
                            onChanged: (v) =>
                                setState(() => _duration = v.round()),
                          ),
                        ),
                        Text('$_duration min'),
                      ],
                    ),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          icon: const Icon(Icons.event),
                          label: Text('Ouverture : ${formatDate(_opens)}'),
                          onPressed: () async {
                            final d = await _pickDateTime(_opens);
                            if (d != null) setState(() => _opens = d);
                          },
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.event_busy),
                          label: Text('Fermeture : ${formatDate(_closes)}'),
                          onPressed: () async {
                            final d = await _pickDateTime(_closes);
                            if (d != null) setState(() => _closes = d);
                          },
                        ),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Mélanger les questions et les réponses',
                      ),
                      subtitle: const Text(
                        'Chaque élève a un ordre différent.',
                      ),
                      value: _shuffle,
                      onChanged: (v) => setState(() => _shuffle = v),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Si l\'élève réactive internet ou quitte l\'app',
                      ),
                      trailing: DropdownButton<String>(
                        value: _rule,
                        items: const [
                          DropdownMenuItem(
                            value: 'soumettre',
                            child: Text('Rendre la copie'),
                          ),
                          DropdownMenuItem(
                            value: 'suspendre',
                            child: Text('Suspendre l\'épreuve'),
                          ),
                          DropdownMenuItem(
                            value: 'signaler',
                            child: Text('Signaler seulement'),
                          ),
                        ],
                        onChanged: (v) => setState(() => _rule = v ?? _rule),
                      ),
                    ),
                    gap,
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _code,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Clé d\'accès',
                              helperText:
                                  'À donner aux élèves au début de l\'épreuve.',
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Nouvelle clé',
                          icon: const Icon(Icons.refresh),
                          onPressed: () =>
                              setState(() => _code.text = generateAccessCode()),
                        ),
                        IconButton(
                          tooltip: 'Copier',
                          icon: const Icon(Icons.copy),
                          onPressed: () => Clipboard.setData(
                            ClipboardData(
                              text: normalizeAccessCode(_code.text),
                            ),
                          ),
                        ),
                      ],
                    ),
                    _paperSection(context),
                    const SizedBox(height: 24),
                    Text(
                      'Exercices (${_selected.length} choisis)',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (_choices.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Publiez d\'abord des exercices dans la banque.',
                        ),
                      ),
                    for (final c in _chapters)
                      if (_choices.any((e) => e.chapterId == c.id))
                        ExpansionTile(
                          title: Text(c.title),
                          initiallyExpanded: _choices.any(
                            (e) =>
                                e.chapterId == c.id && _selected.contains(e.id),
                          ),
                          children: [
                            for (final e in _choices.where(
                              (e) => e.chapterId == c.id,
                            ))
                              CheckboxListTile(
                                value: _selected.contains(e.id),
                                secondary: e.isPdfOnly
                                    ? const Icon(Icons.picture_as_pdf)
                                    : null,
                                title: Text(e.title),
                                subtitle: Text(
                                  [
                                    if (e.isPdfOnly)
                                      'PDF · ${e.pageCount} page(s) · réponse sur papier'
                                    else
                                      '${e.questionCount} question(s)',
                                    if (e.practice)
                                      'aussi en entraînement libre',
                                    if (e.archived) 'archivé',
                                  ].join(' · '),
                                ),
                                onChanged: (v) => setState(() {
                                  if (v != true) {
                                    _selected.remove(e.id);
                                    return;
                                  }
                                  _selected.add(e.id);
                                  // Un exercice PDF se rédige sur papier.
                                  if (e.isPdfOnly) _paper = true;
                                }),
                              ),
                          ],
                        ),
                    const SizedBox(height: 96),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: _loading
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _save(publish: false),
                        child: const Text('Enregistrer'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BusyButton(
                        busy: _busy,
                        label: _published ? 'Republier' : 'Publier',
                        onPressed: () => _save(publish: true),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
