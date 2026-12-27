import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../../core/erreurs.dart';
import '../../../data/exercise_repository.dart';
import '../../../domain/ai_import.dart';
import '../../../domain/exercise.dart';
import '../../desktop.dart';
import '../../desktop_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/maquette.dart';

/// Choisit un PDF ou une photo (remplaçable dans les tests).
typedef AiFilePicker = Future<({String name, Uint8List bytes})?> Function();

Future<({String name, Uint8List bytes})?> pickAiFile() async {
  final picked = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic'],
  );
  final file = picked.firstOrNull;
  if (file == null) return null;
  return (name: file.name, bytes: await file.readAsBytes());
}

/// Création d'un QCM avec une IA gratuite.
///
/// L'app envoie l'énoncé (texte, PDF ou photo) à l'IA du serveur et reçoit le
/// QCM. Si cette IA n'est pas installée, le prof copie la consigne dans une IA
/// externe, y joint son fichier, puis colle la réponse ici.
class AiImportPage extends StatefulWidget {
  const AiImportPage({super.key, required this.repo, this.pick = pickAiFile});

  final ExerciseRepository repo;
  final AiFilePicker pick;

  @override
  State<AiImportPage> createState() => _AiImportPageState();
}

class _AiImportPageState extends State<AiImportPage> {
  final _source = TextEditingController();
  final _response = TextEditingController();
  List<Chapter> _chapters = [];
  int? _chapterId;
  final _count = TextEditingController(text: '5');
  String? _error;

  /// PDF ou photos de l'énoncé, joints à la demande faite à l'IA.
  final _files = <AiFile>[];
  bool _generating = false;
  String? _aiError;

  /// L'IA du serveur n'est pas installée : seul le copier-coller marche.
  bool _aiMissing = false;

  /// Questions déjà lues quand l'IA s'est arrêtée avant la fin : la prochaine
  /// réponse collée s'y ajoute.
  ({Exercise exercise, List<String> warnings, int received})? _started;

  @override
  void initState() {
    super.initState();
    widget.repo.chapters().then((c) => setState(() => _chapters = c));
  }

  @override
  void dispose() {
    _source.dispose();
    _response.dispose();
    _count.dispose();
    super.dispose();
  }

  /// Nombre de questions voulu ; null si la case est vide (l'IA décide).
  int? get _wanted {
    final n = int.tryParse(_count.text);
    return n == null || n < 1 ? null : n;
  }

  String get _prompt => buildAiPrompt(
    exercise: [
      _source.text.trim(),
      if (_source.text.trim().isEmpty || _files.isNotEmpty)
        '(voir le fichier joint : photo ou PDF)',
    ].where((t) => t.isNotEmpty).join('\n'),
    chapter: _chapters
        .where((c) => c.id == _chapterId && !c.isNone)
        .firstOrNull
        ?.title,
    questionCount: _wanted,
  );

  Future<void> _addFile() async {
    try {
      final file = await widget.pick();
      if (file == null || !mounted) return;
      final problem = checkAiFile(_files, file.name, file.bytes.length);
      if (problem != null) {
        showInfo(context, problem);
        return;
      }
      setState(() {
        _aiError = null;
        _files.add(
          AiFile(
            name: file.name,
            mimeType: aiMimeType(file.name)!,
            bytes: file.bytes,
          ),
        );
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// Demande le QCM à l'IA du serveur, puis l'ouvre comme une réponse collée.
  Future<void> _generate() async {
    if (_source.text.trim().isEmpty && _files.isEmpty) {
      setState(() => _aiError = 'Insérez un PDF ou tapez l\'énoncé d\'abord.');
      return;
    }
    setState(() {
      _generating = true;
      _aiError = null;
    });
    try {
      final started = _started;
      final prompt = started == null
          ? _prompt
          : buildAiNextRequest(
              _prompt,
              done: [for (final q in started.exercise.questions) q.prompt],
              from: started.received + 1,
              total: _wanted,
            );
      final text = await widget.repo.generateWithAi(prompt, _files);
      if (!mounted) return;
      _response.text = text;
      setState(() => _generating = false);
      await _analyse(fromServer: true);
    } on AiNotConfiguredException {
      if (mounted) setState(() => _aiMissing = true);
    } on FormatException catch (e) {
      if (mounted) setState(() => _aiError = e.message);
    } catch (e) {
      if (mounted) setState(() => _aiError = messageErreur(e));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  /// Téléphone : la fenêtre de partage envoie le PDF directement à
  /// l'application de l'IA ; la consigne est déjà copiée, prête à coller.
  Future<void> _sharePdf(AiFile pdf) async {
    _copy();
    await Printing.sharePdf(bytes: pdf.bytes, filename: pdf.name);
  }

  Future<void> _analyse({bool fromServer = false}) async {
    final started = _started;
    final AiImportResult r;
    try {
      r = parseAiResponse(
        _response.text,
        chapters: _chapters,
        defaultChapterId:
            _chapterId ?? Chapter.defaultId(_chapters) ?? _chapters.first.id,
        firstNumber: (started?.received ?? 0) + 1,
      );
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    setState(() => _error = null);

    final exercise = started?.exercise ?? r.exercise;
    final questions = [
      ...?started?.exercise.questions,
      ...r.exercise.questions,
    ];
    final warnings = [...?started?.warnings, ...r.warnings];
    final received = (started?.received ?? 0) + r.received;
    final wanted = _wanted;

    if (r.truncated || (wanted != null && received < wanted)) {
      final more = await _askForMore(received, wanted);
      if (more == null || !mounted) return;
      if (more) {
        exercise.questions = questions;
        setState(() {
          _started = (
            exercise: exercise,
            warnings: warnings,
            received: received,
          );
          _response.clear();
        });
        if (fromServer) {
          await _generate();
        } else {
          _copyFollowUp();
        }
        return;
      }
    }
    exercise.questions = questions;
    if (_chapterId != null) exercise.chapterId = _chapterId!;
    context.pushReplacement(
      '/prof/exercices/nouveau',
      extra: (exercise: exercise, warnings: warnings),
    );
  }

  /// Vrai : demander la suite à l'IA ; faux : garder les questions reçues.
  Future<bool?> _askForMore(int received, int? wanted) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Il manque des questions'),
      content: Text(
        'L\'IA s\'est arrêtée avant la fin : '
        '${compte(received, 'question')} '
        '${received > 1 ? 'reçues' : 'reçue'}'
        '${wanted == null || received >= wanted ? '' : ' sur $wanted'}.\n\n'
        'Vous pouvez lui demander la suite : elle s\'ajoutera aux questions '
        'déjà reçues.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Continuer sans la suite'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Demander la suite'),
        ),
      ],
    ),
  );

  void _copyFollowUp() {
    final from = _started!.received + 1;
    final wanted = _wanted;
    Clipboard.setData(
      ClipboardData(
        text: buildAiFollowUp(
          from: from,
          total: wanted == null || wanted < from ? null : wanted,
        ),
      ),
    );
    showInfo(context, 'Demande copiée : collez-la dans la même conversation');
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: _prompt));
    showInfo(context, 'Consigne copiée : collez-la dans l\'IA');
  }

  /// Nombre de questions au choix du prof, sans maximum imposé.
  Widget _countField({String? label}) => TextField(
    key: const Key('nombre-questions'),
    controller: _count,
    onChanged: (_) => setState(() {}),
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(3),
    ],
    decoration: InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      hintText: 'Au choix de l\'IA',
    ),
  );

  /// Rappel affiché tant qu'on attend la suite de la réponse de l'IA.
  List<Widget> _startedNotice() => [
    if (_started case final started?)
      NoticeBox(
        accent: Maquette.orange,
        margin: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${compte(started.received, 'question')} déjà '
              '${started.received > 1 ? 'reçues' : 'reçue'}. Collez la '
              'demande dans la même conversation avec l\'IA, puis collez sa '
              'nouvelle réponse ici.',
            ),
            Wrap(
              children: [
                TextButton(
                  onPressed: _copyFollowUp,
                  child: const Text('Recopier la demande'),
                ),
                TextButton(
                  onPressed: () => setState(() => _started = null),
                  child: const Text('Tout recommencer'),
                ),
              ],
            ),
          ],
        ),
      ),
  ];

  static const _sourceHint =
      'Collez ou tapez l\'énoncé, ou insérez un PDF ci-dessous.';

  /// Bouton du PDF et fichiers déjà insérés.
  Widget _fileChoice() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final f in _files)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
          decoration: const BoxDecoration(
            color: Maquette.blueTint,
            borderRadius: desktopRadius,
          ),
          child: Row(
            children: [
              Icon(
                f.isPdf ? Icons.picture_as_pdf : Icons.image,
                color: Maquette.blue,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  f.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Retirer le fichier',
                icon: const Icon(Icons.close),
                onPressed: _generating
                    ? null
                    : () => setState(() => _files.remove(f)),
              ),
            ],
          ),
        ),
      ToolbarButton(
        icon: Icons.upload_file,
        label: _files.isEmpty
            ? 'Insérer un PDF ou une photo'
            : 'Ajouter un autre fichier',
        onPressed: _generating ? null : _addFile,
      ),
    ],
  );

  bool get _isPhone =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Étape 2 : QCM demandé à l'IA du serveur, ou consigne à copier.
  List<Widget> _askAi(TextStyle? help) {
    final pdf = _files.where((f) => f.isPdf).firstOrNull;
    return [
      if (_aiMissing)
        const NoticeBox(
          accent: Maquette.orange,
          margin: EdgeInsets.only(bottom: 14),
          child: Text(
            'L\'IA automatique n\'est pas encore installée sur le serveur. En '
            'attendant, passez par ChatGPT ou Gemini, comme ci-dessous.',
          ),
        )
      else ...[
        FilledButton.icon(
          icon: _generating
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome),
          label: Text(_generating ? 'L\'IA prépare le QCM…' : 'Générer le QCM'),
          onPressed: _generating || _chapters.isEmpty ? null : _generate,
        ),
        const SizedBox(height: 18),
        const Text(
          'Ou avec votre propre IA',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
      ],
      Text(
        _files.isEmpty
            ? 'Copiez la consigne dans ChatGPT, Gemini, Claude ou une autre.'
            : 'Copiez la consigne dans ChatGPT, Gemini, Claude ou une autre, '
                  'et joignez-y le même fichier.',
        style: help,
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          ToolbarButton(
            icon: Icons.copy,
            label: 'Copier la consigne',
            onPressed: _copy,
          ),
          if (pdf != null && _isPhone)
            ToolbarButton(
              icon: Icons.share,
              label: 'Envoyer le PDF à mon IA',
              onPressed: () => _sharePdf(pdf),
            ),
        ],
      ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        shape: const Border(),
        title: const Text('Voir la consigne'),
        children: [SelectableText(_prompt)],
      ),
    ];
  }

  List<Widget> _aiErrorNotice() => [
    if (_aiError != null)
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          _aiError!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
  ];

  Widget _step(int n, String title, List<Widget> children) => DesktopPanel(
    children: [
      Row(
        children: [
          RowBadge(text: '$n'),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      ...children,
    ],
  );

  Widget _desktop() {
    const gap = SizedBox(height: 16);
    const help = TextStyle(fontSize: 13.5, height: 1.45, color: Maquette.grey);
    return Scaffold(
      appBar: AppBar(title: const Text('Créer un QCM avec une IA')),
      body: ListView(
        padding: const EdgeInsets.all(28),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _step(1, 'Votre exercice', [
                      Labeled(
                        'Énoncé',
                        child: TextField(
                          controller: _source,
                          onChanged: (_) => setState(() {}),
                          minLines: 6,
                          maxLines: 12,
                          decoration: const InputDecoration(
                            hintText: _sourceHint,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _fileChoice(),
                      gap,
                      Row(
                        children: [
                          Expanded(
                            child: Labeled(
                              'Chapitre',
                              child: DropdownButtonFormField<int?>(
                                key: ValueKey(_chapters.length),
                                initialValue: _chapterId,
                                isExpanded: true,
                                items: [
                                  const DropdownMenuItem(
                                    value: null,
                                    child: Text('Laisser l\'IA proposer'),
                                  ),
                                  for (final c in _chapters)
                                    DropdownMenuItem(
                                      value: c.id,
                                      child: Text(c.title),
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _chapterId = v),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          SizedBox(
                            width: 180,
                            child: Labeled(
                              'Nombre de questions',
                              child: _countField(),
                            ),
                          ),
                        ],
                      ),
                    ]),
                    const SizedBox(height: 18),
                    _step(2, 'Obtenez le QCM de l\'IA', [
                      ..._askAi(help),
                      ..._aiErrorNotice(),
                    ]),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: _step(3, 'Réponse de l\'IA', [
                  ..._startedNotice(),
                  TextField(
                    controller: _response,
                    minLines: 14,
                    maxLines: 20,
                    decoration: InputDecoration(
                      hintText: '{ "titre": ..., "questions": [...] }',
                      errorText: _error,
                      errorMaxLines: 3,
                    ),
                  ),
                  gap,
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Le QCM s\'ouvre en brouillon : vous vérifiez chaque '
                          'bonne réponse avant de le publier.',
                          style: help,
                        ),
                      ),
                      const SizedBox(width: 16),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 42),
                        ),
                        onPressed: _chapters.isEmpty ? null : _analyse,
                        child: const Text('Analyser et relire'),
                      ),
                    ],
                  ),
                ]),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isDesktop(context)) return _desktop();
    final title = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('Créer un QCM avec une IA')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('1. Votre exercice', style: title),
              const SizedBox(height: 8),
              TextField(
                controller: _source,
                minLines: 5,
                maxLines: 12,
                decoration: const InputDecoration(hintText: _sourceHint),
              ),
              const SizedBox(height: 10),
              _fileChoice(),
              const SizedBox(height: 16),
              Wrap(
                spacing: 16,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DropdownMenu<int?>(
                    label: const Text('Chapitre'),
                    initialSelection: _chapterId,
                    dropdownMenuEntries: [
                      const DropdownMenuEntry(
                        value: null,
                        label: 'Laisser l\'IA proposer',
                      ),
                      for (final c in _chapters)
                        DropdownMenuEntry(value: c.id, label: c.title),
                    ],
                    onSelected: (v) => setState(() => _chapterId = v),
                  ),
                  SizedBox(
                    width: 190,
                    child: _countField(label: 'Nombre de questions'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text('2. Obtenez le QCM de l\'IA', style: title),
              const SizedBox(height: 10),
              ..._askAi(null),
              ..._aiErrorNotice(),
              const SizedBox(height: 16),
              Text('3. Réponse de l\'IA', style: title),
              const SizedBox(height: 8),
              ..._startedNotice(),
              TextField(
                controller: _response,
                minLines: 6,
                maxLines: 16,
                decoration: InputDecoration(
                  hintText: '{ "titre": ..., "questions": [...] }',
                  errorText: _error,
                  errorMaxLines: 3,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.fact_check),
                label: const Text('Analyser et relire'),
                onPressed: _chapters.isEmpty ? null : _analyse,
              ),
              const SizedBox(height: 8),
              const Text(
                'Le QCM s\'ouvre en brouillon : vous vérifiez chaque bonne '
                'réponse avant de le publier.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
