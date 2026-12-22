import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/bac_repository.dart';
import '../../domain/bac_paper.dart';
import '../epreuves/paper_editor_page.dart';

/// Publier une épreuve du bac, ou la modifier.
class BacEditorPage extends PaperEditorPage<BacPaper> {
  const BacEditorPage({
    super.key,
    required BacRepository super.repo,
    super.paperId,
    super.pick,
    super.convert,
  }) : super(area: bacsenArea);

  @override
  State<BacEditorPage> createState() => _BacEditorPageState();
}

class _BacEditorPageState extends PaperEditorState<BacEditorPage, BacPaper> {
  int _year = DateTime.now().year;
  BacSession _session = BacSession.normale;
  String _subject = bacSubjects.first;

  @override
  void fill(BacPaper p) {
    _year = p.year;
    _session = p.session;
    _subject = p.subject;
  }

  @override
  Future<void> publish({
    BacPaper? previous,
    List<Uint8List>? pages,
    List<Uint8List>? correction,
  }) => (widget.repo as BacRepository).save(
    previous: previous,
    year: _year,
    session: _session,
    subject: _subject,
    pages: pages,
    correction: correction,
  );

  @override
  String? explain(Object error) => error is BacPaperExists
      ? 'Bac $_year, ${_session.label.toLowerCase()}, $_subject : cette '
            'épreuve existe déjà. Modifiez-la depuis la liste.'
      : null;

  @override
  List<Widget> fields(bool desktop) {
    final now = DateTime.now().year;
    final year = select(desktop ? 'Année' : 'Année de l\'épreuve', _year, {
      for (var y = now + 1; y >= 1990; y--) y: '$y',
      // Épreuve plus ancienne déjà enregistrée : garder son année au choix.
      _year: '$_year',
    }, (v) => _year = v);
    final session = select('Session', _session, {
      for (final s in BacSession.values) s: s.label,
    }, (v) => _session = v);
    final subject = select('Matière', _subject, {
      for (final s in {...bacSubjects, _subject}) s: s,
    }, (v) => _subject = v);
    if (!desktop) return [year, session, subject];
    return [
      Row(
        children: [
          SizedBox(width: 150, child: year),
          const SizedBox(width: 16),
          Expanded(child: session),
          const SizedBox(width: 16),
          Expanded(child: subject),
        ],
      ),
    ];
  }
}
