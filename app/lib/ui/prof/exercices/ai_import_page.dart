import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/erreurs.dart';
import '../../../data/exercise_repository.dart';
import '../../../domain/ai_import.dart';
import '../../../domain/exercise.dart';
import '../../widgets/common.dart';

/// Création d'un QCM avec une IA gratuite.
///
/// Méthode principale : l'app envoie l'exercice (texte, photo ou PDF) à l'IA
/// du serveur, qui renvoie le QCM corrigé. Méthode de secours : le prof copie
/// la consigne dans une IA externe, puis colle sa réponse ici.
/// Dans les deux cas, le QCM s'ouvre en brouillon pour relecture.
class AiImportPage extends StatefulWidget {
  const AiImportPage({super.key, required this.repo});

  final ExerciseRepository repo;

  @override
  State<AiImportPage> createState() => _AiImportPageState();
}

class _AiImportPageState extends State<AiImportPage> {
  final _source = TextEditingController();
  final _response = TextEditingController();
  List<Chapter> _chapters = [];
  int? _chapterId;
  int _count = 5;
  String? _error;
  final List<AiFile> _files = [];
  bool _generating = false;
  String? _aiError;
  bool _aiMissing = false;

  @override
  void initState() {
    super.initState();
    widget.repo.chapters().then((c) => setState(() => _chapters = c));
  }

  @override
  void dispose() {
    _source.dispose();
    _response.dispose();
    super.dispose();
  }

  String get _prompt => buildAiPrompt(
    exercise: _source.text.trim().isEmpty
        ? '(voir le fichier joint : photo ou PDF)'
        : _source.text.trim(),
    chapter: _chapters.where((c) => c.id == _chapterId).firstOrNull?.title,
    questionCount: _count,
  );

  bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  void _addFile(String name, String? mime, Uint8List bytes) {
    final problem = checkAiFile(_files, name, bytes.length);
    if (problem != null) {
      showInfo(context, problem);
      return;
    }
    setState(() {
      _files.add(
        AiFile(
          name: name,
          mimeType: aiMimeType(name) ?? mime ?? 'image/jpeg',
          bytes: bytes,
        ),
      );
      _aiError = null;
    });
  }

  Future<void> _pickFile() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic'],
    );
    final file = picked.firstOrNull;
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (mounted) _addFile(file.name, null, bytes);
  }

  Future<void> _takePhoto() async {
    final photo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 2000,
      imageQuality: 85,
    );
    if (photo == null || !mounted) return;
    final bytes = await photo.readAsBytes();
    final name = aiMimeType(photo.name) == null
        ? 'photo-${_files.length + 1}.jpg'
        : photo.name;
    if (mounted) _addFile(name, photo.mimeType, bytes);
  }

  Future<void> _generate() async {
    if (_source.text.trim().isEmpty && _files.isEmpty) {
      setState(
        () => _aiError =
            'Tapez l\'énoncé ou joignez une photo ou un PDF de l\'exercice.',
      );
      return;
    }
    setState(() {
      _generating = true;
      _aiError = null;
    });
    try {
      final text = await widget.repo.generateWithAi(_prompt, _files);
      if (!mounted) return;
      _openDraft(text);
    } on AiNotConfiguredException {
      if (mounted) setState(() => _aiMissing = true);
    } on FormatException catch (e) {
      if (mounted) {
        setState(
          () => _aiError =
              '${e.message} Cliquez à nouveau sur « Générer » pour réessayer.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _aiError = messageErreur(e));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  /// Lit la réponse de l'IA et ouvre le QCM en brouillon dans l'éditeur.
  /// Lève [FormatException] si la réponse est illisible.
  void _openDraft(String response) {
    final r = parseAiResponse(
      response,
      chapters: _chapters,
      defaultChapterId: _chapterId ?? _chapters.first.id,
    );
    if (_chapterId != null) r.exercise.chapterId = _chapterId!;
    context.pushReplacement(
      '/prof/exercices/nouveau',
      extra: (exercise: r.exercise, warnings: r.warnings),
    );
  }

  void _analyse() {
    try {
      setState(() => _error = null);
      _openDraft(_response.text);
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleMedium;
    final scheme = Theme.of(context).colorScheme;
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
                decoration: const InputDecoration(
                  hintText:
                      'Collez ou tapez l\'énoncé (formules en LaTeX possibles). '
                      'Vous pouvez aussi joindre une photo ou un PDF ci-dessous.',
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.attach_file),
                    label: const Text('Joindre un PDF ou une photo'),
                    onPressed: _generating ? null : _pickFile,
                  ),
                  if (_isMobile)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.photo_camera),
                      label: const Text('Prendre une photo'),
                      onPressed: _generating ? null : _takePhoto,
                    ),
                  for (final f in _files)
                    InputChip(
                      avatar: Icon(
                        f.mimeType == 'application/pdf'
                            ? Icons.picture_as_pdf
                            : Icons.image,
                      ),
                      label: Text(f.name, overflow: TextOverflow.ellipsis),
                      onDeleted: _generating
                          ? null
                          : () => setState(() => _files.remove(f)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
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
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Questions : '),
                      DropdownButton<int>(
                        value: _count,
                        items: [
                          for (final n in [3, 4, 5, 6, 8, 10])
                            DropdownMenuItem(value: n, child: Text('$n')),
                        ],
                        onChanged: (v) => setState(() => _count = v ?? 5),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text('2. Générez le QCM', style: title),
              const SizedBox(height: 8),
              if (_aiMissing)
                Card(
                  color: scheme.secondaryContainer,
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'L\'IA automatique n\'est pas encore installée sur le '
                      'serveur. En attendant, utilisez le copier-coller '
                      'ci-dessous : il marche avec ChatGPT ou Gemini.',
                    ),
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
                  label: Text(
                    _generating
                        ? 'L\'IA prépare le QCM (jusqu\'à une minute)…'
                        : 'Générer le QCM avec l\'IA',
                  ),
                  onPressed: _generating || _chapters.isEmpty
                      ? null
                      : _generate,
                ),
                if (_aiError != null) ...[
                  const SizedBox(height: 8),
                  Text(_aiError!, style: TextStyle(color: scheme.error)),
                ],
                const SizedBox(height: 8),
                const Text(
                  'Le QCM s\'ouvre en brouillon : vous vérifiez chaque bonne '
                  'réponse avant de le publier. L\'IA peut se tromper.',
                ),
              ],
              const SizedBox(height: 16),
              ExpansionTile(
                key: ValueKey(_aiMissing),
                initiallyExpanded: _aiMissing,
                tilePadding: EdgeInsets.zero,
                title: const Text('Autre méthode : copier-coller avec une IA'),
                subtitle: const Text('ChatGPT, Gemini, Claude…'),
                childrenPadding: const EdgeInsets.only(bottom: 8),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'a) Copiez la consigne et collez-la dans l\'IA. Ajoutez la '
                    'photo ou le PDF de l\'énoncé si besoin.',
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.copy),
                    label: const Text('Copier la consigne'),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _prompt));
                      showInfo(
                        context,
                        'Consigne copiée : collez-la dans l\'IA',
                      );
                    },
                  ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Voir la consigne'),
                    children: [SelectableText(_prompt)],
                  ),
                  const SizedBox(height: 8),
                  const Text('b) Collez ici la réponse de l\'IA :'),
                  const SizedBox(height: 8),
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
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    icon: const Icon(Icons.fact_check),
                    label: const Text('Analyser et relire'),
                    onPressed: _chapters.isEmpty ? null : _analyse,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
