import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/attempt.dart';
import '../../../domain/paper_pages.dart';
import '../../../domain/pdf_pages.dart';
import '../../desktop.dart';
import '../../desktop_widgets.dart' show compte;
import '../../widgets/common.dart';
import '../../widgets/maquette.dart';
import '../eleve_widgets.dart';

/// Photos de la copie papier (raisonnement d'une étude de fonction), sans internet.
/// Le scanner du téléphone détecte les bords, recadre et redresse chaque page ;
/// l'app renforce le contraste et assemble un PDF léger, envoyé à la synchronisation.
class PaperCapturePage extends StatefulWidget {
  const PaperCapturePage({
    super.key,
    required this.repo,
    required this.attempt,
    required this.title,
    required this.studentName,
  });

  final EvaluationRepository repo;
  final LocalAttempt attempt;
  final String title;
  final String studentName;

  @override
  State<PaperCapturePage> createState() => _PaperCapturePageState();
}

class _PaperCapturePageState extends State<PaperCapturePage> {
  final _pages = <Uint8List>[];
  bool _busy = false;

  static const _maxPages = 20;

  bool get _mobileScanner =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _addAll(List<XFile> files) async {
    setState(() => _busy = true);
    try {
      for (final f in files) {
        final enhanced = await compute(enhancePage, await f.readAsBytes());
        setState(() => _pages.add(enhanced));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    try {
      final result = await CunningDocumentScanner.scanDocuments(
        noOfPages: 20,
        scannerSource: ScannerSource.camera,
        output: ScanOutput.images,
      );
      if (result == null) return;
      await _addAll([for (final p in result.images) XFile(p)]);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _pick(ImageSource source) async {
    final picker = ImagePicker();
    final files = source == ImageSource.camera
        ? [?await picker.pickImage(source: ImageSource.camera)]
        : await picker.pickMultiImage();
    if (files.isNotEmpty) await _addAll(files);
  }

  /// Copie déjà en PDF (scannée ou écrite sur ordinateur) : chaque page est
  /// traitée comme une photo, puis le tout repasse dans le PDF léger habituel.
  Future<void> _pickPdf() async {
    final file = (await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    )).firstOrNull;
    if (file == null) return;
    setState(() => _busy = true);
    try {
      final room = _maxPages - _pages.length;
      if (room <= 0) {
        throw FormatException('$_maxPages pages au maximum');
      }
      final pages = await pdfToPageImages(
        await file.readAsBytes(),
        maxPages: room,
      );
      if (pages.isEmpty) throw const FormatException('PDF vide ou illisible');
      for (final page in pages) {
        final enhanced = await compute(enhancePage, page);
        if (!mounted) return;
        setState(() => _pages.add(enhanced));
      }
      if (mounted && pages.length >= room) {
        showInfo(context, 'Seules les $_maxPages premières pages sont gardées');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    setState(() => _busy = true);
    try {
      final pdf = await buildPaperPdf(
        _pages,
        title: widget.title,
        student: widget.studentName,
      );
      await widget.repo.savePaper(widget.attempt, pdf, _pages.length);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Copie papier enregistrée'),
          content: Text(
            '${compte(_pages.length, 'page')}, ${(pdf.length / 1024).ceil()} Ko. '
            'Le PDF sera envoyé avec votre copie dès que vous aurez internet.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Compris'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _skip() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terminer sans photos ?'),
        content: const Text(
          'Sans photos, la partie rédigée ne pourra pas être corrigée. Vous '
          'pourrez encore photographier votre copie depuis l\'accueil.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Prendre les photos'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Terminer'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Envoyer ma copie'),
          actions: [
            TextButton(
              style: appBarButtonStyle(context),
              onPressed: _busy ? null : _skip,
              child: const Text('Passer'),
            ),
          ],
        ),
        body: MaquettePage(
          children: [
            StudentCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final tip in const [
                    'Toutes les pages de votre raisonnement, dans l\'ordre.',
                    'Feuilles à plat et bien éclairées.',
                    'Sans internet : la copie partira plus tard, toute seule.',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.check, size: 18, color: eleveGreen),
                          const SizedBox(width: 8),
                          Expanded(child: Text(tip, style: eleveSecondary)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  if (_mobileScanner)
                    FilledButton.icon(
                      style: maquetteButton(Maquette.blue),
                      icon: const Icon(Icons.document_scanner),
                      label: const Text('Scanner des pages'),
                      onPressed: _busy ? null : _scan,
                    )
                  else
                    FilledButton.icon(
                      style: maquetteButton(Maquette.blue),
                      icon: const Icon(Icons.photo_camera),
                      label: const Text('Prendre une photo'),
                      onPressed: _busy ? null : () => _pick(ImageSource.camera),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _secondary(
                          Icons.photo_library,
                          'Mes photos',
                          () => _pick(ImageSource.gallery),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _secondary(
                          Icons.picture_as_pdf,
                          'Un PDF',
                          _pickPdf,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: LinearProgressIndicator(),
              ),
            SectionTitle(
              _pages.isEmpty ? 'Mes pages' : compte(_pages.length, 'page'),
            ),
            if (_pages.isEmpty)
              const StudentCard(
                child: EmptyState(
                  icon: Icons.note_add_outlined,
                  title: 'Aucune page pour le moment',
                  detail: 'Les pages ajoutées s\'affichent ici.',
                ),
              )
            else
              LayoutBuilder(
                builder: (context, box) {
                  const gap = 12.0;
                  final n = (box.maxWidth / 180).floor().clamp(2, 4);
                  final width = (box.maxWidth - gap * (n - 1)) / n;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final (i, p) in _pages.indexed)
                        SizedBox(width: width, child: _page(i, p)),
                    ],
                  );
                },
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: BottomButtons(
              child: BusyButton(
                busy: _busy,
                label: 'Terminer : créer le PDF',
                onPressed: _pages.isEmpty
                    ? () => showInfo(context, 'Ajoutez au moins une page.')
                    : _finish,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _secondary(IconData icon, String label, VoidCallback onPressed) =>
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          side: desktopLine,
          shape: const StadiumBorder(),
        ),
        icon: Icon(icon, size: 20),
        label: Text(label),
        onPressed: _busy ? null : onPressed,
      );

  /// Vignette d'une page : son numéro, l'avancer d'un rang, la supprimer.
  Widget _page(int i, Uint8List image) => StudentCard(
    margin: EdgeInsets.zero,
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 0.78,
          child: Image.memory(
            image,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
          ),
        ),
        const Divider(height: 1, color: Color(0xFFD5DAEA)),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: 'Avancer',
              color: Maquette.blue,
              icon: const Icon(Icons.chevron_left),
              onPressed: i == 0
                  ? null
                  : () => setState(
                      () => _pages.insert(i - 1, _pages.removeAt(i)),
                    ),
            ),
            Flexible(
              child: Text(
                'Page ${i + 1}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: 'Supprimer',
              color: Maquette.red,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => setState(() => _pages.removeAt(i)),
            ),
          ],
        ),
      ],
    ),
  );
}
