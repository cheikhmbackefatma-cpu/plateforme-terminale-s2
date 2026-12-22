import 'package:flutter/foundation.dart' show listEquals;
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
import '../../desktop.dart';
import '../../desktop_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/maquette.dart';
import '../../widgets/math_text.dart';
import 'prevenir_whatsapp.dart';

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

  /// Durée tapée sur ordinateur (le téléphone garde le curseur).
  final _durationText = TextEditingController(text: '60');
  bool _durationOk = true;

  /// Ordinateur : recherche d'exercice et chapitres ouverts ou fermés à la main.
  String _search = '';
  final _chapterOpen = <int, bool>{};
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

  /// Retirée de la publication ; clé et exercices tels que les copies les ont.
  bool _withdrawn = false;
  String _savedCode = '';
  List<String> _savedExercises = const [];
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
        _setDuration(e.durationMinutes);
        _opens = e.opensAt;
        _closes = e.closesAt;
        _shuffle = e.shuffle;
        _rule = e.networkRule;
        _published = e.published;
        _withdrawn = e.withdrawn;
        _paper = e.hasPaper;
        if (e.rubric.isNotEmpty) _rubric = [...e.rubric];
        _code.text = await widget.repo.accessCode(_id!) ?? _code.text;
        _selected.addAll(await widget.repo.exerciseIds(_id!));
        _savedCode = normalizeAccessCode(_code.text);
        _savedExercises = [..._selected];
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
    if (!_durationOk) return 'La durée va de 10 à 300 minutes.';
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
      // Retirée après des copies : le sujet et la clé restent les mêmes.
      final restore =
          publish && _withdrawn && await widget.repo.hasAttempts(_id!);
      if (restore &&
          (normalizeAccessCode(_code.text) != _savedCode ||
              !listEquals(_selected, _savedExercises))) {
        if (mounted) {
          showInfo(
            context,
            'Des copies ont déjà été reçues : gardez la même clé d\'accès et '
            'les mêmes exercices.',
          );
        }
        return;
      }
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
      if (restore) {
        await widget.repo.restore(await widget.repo.get(_id!));
        _withdrawn = false;
        if (mounted) showInfo(context, 'Évaluation remise en publication.');
      } else if (publish) {
        final info = await widget.repo.get(_id!);
        final firstPublish = !_published;
        final size = await widget.repo.publish(info, _selected, _code.text);
        _published = true;
        _withdrawn = false;
        // null = pas de notification à envoyer (republication) ou envoi réussi.
        final notifyError =
            firstPublish ? await widget.repo.notifyStudents(info.id) : null;
        final notified = firstPublish && notifyError == null;
        final canNotify = !info.isClosed(DateTime.now());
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
                  if (notifyError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SelectableText(
                        '⚠️ Notification non envoyée : $notifyError',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  SelectableText(
                    normalizeAccessCode(_code.text),
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(letterSpacing: 4),
                  ),
                  if (canNotify) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Prévenez la classe : le message WhatsApp est déjà '
                      'écrit, sans la clé. Au début de l\'épreuve, envoyez la '
                      'clé depuis la liste des évaluations (les trois points).',
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Compris'),
                ),
                if (canNotify)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    icon: const Icon(Icons.chat, size: 20),
                    label: const Text('Prévenir sur WhatsApp'),
                    onPressed: () => prevenirSurWhatsApp(context, info),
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

  String get _publishLabel => _withdrawn
      ? 'Remettre en publication'
      : _published
      ? 'Republier'
      : 'Publier';

  (String, String) get _notice => _withdrawn
      ? (
          'Évaluation retirée',
          'Elle n\'est plus proposée aux élèves qui ne l\'ont pas faite. Les '
              'copies et les notes sont gardées.',
        )
      : (
          'Évaluation déjà publiée',
          'Republier remplace le sujet téléchargé par les élèves, tant '
              'qu\'aucune copie n\'est arrivée.',
        );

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

  Widget _kindPicker() => SegmentedButton<String>(
    segments: const [
      ButtonSegment(value: 'evaluation', label: Text('Évaluation')),
      ButtonSegment(value: 'epreuve_blanche', label: Text('Épreuve blanche')),
    ],
    selected: {_kind},
    onSelectionChanged: (s) => setState(() {
      _kind = s.first;
      if (_kind == 'epreuve_blanche') _setDuration(240);
    }),
  );

  static const _ruleItems = [
    DropdownMenuItem(value: 'soumettre', child: Text('Rendre la copie')),
    DropdownMenuItem(value: 'suspendre', child: Text('Suspendre l\'épreuve')),
    DropdownMenuItem(value: 'signaler', child: Text('Signaler seulement')),
  ];

  Widget _ruleMenu() => DropdownButton<String>(
    value: _rule,
    items: _ruleItems,
    onChanged: (v) => setState(() => _rule = v ?? _rule),
  );

  Widget _codeRow() => Row(
    children: [
      Expanded(
        child: TextField(
          controller: _code,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Clé d\'accès',
            helperText: 'À donner aux élèves au début de l\'épreuve.',
          ),
        ),
      ),
      IconButton(
        tooltip: 'Nouvelle clé',
        icon: const Icon(Icons.refresh),
        onPressed: () => setState(() => _code.text = generateAccessCode()),
      ),
      IconButton(
        tooltip: 'Copier',
        icon: const Icon(Icons.copy),
        onPressed: () => Clipboard.setData(
          ClipboardData(text: normalizeAccessCode(_code.text)),
        ),
      ),
    ],
  );

  void _toggle(ExerciseSummary e, bool on) => setState(() {
    if (!on) {
      _selected.remove(e.id);
      return;
    }
    _selected.add(e.id);
    // Un exercice PDF se rédige sur papier.
    if (e.isPdfOnly) _paper = true;
  });

  List<Widget> _exerciseList() => [
    if (_choices.isEmpty)
      const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Publiez d\'abord des exercices dans la banque.'),
      ),
    for (final c in _chapters)
      if (_choices.any((e) => e.chapterId == c.id))
        ExpansionTile(
          title: Text(c.title),
          initiallyExpanded: _choices.any(
            (e) => e.chapterId == c.id && _selected.contains(e.id),
          ),
          children: [
            for (final e in _choices.where((e) => e.chapterId == c.id))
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
                    if (e.practice) 'aussi en entraînement libre',
                    if (e.archived) 'archivé',
                  ].join(' · '),
                ),
                onChanged: (v) => _toggle(e, v == true),
              ),
          ],
        ),
  ];

  static const _choixDuree = [30, 60, 120, 240];

  /// Ordinateur : le sujet et ses réglages, avec un résumé toujours visible.
  Widget _desktop(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(desktopMargin, 24, 20, 32),
          children: [
            if (_published)
              NoticeBox(
                accent: Maquette.orange,
                margin: const EdgeInsets.only(bottom: 18),
                child: Text('${_notice.$1}. ${_notice.$2}'),
              ),
            _infoPanel(),
            const SizedBox(height: 18),
            _exercisePanel(),
            const SizedBox(height: 18),
            _rulesPanel(context),
          ],
        ),
      ),
      SizedBox(
        width: 320,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(0, 24, desktopMargin, 32),
          children: [_summary()],
        ),
      ),
    ],
  );

  static String _jour(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} à '
        '${two(d.hour)}h${two(d.minute)}';
  }

  Widget _dateField(String label, DateTime value, ValueChanged<DateTime> set) =>
      Labeled(
        label,
        child: InkWell(
          borderRadius: desktopRadius,
          onTap: () async {
            final d = await _pickDateTime(value);
            if (d != null) setState(() => set(d));
          },
          child: InputDecorator(
            decoration: const InputDecoration(
              suffixIcon: Icon(Icons.calendar_today, size: 18),
              suffixIconConstraints: BoxConstraints(minWidth: 40),
            ),
            child: Text(_jour(value)),
          ),
        ),
      );

  Widget _infoPanel() {
    const gap = SizedBox(height: 18);
    const space = SizedBox(width: 16);
    return DesktopPanel(
      children: [
        const PanelTitle('Informations générales'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Labeled(
                'Titre',
                child: TextField(
                  controller: _title,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Exemple : Devoir n°3 – Suites',
                  ),
                ),
              ),
            ),
            space,
            Expanded(
              flex: 2,
              child: Labeled(
                'Classe',
                child: DropdownButtonFormField<String>(
                  initialValue: _classId,
                  isExpanded: true,
                  items: [
                    for (final c in _classList)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _classId = v),
                ),
              ),
            ),
          ],
        ),
        gap,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Labeled('Type', child: _kindPicker())),
            space,
            Expanded(
              child: Labeled(
                'Durée',
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('duree'),
                        controller: _durationText,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          suffixText: 'minutes',
                          errorText: _durationOk ? null : '10 à 300',
                        ),
                        onChanged: (v) => setState(() {
                          final n = int.tryParse(v) ?? 0;
                          _durationOk = n >= 10 && n <= 300;
                          if (_durationOk) _duration = n;
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PopupMenuButton<int>(
                      tooltip: 'Durées courantes',
                      icon: const Icon(Icons.schedule),
                      onSelected: (m) => setState(() => _setDuration(m)),
                      itemBuilder: (_) => [
                        for (final m in _choixDuree)
                          PopupMenuItem(value: m, child: Text(dureeEpreuve(m))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        gap,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _dateField('Ouverture', _opens, (d) => _opens = d)),
            space,
            Expanded(
              child: _dateField('Fermeture', _closes, (d) => _closes = d),
            ),
          ],
        ),
        gap,
        Labeled(
          'Clé d\'accès',
          child: TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(
              letterSpacing: 2,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              helperText: 'À donner aux élèves au début de l\'épreuve.',
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Copier',
                    icon: const Icon(Icons.copy, size: 19),
                    onPressed: () => Clipboard.setData(
                      ClipboardData(text: normalizeAccessCode(_code.text)),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Nouvelle clé',
                    icon: const Icon(Icons.refresh, size: 20),
                    onPressed: () =>
                        setState(() => _code.text = generateAccessCode()),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _exercisePanel() {
    final q = _search.trim().toLowerCase();
    final shown = _choices
        .where((e) => q.isEmpty || e.title.toLowerCase().contains(q))
        .toList();
    const line = Divider(height: 1, color: Color(0xFFE6EAF3));
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        side: desktopLine,
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Exercices du sujet',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                SearchBox(
                  hint: 'Rechercher un exercice',
                  onChanged: (v) => setState(() => _search = v),
                ),
              ],
            ),
          ),
          if (shown.isEmpty) ...[
            line,
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _choices.isEmpty
                    ? 'Publiez d\'abord des exercices dans la banque.'
                    : 'Aucun exercice ne correspond.',
                style: const TextStyle(color: Maquette.grey),
              ),
            ),
          ],
          for (final c in _chapters)
            if (shown.where((e) => e.chapterId == c.id).toList() case final list
                when list.isNotEmpty) ...[
              line,
              _chapterHeader(c, list, open: q.isNotEmpty || _isOpen(c.id)),
              if (q.isNotEmpty || _isOpen(c.id))
                for (final e in list) ...[line, _exerciseRow(e)],
            ],
        ],
      ),
    );
  }

  /// Au départ, seuls les chapitres déjà utilisés sont ouverts.
  bool _isOpen(int chapterId) =>
      _chapterOpen[chapterId] ??
      _choices.any((e) => e.chapterId == chapterId && _selected.contains(e.id));

  Widget _chapterHeader(
    Chapter c,
    List<ExerciseSummary> list, {
    required bool open,
  }) {
    final n = list.where((e) => _selected.contains(e.id)).length;
    return Material(
      color: Maquette.greyBg,
      child: InkWell(
        onTap: () => setState(() => _chapterOpen[c.id] = !_isOpen(c.id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 20, 11),
          child: Row(
            children: [
              Icon(
                open ? Icons.expand_more : Icons.chevron_right,
                size: 20,
                color: Maquette.grey,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  c.title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (n > 0) ...[
                StatusTag.neutral(compte(n, 'choisi')),
                const SizedBox(width: 12),
              ],
              Text(
                compte(list.length, 'exercice'),
                style: const TextStyle(fontSize: 13, color: Maquette.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _exerciseRow(ExerciseSummary e) {
    final on = _selected.contains(e.id);
    return Material(
      color: on ? const Color(0xFFF6F8FE) : Colors.white,
      child: InkWell(
        onTap: () => _toggle(e, !on),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 20, 4),
          child: Row(
            children: [
              Checkbox(value: on, onChanged: (v) => _toggle(e, v == true)),
              const SizedBox(width: 4),
              Expanded(
                child: MathTitle(
                  e.title,
                  style: const TextStyle(fontSize: 14.5),
                ),
              ),
              if (e.archived) ...[
                const SizedBox(width: 12),
                const StatusTag.neutral('Archivé'),
              ],
              if (e.practice) ...[
                const SizedBox(width: 12),
                const Tooltip(
                  message:
                      'Cet exercice est aussi en entraînement libre : les '
                      'élèves peuvent le voir avant l\'épreuve.',
                  child: StatusTag.todo('Déjà visible des élèves'),
                ),
              ],
              const SizedBox(width: 16),
              SizedBox(
                width: 92,
                child: Text(
                  e.isPdfOnly
                      ? 'PDF, ${compte(e.pageCount, 'page')}'
                      : compte(e.questionCount, 'question'),
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 13, color: Maquette.grey),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rulesPanel(BuildContext context) {
    const line = Divider(height: 1, color: Color(0xFFE6EAF3));
    return DesktopPanel(
      children: [
        const PanelTitle('Déroulement'),
        SettingRow(
          title: 'Mélanger les questions et les réponses',
          help: 'Chaque élève a un ordre différent.',
          control: Switch(
            value: _shuffle,
            onChanged: (v) => setState(() => _shuffle = v),
          ),
        ),
        line,
        SettingRow(
          title: 'Si l\'élève réactive internet ou quitte l\'application',
          help: 'L\'incident est toujours signalé dans sa copie.',
          control: SizedBox(
            width: 210,
            child: DropdownButtonFormField<String>(
              initialValue: _rule,
              isExpanded: true,
              items: _ruleItems,
              onChanged: (v) => setState(() => _rule = v ?? _rule),
            ),
          ),
        ),
        line,
        SettingRow(
          title: 'Partie rédigée sur papier',
          help:
              'Après l\'épreuve, l\'élève photographie sa copie. Vous la '
              'corrigez avec une grille.',
          control: Switch(
            value: _paper,
            onChanged: (v) => setState(() => _paper = v),
          ),
        ),
        if (_paper) ...[const SizedBox(height: 6), _rubricTable()],
      ],
    );
  }

  Widget _rubricTable() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_rubric.isNotEmpty)
        DesktopTable(
          columns: const [('Critère de la grille', 6), ('Points', 2)],
          rows: [
            for (final c in _rubric)
              (
                onTap: () => _editCriterion(c),
                cells: [Text(c.label), Text(formatPoints(c.points))],
              ),
          ],
          actions: [
            for (final c in _rubric)
              IconButton(
                tooltip: 'Retirer',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => setState(() => _rubric.remove(c)),
              ),
          ],
        ),
      const SizedBox(height: 12),
      Row(
        children: [
          ToolbarButton(
            icon: Icons.add,
            label: 'Ajouter un critère',
            onPressed: _editCriterion,
          ),
          const Spacer(),
          Text(
            'Total : ${formatPoints(_paperTotal)} '
            '${_paperTotal >= 2 ? 'points' : 'point'}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ],
  );

  Widget _summary() {
    final chosen = _choices.where((e) => _selected.contains(e.id)).toList();
    final questions = chosen.fold(0, (n, e) => n + e.questionCount);
    final practice = chosen.where((e) => e.practice).length;
    final problem =
        _problem() ??
        (_selected.isEmpty ? 'Choisissez au moins un exercice.' : null);
    final classe = _classList.where((c) => c.id == _classId).firstOrNull?.name;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Maquette.grey)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    return DesktopPanel(
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Résumé',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
            _withdrawn
                ? const StatusTag.off('Retirée')
                : _published
                ? const StatusTag.ok('Publiée')
                : const StatusTag.neutral('Brouillon'),
          ],
        ),
        const SizedBox(height: 10),
        row('Classe', classe ?? '—'),
        row('Exercices', '${chosen.length}'),
        row('Questions', '$questions'),
        if (_paper) row('Partie papier', '${formatPoints(_paperTotal)} pts'),
        row('Durée', _durationOk ? dureeEpreuve(_duration) : '—'),
        row('Ouverture', _jour(_opens)),
        row('Fermeture', _jour(_closes)),
        const SizedBox(height: 12),
        NoticeBox(
          color: problem == null ? Maquette.greenBg : Maquette.orangeBg,
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                problem == null ? Icons.check_circle : Icons.info_outline,
                size: 19,
                color: problem == null
                    ? const Color(0xFF2E7D32)
                    : const Color(0xFFB85200),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  problem ??
                      (_withdrawn
                          ? 'Prête à remettre en publication.'
                          : _published
                          ? 'Prête à republier.'
                          : 'Prête à publier.'),
                ),
              ),
            ],
          ),
        ),
        if (practice > 0) ...[
          const SizedBox(height: 10),
          Text(
            practice == 1
                ? '1 exercice choisi est déjà visible des élèves en '
                      'entraînement libre.'
                : '$practice exercices choisis sont déjà visibles des élèves '
                      'en entraînement libre.',
            style: const TextStyle(fontSize: 13, color: Color(0xFFB85200)),
          ),
        ],
      ],
    );
  }

  void _setDuration(int minutes) {
    _duration = minutes;
    _durationText.text = '$minutes';
    _durationOk = true;
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    final desktop = isDesktop(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_id == null ? 'Nouvelle évaluation' : 'Évaluation'),
        actions: [
          if (desktop && !_loading)
            EditorActions(
              busy: _busy,
              saveLabel: 'Enregistrer',
              publishLabel: _publishLabel,
              onSave: () => _save(publish: false),
              onPublish: () => _save(publish: true),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : desktop
          ? _desktop(context)
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_published)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.info_outline),
                          title: Text(_notice.$1),
                          subtitle: Text(_notice.$2),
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
                        _kindPicker(),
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
                                setState(() => _setDuration(v.round())),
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
                      trailing: _ruleMenu(),
                    ),
                    gap,
                    _codeRow(),
                    _paperSection(context),
                    const SizedBox(height: 24),
                    Text(
                      'Exercices (${_selected.length} choisis)',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    ..._exerciseList(),
                    const SizedBox(height: 96),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: _loading || desktop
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
                        label: _publishLabel,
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
