import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/dev_repository.dart';
import '../../domain/bac_paper.dart' show bacSubjects;
import '../../domain/dev_paper.dart';
import '../epreuves/paper_editor_page.dart';

/// Publier un devoir dans DevSen, ou le modifier.
class DevEditorPage extends PaperEditorPage<DevPaper> {
  const DevEditorPage({
    super.key,
    required DevRepository super.repo,
    super.paperId,
    super.pick,
    super.convert,
  }) : super(area: devsenArea);

  @override
  State<DevEditorPage> createState() => _DevEditorPageState();
}

class _DevEditorPageState extends PaperEditorState<DevEditorPage, DevPaper> {
  final _description = TextEditingController();
  String _subject = bacSubjects.first;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  @override
  void fill(DevPaper p) {
    _description.text = p.description;
    _subject = p.subject;
  }

  @override
  String? missing() => _description.text.trim().isEmpty
      ? 'Écrivez d\'abord la description du devoir.'
      : null;

  @override
  Future<void> publish({
    DevPaper? previous,
    List<Uint8List>? pages,
    List<Uint8List>? correction,
  }) => (widget.repo as DevRepository).save(
    previous: previous,
    description: _description.text.trim(),
    subject: _subject,
    pages: pages,
    correction: correction,
  );

  @override
  List<Widget> fields(bool desktop) {
    final description = labeled(
      'Description',
      (decoration) => TextField(
        controller: _description,
        enabled: !busy,
        maxLength: 120,
        // Deux lignes sur téléphone : une description y tient rarement en une.
        minLines: desktop ? 1 : 2,
        maxLines: desktop ? 1 : 3,
        textCapitalization: TextCapitalization.sentences,
        decoration: decoration.copyWith(
          hintText: 'Ex. : Devoir n°1, lycée, année',
          alignLabelWithHint: true,
          counterText: '',
        ),
      ),
    );
    final subject = select('Matière', _subject, {
      for (final s in {...bacSubjects, _subject}) s: s,
    }, (v) => _subject = v);
    if (!desktop) return [description, subject];
    return [
      Row(
        children: [
          Expanded(flex: 2, child: description),
          const SizedBox(width: 16),
          Expanded(child: subject),
        ],
      ),
    ];
  }
}
