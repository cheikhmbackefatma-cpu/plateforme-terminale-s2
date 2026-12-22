import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/exercise_repository.dart';
import '../../../domain/exercise.dart';
import '../../desktop.dart';
import '../../desktop_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/maquette.dart';
import '../../widgets/math_text.dart';
import '../../widgets/stored_image.dart';

/// Champ texte avec aperçu des formules LaTeX en dessous.
class LatexField extends StatefulWidget {
  const LatexField({
    super.key,
    required this.label,
    required this.initial,
    required this.onChanged,
    this.minLines = 1,
    this.help = true,
  });

  final String label;
  final String initial;
  final ValueChanged<String> onChanged;
  final int minLines;

  /// Rappel de l'écriture des formules sous le champ.
  final bool help;

  @override
  State<LatexField> createState() => _LatexFieldState();
}

class _LatexFieldState extends State<LatexField> {
  late final _ctrl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final field = TextField(
      controller: _ctrl,
      minLines: widget.minLines,
      maxLines: null,
      decoration: InputDecoration(
        labelText: desktop ? null : widget.label,
        helperText: widget.help
            ? r'Formules entre $...$, par exemple $\frac{1}{x}$'
            : null,
      ),
      onChanged: (v) {
        widget.onChanged(v);
        setState(() {});
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (desktop) Labeled(widget.label, child: field) else field,
        if (_ctrl.text.contains(r'$'))
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(8),
            decoration: desktop
                ? BoxDecoration(
                    color: Maquette.blueTint,
                    borderRadius: BorderRadius.circular(8),
                  )
                : BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                  ),
            child: MathText(_ctrl.text),
          ),
      ],
    );
  }
}

/// Édition d'une question et de sa bonne réponse, avec la case de vérification.
class QuestionEditor extends StatefulWidget {
  const QuestionEditor({
    super.key,
    required this.index,
    required this.question,
    required this.repo,
    required this.onChanged,
    required this.onDelete,
    this.onMoveUp,
  });

  final int index;
  final Question question;
  final ExerciseRepository repo;
  final VoidCallback onChanged;
  final VoidCallback onDelete;
  final VoidCallback? onMoveUp;

  @override
  State<QuestionEditor> createState() => _QuestionEditorState();
}

class _QuestionEditorState extends State<QuestionEditor> {
  Question get q => widget.question;

  /// Toute modification de la bonne réponse oblige à la revérifier.
  void _answerChanged(VoidCallback change) {
    setState(() {
      change();
      q.verified = false;
    });
    widget.onChanged();
  }

  void _changed(VoidCallback change) {
    setState(change);
    widget.onChanged();
  }

  String _nextChoiceId() {
    for (var c = 97; c < 123; c++) {
      final id = String.fromCharCode(c);
      if (!q.choices.any((x) => x.id == id)) return id;
    }
    return 'z${q.choices.length}';
  }

  Future<void> _pickChoiceImage(Choice choice) async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 80,
    );
    if (file == null) return;
    try {
      final path = await widget.repo.uploadImage(
        await file.readAsBytes(),
        file.name,
      );
      _answerChanged(() => choice.image = path);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final problems = q.problems();
    final desktop = isDesktop(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (desktop) ...[
              RowBadge(text: '${widget.index + 1}'),
              const SizedBox(width: 12),
            ],
            Text(
              desktop
                  ? q.type.label
                  : 'Question ${widget.index + 1} · ${q.type.label}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const Spacer(),
            SizedBox(
              width: 90,
              child: TextFormField(
                initialValue: _fmt(q.points),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Points',
                  isDense: true,
                ),
                onChanged: (v) => _changed(
                  () => q.points = double.tryParse(v.replaceAll(',', '.')) ?? 0,
                ),
              ),
            ),
            if (widget.onMoveUp != null)
              IconButton(
                tooltip: 'Monter',
                icon: const Icon(Icons.arrow_upward),
                onPressed: widget.onMoveUp,
              ),
            IconButton(
              tooltip: 'Supprimer la question',
              icon: const Icon(Icons.delete_outline),
              onPressed: widget.onDelete,
            ),
          ],
        ),
        const SizedBox(height: 8),
        LatexField(
          label: 'Énoncé de la question',
          help: !desktop,
          initial: q.prompt,
          onChanged: (v) => _changed(() => q.prompt = v),
        ),
        const SizedBox(height: 12),
        ..._answerEditor(context),
        const SizedBox(height: 12),
        LatexField(
          label: 'Corrigé détaillé',
          help: !desktop,
          initial: q.explanation,
          minLines: 2,
          onChanged: (v) => _changed(() => q.explanation = v),
        ),
        const SizedBox(height: 8),
        for (final p in problems)
          Text('• $p', style: TextStyle(color: scheme.error)),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: q.verified,
          tileColor: q.verified
              ? null
              : desktop
              ? Maquette.orangeBg
              : scheme.errorContainer,
          title: const Text('J\'ai vérifié la bonne réponse'),
          subtitle: const Text('Obligatoire avant publication'),
          onChanged: problems.isEmpty
              ? (v) => _changed(() => q.verified = v ?? false)
              : null,
        ),
      ],
    );
    if (desktop) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DesktopPanel(children: [content]),
      );
    }
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(padding: const EdgeInsets.all(12), child: content),
    );
  }

  List<Widget> _answerEditor(BuildContext context) {
    // Sur ordinateur, le nom du champ est au-dessus : la case et la croix
    // descendent à la hauteur du champ.
    final top = isDesktop(context) && q.type == QuestionType.qcm ? 24.0 : 0.0;
    switch (q.type) {
      case QuestionType.qcm:
      case QuestionType.choixImage:
        return [
          Text(
            'Propositions (cochez la ou les bonnes réponses)',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          for (final c in q.choices)
            Padding(
              key: ObjectKey(c),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: top),
                    child: Checkbox(
                      value: q.answer.choices.contains(c.id),
                      onChanged: (v) => _answerChanged(
                        () => v == true
                            ? q.answer.choices.add(c.id)
                            : q.answer.choices.remove(c.id),
                      ),
                    ),
                  ),
                  Expanded(
                    child: q.type == QuestionType.choixImage
                        ? Row(
                            children: [
                              if (c.image != null)
                                Expanded(
                                  child: StoredImage(
                                    path: c.image!,
                                    loader: widget.repo.image,
                                    height: 120,
                                  ),
                                ),
                              TextButton.icon(
                                icon: const Icon(Icons.image),
                                label: Text(
                                  c.image == null
                                      ? 'Choisir l\'image'
                                      : 'Changer',
                                ),
                                onPressed: () => _pickChoiceImage(c),
                              ),
                            ],
                          )
                        : LatexField(
                            label: 'Proposition ${c.id.toUpperCase()}',
                            help: !isDesktop(context),
                            initial: c.text,
                            onChanged: (v) => _changed(() => c.text = v),
                          ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: top),
                    child: IconButton(
                      tooltip: 'Retirer',
                      icon: const Icon(Icons.close),
                      onPressed: () => _answerChanged(() {
                        q.choices.remove(c);
                        q.answer.choices.remove(c.id);
                      }),
                    ),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Ajouter une proposition'),
              onPressed: () => _answerChanged(
                () => q.choices.add(Choice(id: _nextChoiceId())),
              ),
            ),
          ),
        ];
      case QuestionType.vraiFaux:
        return [
          SegmentedButton<bool>(
            emptySelectionAllowed: true,
            segments: const [
              ButtonSegment(value: true, label: Text('Vrai')),
              ButtonSegment(value: false, label: Text('Faux')),
            ],
            selected: {?q.answer.boolValue},
            onSelectionChanged: (s) =>
                _answerChanged(() => q.answer.boolValue = s.firstOrNull),
          ),
        ];
      case QuestionType.numerique:
        return [
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  initialValue: q.answer.number == null
                      ? ''
                      : _fmt(q.answer.number!),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Valeur attendue',
                  ),
                  onChanged: (v) => _answerChanged(
                    () => q.answer.number = double.tryParse(
                      v.replaceAll(',', '.'),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  initialValue: _fmt(q.answer.tolerance),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Tolérance ±'),
                  onChanged: (v) => _answerChanged(
                    () => q.answer.tolerance =
                        double.tryParse(v.replaceAll(',', '.')) ?? 0,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  initialValue: q.unit ?? '',
                  decoration: const InputDecoration(labelText: 'Unité'),
                  onChanged: (v) => _changed(
                    () => q.unit = v.trim().isEmpty ? null : v.trim(),
                  ),
                ),
              ),
            ],
          ),
        ];
      case QuestionType.courte:
        return [
          TextFormField(
            initialValue: q.answer.accepted.join('\n'),
            minLines: 2,
            maxLines: null,
            decoration: const InputDecoration(
              labelText: 'Réponses acceptées (une par ligne)',
              helperText: 'Majuscules, espaces et écritures ln(2) / ln 2 sont tolérées.',
            ),
            onChanged: (v) => _answerChanged(
              () => q.answer.accepted = v
                  .split('\n')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList(),
            ),
          ),
        ];
    }
  }
}

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();
