import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/paper_repository.dart';
import '../../domain/pdf_pages.dart';
import '../../domain/pdf_paper.dart';
import '../desktop.dart';
import '../desktop_widgets.dart';
import '../prof/exercices/pdf_exercise_page.dart'
    show PdfConverter, PdfPicker, pickPdfFile;
import '../widgets/common.dart';
import '../widgets/maquette.dart';
import '../widgets/pdf_choice.dart';

/// Publier un sujet, ou le modifier ([paperId]) : changer les PDF, ajouter la
/// correction, supprimer. Chaque partie y ajoute ses informations.
abstract class PaperEditorPage<T extends PdfPaper> extends StatefulWidget {
  const PaperEditorPage({
    super.key,
    required this.repo,
    required this.area,
    this.paperId,
    this.pick = pickPdfFile,
    this.convert = pdfToPageImages,
  });

  final PaperRepository<T> repo;
  final PaperArea<T> area;
  final String? paperId;
  final PdfPicker pick;
  final PdfConverter convert;
}

typedef _Pdf = ({String name, List<Uint8List> pages});

abstract class PaperEditorState<
  W extends PaperEditorPage<T>,
  T extends PdfPaper
>
    extends State<W> {
  /// Remplit les informations avec celles du sujet à modifier.
  void fill(T p);

  /// Informations du sujet : une liste de champs sur téléphone, de lignes sur
  /// ordinateur.
  List<Widget> fields(bool desktop);

  /// Ce qui manque avant de publier ; null si tout est prêt.
  String? missing() => null;

  Future<void> publish({
    T? previous,
    List<Uint8List>? pages,
    List<Uint8List>? correction,
  });

  /// Message clair pour une erreur attendue ; null pour les autres.
  String? explain(Object error) => null;

  PaperArea<T> get _area => widget.area;
  T? _previous;
  bool _loading = false;
  _Pdf? _paper;
  _Pdf? _correction;

  /// PDF en cours de conversion : 'epreuve', 'correction' ou null.
  String? _converting;

  /// Envoi en cours : les champs sont bloqués.
  @protected
  bool busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.paperId != null) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final p = await widget.repo.byId(widget.paperId!);
      if (p == null) throw Exception(_area.unavailable);
      _previous = p;
      fill(p);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _choose({required bool correction}) async {
    try {
      final file = await widget.pick();
      if (file == null || !mounted) return;
      setState(() => _converting = correction ? 'correction' : 'epreuve');
      final pages = await widget.convert(file.bytes);
      if (pages.isEmpty) throw const FormatException('PDF vide ou illisible');
      if (!mounted) return;
      setState(() {
        final pdf = (name: file.name, pages: pages);
        correction ? _correction = pdf : _paper = pdf;
      });
      if (pages.length >= maxPdfPages) {
        showInfo(
          context,
          'PDF long : seules les $maxPdfPages premières pages sont gardées.',
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _converting = null);
    }
  }

  Future<void> _save() async {
    if (missing() case final message?) {
      showInfo(context, message);
      return;
    }
    if (_paper == null && _previous == null) {
      showInfo(context, _area.choosePdf);
      return;
    }
    setState(() => busy = true);
    try {
      await publish(
        previous: _previous,
        pages: _paper?.pages,
        correction: _correction?.pages,
      );
      if (!mounted) return;
      showInfo(context, _area.published);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      final message = explain(e);
      message == null ? showError(context, e) : showInfo(context, message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_area.deleteTitle),
        content: Text(_area.deleteText),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.repo.delete(_previous!);
      if (!mounted) return;
      showInfo(context, _area.deleted);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @protected
  Widget select<V>(
    String label,
    V value,
    Map<V, String> options,
    ValueChanged<V> onChanged,
  ) => labeled(
    label,
    (decoration) => DropdownButtonFormField<V>(
      initialValue: value,
      isExpanded: true,
      decoration: decoration,
      items: [
        for (final e in options.entries)
          DropdownMenuItem(value: e.key, child: Text(e.value)),
      ],
      onChanged: busy ? null : (v) => setState(() => onChanged(v as V)),
    ),
  );

  /// Nom du champ : au-dessus sur ordinateur, dans le champ sur téléphone.
  @protected
  Widget labeled(String label, Widget Function(InputDecoration) build) {
    final desktop = isDesktop(context);
    final field = build(InputDecoration(labelText: desktop ? null : label));
    return desktop
        ? Labeled(label, child: field)
        : Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 10),
            child: field,
          );
  }

  Widget _file({
    required bool correction,
    required _Pdf? pdf,
    required int online,
  }) {
    final reading = _converting == (correction ? 'correction' : 'epreuve');
    final (title, detail) = reading
        ? ('Lecture du PDF…', 'Quelques secondes')
        : pdf != null
        ? (pdf.name, '${pdf.pages.length} page(s) · prêt à publier')
        : online > 0
        ? ('Déjà en ligne', '$online page(s) · touchez pour remplacer')
        : (
            'Choisir le fichier',
            correction
                ? 'Facultatif : à ajouter plus tard si besoin'
                : _area.pdfDetail,
          );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        border: Border.all(color: Maquette.blue, width: 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: const Icon(Icons.picture_as_pdf, color: Maquette.blue),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(detail),
        trailing: reading
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : pdf != null
            ? IconButton(
                tooltip: 'Retirer ce fichier',
                icon: const Icon(Icons.close),
                onPressed: busy
                    ? null
                    : () => setState(
                        () => correction ? _correction = null : _paper = null,
                      ),
              )
            : const Icon(Icons.upload, color: Maquette.blue),
        onTap: busy || _converting != null
            ? null
            : () => _choose(correction: correction),
      ),
    );
  }

  Widget _pdfPanel({required bool correction}) {
    final pdf = correction ? _correction : _paper;
    final online = correction
        ? _previous?.correctionPages ?? const <String>[]
        : _previous?.pages ?? const <String>[];
    final free = !busy && _converting == null;
    return DesktopPanel(
      children: [
        PanelTitle(
          correction ? 'Correction' : _area.paperTitle,
          trailing: correction ? 'Facultatif' : null,
        ),
        PdfChoice(
          // Un autre fichier : la première page est relue.
          key: ObjectKey(pdf?.pages ?? online),
          empty: correction
              ? 'Vous pourrez aussi l\'ajouter plus tard.'
              : _area.pdfPurpose,
          name:
              pdf?.name ?? (correction ? _area.correctionName : _area.pdfName),
          count: pdf?.pages.length ?? online.length,
          status: pdf != null ? 'prêt à publier' : 'déjà en ligne',
          load: (i) async =>
              pdf != null ? pdf.pages[i] : await widget.repo.page(online[i]),
          reading: _converting == (correction ? 'correction' : 'epreuve'),
          onChoose: free ? () => _choose(correction: correction) : null,
          onRemove: pdf == null || !free
              ? null
              : () => setState(
                  () => correction ? _correction = null : _paper = null,
                ),
        ),
      ],
    );
  }

  Widget _desktop() => ListView(
    padding: const EdgeInsets.all(28),
    children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DesktopPanel(
                children: [const PanelTitle('Informations'), ...fields(true)],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: _pdfPanel(correction: false)),
                  const SizedBox(width: 18),
                  Expanded(child: _pdfPanel(correction: true)),
                ],
              ),
            ],
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final editing = widget.paperId != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? _area.editTitle : _area.publishTitle),
        actions: [
          if (_previous != null)
            IconButton(
              tooltip: _area.deleteTooltip,
              icon: const Icon(Icons.delete_outline),
              onPressed: busy ? null : _delete,
            ),
          if (desktop && !_loading && (!editing || _previous != null))
            EditorActions(
              busy: busy,
              publishLabel: editing ? 'Enregistrer' : 'Publier',
              onPublish: _converting != null ? null : _save,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : editing && _previous == null
          ? Center(child: Text(_area.unavailable))
          : desktop
          ? _desktop()
          : MaquettePage(
              children: [
                ...fields(false),
                SectionTitle('${_area.paperTitle} (PDF)'),
                _file(
                  correction: false,
                  pdf: _paper,
                  online: _previous?.pages.length ?? 0,
                ),
                const SectionTitle('Correction (PDF)'),
                _file(
                  correction: true,
                  pdf: _correction,
                  online: _previous?.correctionPages.length ?? 0,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: maquetteButton(Maquette.blue),
                  onPressed: busy || _converting != null ? null : _save,
                  child: busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : boldLabel(editing ? 'Enregistrer' : 'Publier'),
                ),
              ],
            ),
    );
  }
}
