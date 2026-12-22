import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../../data/local/local_store.dart';
import '../../../domain/liste_notes.dart';
import '../../desktop_widgets.dart';
import '../../widgets/common.dart';

/// Imprimer la liste des notes d'une évaluation, ou la garder en PDF.
class NotesPrintDialog extends StatefulWidget {
  const NotesPrintDialog({
    super.key,
    required this.store,
    required this.enTete,
    required this.lignes,
  });

  final LocalStore store;

  /// Sans l'établissement, que le prof écrit dans la fenêtre.
  final EnTeteNotes enTete;
  final List<LigneNote> lignes;

  @override
  State<NotesPrintDialog> createState() => _NotesPrintDialogState();
}

class _NotesPrintDialogState extends State<NotesPrintDialog> {
  static const _key = 'etablissement';
  final _school = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.store
        .read(_key)
        .then((v) {
          if (mounted && v != null && _school.text.isEmpty) _school.text = v;
        })
        .catchError((_) {});
  }

  @override
  void dispose() {
    _school.dispose();
    super.dispose();
  }

  Future<Uint8List> _pdf() async {
    final e = widget.enTete;
    final school = _school.text.trim();
    // Gardé pour la prochaine fois ; sans importance si ça échoue.
    try {
      await widget.store.write(_key, school);
    } catch (_) {}
    return buildNotesPdf(
      widget.lignes,
      enTete: (
        etablissement: school,
        professeur: e.professeur,
        classe: e.classe,
        annee: e.annee,
        titre: e.titre,
        date: e.date,
        dureeMinutes: e.dureeMinutes,
      ),
      logo: Uint8List.sublistView(
        await rootBundle.load('assets/marque/logo.png'),
      ),
      regular: await rootBundle.load('assets/pdf/Roboto-Regular.ttf'),
      bold: await rootBundle.load('assets/pdf/Roboto-Bold.ttf'),
    );
  }

  /// « Devoir n°3 – Suites » → « Notes-Devoir-n-3-Suites ».
  String get _fileName => 'Notes ${widget.enTete.titre}'
      .replaceAll(RegExp(r'[^A-Za-zÀ-ÿ0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  Future<void> _run(Future<bool> Function(Uint8List pdf) action) async {
    setState(() => _busy = true);
    try {
      await action(await _pdf());
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sans = widget.lignes.where((l) => l.note == null).length;
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      title: const Text('Feuille de notes'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${widget.enTete.titre}\n'
            '${compte(widget.lignes.length, 'élève')}, par ordre alphabétique'
            '${sans > 0 ? ', dont $sans sans note (la raison est écrite).' : '.'}',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _school,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Établissement (facultatif)',
              helperText: 'Écrit en haut de la feuille.',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () => _run(
                  (pdf) =>
                      Printing.sharePdf(bytes: pdf, filename: '$_fileName.pdf'),
                ),
          child: const Text('Enregistrer en PDF'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          icon: const Icon(Icons.print, size: 20),
          label: const Text('Imprimer'),
          onPressed: _busy
              ? null
              : () => _run(
                  (pdf) => Printing.layoutPdf(
                    name: _fileName,
                    format: PdfPageFormat.a4,
                    onLayout: (_) => pdf,
                  ),
                ),
        ),
      ],
    );
  }
}
