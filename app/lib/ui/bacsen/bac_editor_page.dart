import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/bac_repository.dart';
import '../../domain/bac_paper.dart';
import '../../domain/pdf_pages.dart';
import '../prof/exercices/pdf_exercise_page.dart'
    show PdfConverter, PdfPicker, pickPdfFile;
import '../widgets/common.dart';
import '../widgets/maquette.dart';

/// Publier une épreuve du bac, ou la modifier ([paperId]) : changer les PDF,
/// ajouter la correction, supprimer.
class BacEditorPage extends StatefulWidget {
  const BacEditorPage({
    super.key,
    required this.repo,
    this.paperId,
    this.pick = pickPdfFile,
    this.convert = pdfToPageImages,
  });

  final BacRepository repo;
  final String? paperId;
  final PdfPicker pick;
  final PdfConverter convert;

  @override
  State<BacEditorPage> createState() => _BacEditorPageState();
}

typedef _Pdf = ({String name, List<Uint8List> pages});

class _BacEditorPageState extends State<BacEditorPage> {
  BacPaper? _previous;
  bool _loading = false;
  int _year = DateTime.now().year;
  BacSession _session = BacSession.normale;
  String _subject = bacSubjects.first;
  _Pdf? _paper;
  _Pdf? _correction;
  bool _notify = true;

  /// PDF en cours de conversion : 'epreuve', 'correction' ou null.
  String? _converting;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.paperId != null) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final p = await widget.repo.byId(widget.paperId!);
      if (p == null) throw Exception('Épreuve introuvable');
      _previous = p;
      _year = p.year;
      _session = p.session;
      _subject = p.subject;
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
    if (_paper == null && _previous == null) {
      showInfo(context, 'Choisissez d\'abord le PDF de l\'épreuve.');
      return;
    }
    setState(() => _busy = true);
    try {
      final id = await widget.repo.save(
        previous: _previous,
        year: _year,
        session: _session,
        subject: _subject,
        pages: _paper?.pages,
        correction: _correction?.pages,
      );
      // Une simple retouche ne dérange pas les élèves.
      final news = _previous == null || _correction != null;
      final sent = !_notify || !news
          ? null
          : await widget.repo.notifyStudents(id, correction: _previous != null);
      if (!mounted) return;
      showInfo(context, switch (sent) {
        true => 'Publié : les élèves sont prévenus.',
        false =>
          'Publié. La notification n\'est pas partie, mais les élèves voient '
              'l\'épreuve dans BacSen.',
        null => 'Publié : les élèves voient l\'épreuve dans BacSen.',
      });
      Navigator.of(context).pop();
    } on BacPaperExists {
      if (mounted) {
        showInfo(
          context,
          'Bac $_year, ${_session.label.toLowerCase()}, $_subject : cette '
          'épreuve existe déjà. Modifiez-la depuis la liste.',
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer cette épreuve ?'),
        content: const Text(
          'L\'épreuve et sa correction disparaissent pour tous les élèves.',
        ),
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
    setState(() => _busy = true);
    try {
      await widget.repo.delete(_previous!);
      if (!mounted) return;
      showInfo(context, 'Épreuve supprimée.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _select<T>(
    String label,
    T value,
    Map<T, String> options,
    ValueChanged<T> onChanged,
  ) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 10),
    child: DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final e in options.entries)
          DropdownMenuItem(value: e.key, child: Text(e.value)),
      ],
      onChanged: _busy ? null : (v) => setState(() => onChanged(v as T)),
    ),
  );

  Widget _file({
    required bool correction,
    required _Pdf? pdf,
    required int online,
  }) {
    final busy = _converting == (correction ? 'correction' : 'epreuve');
    final (title, detail) = busy
        ? ('Lecture du PDF…', 'Quelques secondes')
        : pdf != null
        ? (pdf.name, '${pdf.pages.length} page(s) · prêt à publier')
        : online > 0
        ? ('Déjà en ligne', '$online page(s) · touchez pour remplacer')
        : (
            'Choisir le fichier',
            correction
                ? 'Facultatif : à ajouter plus tard si besoin'
                : 'PDF de l\'épreuve',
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
        trailing: busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : pdf != null
            ? IconButton(
                tooltip: 'Retirer ce fichier',
                icon: const Icon(Icons.close),
                onPressed: _busy
                    ? null
                    : () => setState(
                        () => correction ? _correction = null : _paper = null,
                      ),
              )
            : const Icon(Icons.upload, color: Maquette.blue),
        onTap: _busy || _converting != null
            ? null
            : () => _choose(correction: correction),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.paperId != null;
    final now = DateTime.now().year;
    final years = {
      for (var y = now + 1; y >= 1990; y--) y: '$y',
      // Épreuve plus ancienne déjà enregistrée : garder son année au choix.
      _year: '$_year',
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Modifier l\'épreuve' : 'Publier une épreuve'),
        actions: [
          if (_previous != null)
            IconButton(
              tooltip: 'Supprimer l\'épreuve',
              icon: const Icon(Icons.delete_outline),
              onPressed: _busy ? null : _delete,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : editing && _previous == null
          ? const Center(child: Text('Épreuve indisponible.'))
          : MaquettePage(
              children: [
                _select('Année de l\'épreuve', _year, years, (v) => _year = v),
                _select('Session', _session, {
                  for (final s in BacSession.values) s: s.label,
                }, (v) => _session = v),
                _select('Matière', _subject, {
                  for (final s in {...bacSubjects, _subject}) s: s,
                }, (v) => _subject = v),
                const SectionTitle('Épreuve (PDF)'),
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
                Material(
                  color: Maquette.greyBg,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: SwitchListTile(
                    secondary: const Icon(
                      Icons.notifications,
                      color: Maquette.blue,
                    ),
                    title: const Text('Prévenir les élèves'),
                    subtitle: const Text('Notification sur leur téléphone'),
                    value: _notify,
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => _notify = v),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: maquetteButton(Maquette.blue),
                  onPressed: _busy || _converting != null ? null : _save,
                  child: _busy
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
