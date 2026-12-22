import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/exercise_repository.dart';
import '../../../domain/exercise.dart';
import '../../../domain/pdf_pages.dart';
import '../../desktop.dart';
import '../../desktop_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/maquette.dart';
import '../../widgets/page_viewer.dart';
import '../../widgets/pdf_choice.dart';

/// Lit les octets d'un PDF choisi (remplaçable dans les tests).
typedef PdfPicker = Future<({String name, Uint8List bytes})?> Function();

/// Convertit un PDF en pages (remplaçable dans les tests).
typedef PdfConverter = Future<List<Uint8List>> Function(Uint8List pdf);

Future<({String name, Uint8List bytes})?> pickPdfFile() async {
  final picked = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['pdf'],
  );
  final file = picked.firstOrNull;
  if (file == null) return null;
  return (name: file.name, bytes: await file.readAsBytes());
}

/// Espace « Déposer un exercice PDF » : le prof choisit un PDF, l'élève
/// l'ouvre directement dans l'application et rédige sur papier.
///
/// Les pages sont converties en images : elles partent dans le paquet
/// d'évaluation chiffré (hors ligne) et s'affichent partout, y compris
/// dans Safari sur iPhone, sans lecteur PDF.
class PdfExercisePage extends StatefulWidget {
  const PdfExercisePage({
    super.key,
    required this.repo,
    this.pick = pickPdfFile,
    this.convert = pdfToPageImages,
  });

  final ExerciseRepository repo;
  final PdfPicker pick;
  final PdfConverter convert;

  @override
  State<PdfExercisePage> createState() => _PdfExercisePageState();
}

class _PdfExercisePageState extends State<PdfExercisePage> {
  final _title = TextEditingController();
  List<Chapter> _chapters = [];
  int? _chapterId;
  int _difficulty = 2;
  bool _practice = true;
  String? _fileName;
  List<Uint8List> _pages = [];
  bool _converting = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.repo.chapters().then((c) {
      if (mounted) {
        setState(() {
          _chapters = c;
          _chapterId = Chapter.defaultId(c);
        });
      }
    }, onError: (Object e) => mounted ? showError(context, e) : null);
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _choosePdf() async {
    final file = await widget.pick();
    if (file == null) return;
    setState(() => _converting = true);
    try {
      final pages = await widget.convert(file.bytes);
      if (pages.isEmpty) throw const FormatException('PDF vide ou illisible');
      final name = file.name.replaceAll(
        RegExp(r'\.pdf$', caseSensitive: false),
        '',
      );
      setState(() {
        _pages = pages;
        _fileName = name;
        if (_title.text.trim().isEmpty) _title.text = name;
      });
      if (mounted && pages.length >= maxPdfPages) {
        showInfo(
          context,
          'PDF long : seules les $maxPdfPages premières pages sont gardées.',
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _converting = false);
    }
  }

  Future<void> _save({required bool publish}) async {
    if (_pages.isEmpty) {
      showInfo(context, 'Choisissez d\'abord le PDF de l\'exercice.');
      return;
    }
    if (_title.text.trim().isEmpty) {
      showInfo(context, 'Donnez un titre à l\'exercice.');
      return;
    }
    if (_chapterId == null) {
      showInfo(context, 'Choisissez un chapitre.');
      return;
    }
    setState(() => _busy = true);
    try {
      final images = <String>[];
      for (final (i, page) in _pages.indexed) {
        images.add(
          await widget.repo.uploadImage(page, '$_fileName-page${i + 1}.jpg'),
        );
      }
      await widget.repo.save(
        Exercise(
          chapterId: _chapterId!,
          title: _title.text,
          images: images,
          difficulty: _difficulty,
          practice: _practice,
        ),
        publish: publish,
      );
      if (!mounted) return;
      showInfo(
        context,
        publish
            ? 'Exercice PDF publié : les élèves peuvent l\'ouvrir.'
            : 'Exercice PDF enregistré en brouillon.',
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _desktop() {
    const gap = SizedBox(height: 16);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Déposer un exercice PDF'),
        actions: [
          EditorActions(
            busy: _busy,
            saveLabel: 'Enregistrer le brouillon',
            publishLabel: 'Publier',
            onSave: _converting ? null : () => _save(publish: false),
            onPublish: _converting ? null : () => _save(publish: true),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: DesktopPanel(
                      children: [
                        const PanelTitle('Informations'),
                        Labeled('Titre', child: TextField(controller: _title)),
                        gap,
                        Labeled(
                          Chapter.defaultId(_chapters) == null
                              ? 'Chapitre'
                              : 'Chapitre (facultatif)',
                          child: DropdownButtonFormField<int>(
                            // La liste arrive après l'ouverture de la page.
                            key: ValueKey(_chapters.length),
                            initialValue: _chapterId,
                            isExpanded: true,
                            hint: const Text('Choisir un chapitre'),
                            items: [
                              for (final c in _chapters)
                                DropdownMenuItem(
                                  value: c.id,
                                  child: Text(c.title),
                                ),
                            ],
                            onChanged: (v) => setState(() => _chapterId = v),
                          ),
                        ),
                        gap,
                        Labeled('Niveau', child: _levelPicker()),
                        const SizedBox(height: 8),
                        SettingRow(
                          title: 'Disponible en entraînement libre',
                          help:
                              'Désactivez pour le réserver aux évaluations '
                              'notées.',
                          control: Switch(
                            value: _practice,
                            onChanged: (v) => setState(() => _practice = v),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: DesktopPanel(
                      children: [
                        const PanelTitle('Fichier PDF'),
                        PdfChoice(
                          key: ObjectKey(_pages),
                          empty: 'L\'énoncé que les élèves ouvriront.',
                          name: '$_fileName.pdf',
                          count: _pages.length,
                          status: 'prêt à publier',
                          load: (i) async => _pages[i],
                          reading: _converting,
                          onChoose: _busy ? null : _choosePdf,
                        ),
                        gap,
                        const Text(
                          'L\'élève lit le PDF dans l\'application et rédige '
                          'sur papier. En évaluation, il envoie ensuite sa '
                          'copie (photo ou PDF), que vous corrigez avec une '
                          'grille.',
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.45,
                            color: Maquette.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _levelPicker() => SegmentedButton<int>(
    segments: const [
      ButtonSegment(value: 1, label: Text('Facile')),
      ButtonSegment(value: 2, label: Text('Moyen')),
      ButtonSegment(value: 3, label: Text('Difficile')),
    ],
    selected: {_difficulty},
    onSelectionChanged: (s) => setState(() => _difficulty = s.first),
  );

  @override
  Widget build(BuildContext context) {
    if (isDesktop(context)) return _desktop();
    return Scaffold(
      appBar: AppBar(title: const Text('Déposer un exercice PDF')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Card(
                child: ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('L\'élève ouvre le PDF dans l\'application'),
                  subtitle: Text(
                    'Il le lit page par page, zoome, et rédige sa réponse sur '
                    'papier. En évaluation, il envoie ensuite sa copie '
                    '(photo ou PDF) que vous corrigez avec la grille.',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: _converting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file),
                label: Text(
                  _pages.isEmpty
                      ? 'Choisir le PDF de l\'exercice'
                      : 'Changer de PDF ($_fileName.pdf, ${_pages.length} page(s))',
                ),
                onPressed: _converting || _busy ? null : _choosePdf,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Titre'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_chapters.isNotEmpty)
                    DropdownMenu<int>(
                      label: Text(
                        Chapter.defaultId(_chapters) == null
                            ? 'Chapitre'
                            : 'Chapitre (facultatif)',
                      ),
                      initialSelection: _chapterId,
                      dropdownMenuEntries: [
                        for (final c in _chapters)
                          DropdownMenuEntry(value: c.id, label: c.title),
                      ],
                      onSelected: (v) => setState(() => _chapterId = v),
                    ),
                  _levelPicker(),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Disponible en entraînement libre'),
                subtitle: const Text(
                  'Désactivez pour le réserver aux évaluations notées.',
                ),
                value: _practice,
                onChanged: (v) => setState(() => _practice = v),
              ),
              if (_pages.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Aperçu (ce que verra l\'élève)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                StatementPages(
                  title: _title.text.isEmpty ? 'Exercice' : _title.text,
                  count: _pages.length,
                  load: (i) async => _pages[i],
                ),
              ],
              const SizedBox(height: 80),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: BottomButtons(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _save(publish: false),
                    child: const Text('Brouillon'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.publish),
                    label: const Text('Publier'),
                    onPressed: _busy ? null : () => _save(publish: true),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
