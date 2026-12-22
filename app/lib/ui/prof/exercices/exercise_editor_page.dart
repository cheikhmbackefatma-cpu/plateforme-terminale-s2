import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/exercise_repository.dart';
import '../../../domain/exercise.dart';
import '../../../domain/pdf_pages.dart';
import '../../../domain/paper.dart';
import '../../desktop.dart';
import '../../desktop_widgets.dart';
import '../../widgets/maquette.dart';
import '../../widgets/common.dart';
import '../../widgets/stored_image.dart';
import 'question_editor.dart';

/// Écran de relecture et d'édition d'un exercice (créé à la main ou par une IA).
/// Rien n'est publié sans que le prof ait vérifié chaque bonne réponse.
class ExerciseEditorPage extends StatefulWidget {
  const ExerciseEditorPage({
    super.key,
    required this.repo,
    this.exerciseId,
    this.draft,
    this.warnings = const [],
  });

  final ExerciseRepository repo;
  final String? exerciseId;
  final Exercise? draft;
  final List<String> warnings;

  @override
  State<ExerciseEditorPage> createState() => _ExerciseEditorPageState();
}

class _ExerciseEditorPageState extends State<ExerciseEditorPage> {
  Exercise? _exercise;
  List<Chapter> _chapters = [];
  bool _busy = false;
  bool _pdfBusy = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final chapters = await widget.repo.chapters();
      final exercise = widget.exerciseId != null
          ? await widget.repo.load(widget.exerciseId!)
          : widget.draft ??
                Exercise(
                  chapterId: Chapter.defaultId(chapters) ?? chapters.first.id,
                );
      setState(() {
        _chapters = chapters;
        _exercise = exercise;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _touch() => setState(() => _dirty = true);

  Future<void> _save({required bool publish}) async {
    final e = _exercise!;
    if (publish) {
      final problems = e.publishProblems();
      if (problems.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Publication impossible'),
            content: SingleChildScrollView(
              child: Text(problems.map((p) => '• $p').join('\n')),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Compris'),
              ),
            ],
          ),
        );
        return;
      }
    } else if (e.title.trim().isEmpty) {
      showInfo(context, 'Donnez un titre à l\'exercice.');
      return;
    }
    setState(() => _busy = true);
    try {
      e.id = await widget.repo.save(e, publish: publish);
      e.status = publish ? ExerciseStatus.publie : ExerciseStatus.brouillon;
      _dirty = false;
      if (mounted) {
        showInfo(context, publish ? 'Exercice publié' : 'Brouillon enregistré');
      }
    } catch (err) {
      if (mounted) showError(context, err);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addImage() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 80,
    );
    if (file == null) return;
    try {
      final path = await widget.repo.uploadImage(
        await file.readAsBytes(),
        file.name,
      );
      setState(() => _exercise!.images.add(path));
      _touch();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// Énoncé en PDF : chaque page devient une image de l'exercice, visible
  /// par les élèves et emportée dans le paquet hors ligne.
  Future<void> _addPdf() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    final file = picked.firstOrNull;
    if (file == null) return;
    setState(() => _pdfBusy = true);
    try {
      final bytes = await file.readAsBytes();
      final pages = await pdfToPageImages(bytes);
      if (pages.isEmpty) throw const FormatException('PDF vide ou illisible');
      final base = file.name.replaceAll(
        RegExp(r'\.pdf$', caseSensitive: false),
        '',
      );
      for (final (i, page) in pages.indexed) {
        final path = await widget.repo.uploadImage(
          page,
          '$base-page${i + 1}.jpg',
        );
        if (!mounted) return;
        setState(() => _exercise!.images.add(path));
      }
      _touch();
      if (mounted) {
        showInfo(
          context,
          pages.length >= maxPdfPages
              ? 'PDF ajouté : les $maxPdfPages premières pages seulement'
              : 'PDF ajouté : ${pages.length} page(s)',
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _pdfBusy = false);
    }
  }

  void _addQuestion(QuestionType type) {
    final q = Question(type: type);
    if (type.hasChoices) {
      q.choices = [
        for (final id in ['a', 'b', 'c', 'd']) Choice(id: id),
      ];
    }
    setState(() => _exercise!.questions.add(q));
    _touch();
  }

  Future<void> _deleteQuestion(Exercise e, Question q) async {
    // Une question encore vide part sans rien demander.
    if (q.prompt.trim().isNotEmpty) {
      final ok = await confirmAction(
        context,
        title: 'Supprimer la question ${e.questions.indexOf(q) + 1} ?',
        message: 'Son énoncé, ses réponses et son corrigé seront perdus.',
        action: 'Supprimer',
      );
      if (!ok || !mounted) return;
    }
    setState(() => e.questions.remove(q));
    _touch();
  }

  Widget _levelPicker(Exercise e) => SegmentedButton<int>(
    segments: const [
      ButtonSegment(value: 1, label: Text('Facile')),
      ButtonSegment(value: 2, label: Text('Moyen')),
      ButtonSegment(value: 3, label: Text('Difficile')),
    ],
    selected: {e.difficulty},
    onSelectionChanged: (s) {
      e.difficulty = s.first;
      _touch();
    },
  );

  Widget _practiceSwitch(Exercise e) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Disponible en entraînement libre'),
    subtitle: const Text(
      'Désactivez pour réserver l\'exercice aux évaluations '
      'notées (corrigés cachés aux élèves).',
    ),
    value: e.practice,
    onChanged: (v) {
      e.practice = v;
      _touch();
    },
  );

  Widget _attachments(Exercise e) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final img in e.images)
        Stack(
          children: [
            StoredImage(path: img, loader: widget.repo.image, height: 140),
            IconButton.filledTonal(
              tooltip: 'Retirer l\'image',
              icon: const Icon(Icons.close),
              onPressed: () {
                setState(() => e.images.remove(img));
                _touch();
              },
            ),
          ],
        ),
      OutlinedButton.icon(
        icon: const Icon(Icons.add_photo_alternate),
        label: const Text('Figure, courbe ou tableau de variations'),
        onPressed: _addImage,
      ),
      OutlinedButton.icon(
        icon: _pdfBusy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.picture_as_pdf),
        label: const Text('Énoncé en PDF'),
        onPressed: _pdfBusy ? null : _addPdf,
      ),
    ],
  );

  List<Widget> _questions(Exercise e) => [
    for (final (i, q) in e.questions.indexed)
      QuestionEditor(
        key: ObjectKey(q),
        index: i,
        question: q,
        repo: widget.repo,
        onChanged: _touch,
        onDelete: () => _deleteQuestion(e, q),
        onMoveUp: i == 0
            ? null
            : () {
                setState(() {
                  e.questions.removeAt(i);
                  e.questions.insert(i - 1, q);
                });
                _touch();
              },
      ),
  ];

  Widget _addChips() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final t in QuestionType.values)
        ActionChip(
          avatar: const Icon(Icons.add),
          label: Text(t.label),
          onPressed: () => _addQuestion(t),
        ),
    ],
  );

  /// Ordinateur : réglages et énoncé à gauche, questions à droite. Chaque
  /// côté défile seul : l'énoncé reste visible en relisant les questions.
  Widget _desktop(Exercise e) {
    const gap = SizedBox(height: 16);
    final verified = e.questions.where((q) => q.verified).length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              desktopMargin,
              24,
              14,
              desktopMargin,
            ),
            children: [
              for (final w in widget.warnings)
                NoticeBox(
                  accent: Maquette.orange,
                  margin: const EdgeInsets.only(bottom: 14),
                  child: Text(w),
                ),
              if (e.source == 'ia')
                const NoticeBox(
                  accent: Maquette.orange,
                  margin: EdgeInsets.only(bottom: 14),
                  child: Text(
                    'QCM généré par une IA. Elle peut se tromper : vérifiez '
                    'chaque bonne réponse et chaque corrigé avant de publier.',
                  ),
                ),
              DesktopPanel(
                children: [
                  const PanelTitle('Informations'),
                  Labeled(
                    'Titre',
                    child: TextFormField(
                      initialValue: e.title,
                      onChanged: (v) {
                        e.title = v;
                        _touch();
                      },
                    ),
                  ),
                  gap,
                  Labeled(
                    Chapter.defaultId(_chapters) == null
                        ? 'Chapitre'
                        : 'Chapitre (facultatif)',
                    child: DropdownButtonFormField<int>(
                      initialValue: e.chapterId,
                      isExpanded: true,
                      items: [
                        for (final c in _chapters)
                          DropdownMenuItem(value: c.id, child: Text(c.title)),
                      ],
                      onChanged: (v) {
                        if (v != null) e.chapterId = v;
                        _touch();
                      },
                    ),
                  ),
                  gap,
                  Labeled('Niveau', child: _levelPicker(e)),
                  const SizedBox(height: 8),
                  SettingRow(
                    title: 'Disponible en entraînement libre',
                    help:
                        'Désactivez pour le réserver aux évaluations notées '
                        '(corrigé caché aux élèves).',
                    control: Switch(
                      value: e.practice,
                      onChanged: (v) {
                        e.practice = v;
                        _touch();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              DesktopPanel(
                children: [
                  const PanelTitle('Énoncé commun'),
                  LatexField(
                    label: 'Texte de l\'énoncé',
                    initial: e.statement,
                    minLines: 4,
                    onChanged: (v) {
                      e.statement = v;
                      _touch();
                    },
                  ),
                  gap,
                  _attachments(e),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          flex: 7,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              14,
              24,
              desktopMargin,
              desktopMargin,
            ),
            children: [
              PanelTitle(
                'Questions',
                trailing: [
                  compte(e.questions.length, 'question'),
                  '${formatPoints(e.totalPoints)} '
                      '${e.totalPoints >= 2 ? 'points' : 'point'}',
                  if (e.questions.isNotEmpty)
                    '$verified sur ${e.questions.length} vérifiée'
                        '${verified > 1 ? 's' : ''}',
                ].join(' · '),
              ),
              if (e.questions.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 14),
                  child: Text(
                    'Choisissez un genre de question pour commencer.',
                    style: TextStyle(color: Maquette.grey),
                  ),
                ),
              ..._questions(e),
              const SizedBox(height: 8),
              _addChips(),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = _exercise;
    final desktop = isDesktop(context);
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Quitter sans enregistrer ?'),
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
        if (leave == true && context.mounted) {
          setState(() => _dirty = false);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            e?.id == null ? 'Nouvel exercice' : 'Modifier l\'exercice',
          ),
          actions: [
            if (desktop && e != null)
              EditorActions(
                busy: _busy,
                saveLabel: 'Enregistrer le brouillon',
                publishLabel: 'Valider et publier',
                onSave: () => _save(publish: false),
                onPublish: () => _save(publish: true),
              ),
          ],
        ),
        body: e == null
            ? const Center(child: CircularProgressIndicator())
            : desktop
            ? _desktop(e)
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final w in widget.warnings)
                        Card(
                          color: Theme.of(context)
                              .colorScheme
                              .tertiaryContainer,
                          child: ListTile(
                            leading: const Icon(Icons.warning_amber),
                            title: Text(w),
                          ),
                        ),
                      if (e.source == 'ia')
                        const Card(
                          child: ListTile(
                            leading: Icon(Icons.auto_awesome),
                            title: Text('QCM généré par une IA'),
                            subtitle: Text(
                              'L\'IA peut se tromper : vérifiez chaque bonne '
                              'réponse et chaque corrigé avant de publier.',
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      TextFormField(
                        initialValue: e.title,
                        decoration: const InputDecoration(labelText: 'Titre'),
                        onChanged: (v) {
                          e.title = v;
                          _touch();
                        },
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 16,
                        runSpacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          DropdownMenu<int>(
                            label: Text(
                              Chapter.defaultId(_chapters) == null
                                  ? 'Chapitre'
                                  : 'Chapitre (facultatif)',
                            ),
                            initialSelection: e.chapterId,
                            dropdownMenuEntries: [
                              for (final c in _chapters)
                                DropdownMenuEntry(value: c.id, label: c.title),
                            ],
                            onSelected: (v) {
                              if (v != null) e.chapterId = v;
                              _touch();
                            },
                          ),
                          _levelPicker(e),
                        ],
                      ),
                      _practiceSwitch(e),
                      LatexField(
                        label: 'Énoncé commun',
                        initial: e.statement,
                        minLines: 3,
                        onChanged: (v) {
                          e.statement = v;
                          _touch();
                        },
                      ),
                      const SizedBox(height: 8),
                      _attachments(e),
                      const SizedBox(height: 16),
                      Text(
                        '${e.questions.length} question(s) · '
                        '${e.totalPoints.toStringAsFixed(e.totalPoints % 1 == 0 ? 0 : 1)} point(s)',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      ..._questions(e),
                      const SizedBox(height: 8),
                      _addChips(),
                      const SizedBox(height: 96),
                    ],
                  ),
                ),
              ),
        bottomNavigationBar: e == null || desktop
            ? null
            : SafeArea(
                child: BottomButtons(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _save(publish: false),
                            child: const Text('Enregistrer le brouillon'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: BusyButton(
                            busy: _busy,
                            label: 'Valider et publier',
                            onPressed: () => _save(publish: true),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
