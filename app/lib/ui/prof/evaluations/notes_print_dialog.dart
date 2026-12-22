import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../../domain/liste_notes.dart';
import '../../desktop_widgets.dart';
import '../../widgets/common.dart';

/// Imprimer la liste des notes d'une évaluation, ou la garder en PDF.
class NotesPrintDialog extends StatefulWidget {
  const NotesPrintDialog({
    super.key,
    required this.titre,
    required this.classe,
    required this.date,
    required this.lignes,
  });

  final String titre;
  final String classe;
  final DateTime date;
  final List<LigneNote> lignes;

  @override
  State<NotesPrintDialog> createState() => _NotesPrintDialogState();
}

class _NotesPrintDialogState extends State<NotesPrintDialog> {
  bool _busy = false;

  Future<Uint8List> _pdf() async => buildNotesPdf(
    widget.lignes,
    titre: widget.titre,
    classe: widget.classe,
    date: widget.date,
    regular: await rootBundle.load('assets/pdf/Roboto-Regular.ttf'),
    bold: await rootBundle.load('assets/pdf/Roboto-Bold.ttf'),
  );

  /// « Devoir n°3 – Suites » → « Notes-Devoir-n-3-Suites ».
  String get _fileName => 'Notes ${widget.titre}'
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
      title: const Text('Liste des notes'),
      content: Text(
        '${widget.titre}\n'
        '${compte(widget.lignes.length, 'élève')}, par ordre alphabétique'
        '${sans > 0 ? ', dont $sans sans note (la raison est écrite).' : '.'}',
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
