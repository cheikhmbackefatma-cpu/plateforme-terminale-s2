import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../domain/exercise.dart';
import 'math_text.dart';
import 'stored_image.dart';

/// Saisie de la réponse d'un élève, selon le type de question.
/// Réutilisée par l'entraînement libre et les évaluations.
class QuestionInput extends StatelessWidget {
  const QuestionInput({
    super.key,
    required this.question,
    required this.response,
    required this.onChanged,
    required this.imageLoader,
    this.enabled = true,
    this.showCorrection = false,
    this.allowMultiple,
  });

  final Question question;
  final Object? response;
  final ValueChanged<Object?> onChanged;
  final Future<Uint8List> Function(String) imageLoader;
  final bool enabled;

  /// Colore les bonnes propositions (après vérification).
  final bool showCorrection;

  /// En évaluation, la bonne réponse est inconnue de l'appareil : on autorise
  /// toujours plusieurs cases (ce qui ne révèle rien).
  final bool? allowMultiple;

  @override
  Widget build(BuildContext context) {
    final q = question;
    switch (q.type) {
      case QuestionType.qcm:
      case QuestionType.choixImage:
        final selected = (response as Set<String>?) ?? <String>{};
        final multiple = allowMultiple ?? q.answer.choices.length > 1;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (allowMultiple == null && multiple && !showCorrection)
              const Text('Plusieurs réponses possibles'),
            for (final c in q.choices)
              Card(
                color: showCorrection && q.answer.choices.contains(c.id)
                    ? Colors.green.shade50
                    : null,
                child: CheckboxListTile(
                  value: selected.contains(c.id),
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: enabled
                      ? (v) {
                          final next = multiple ? {...selected} : <String>{};
                          v == true ? next.add(c.id) : next.remove(c.id);
                          onChanged(next);
                        }
                      : null,
                  title: q.type == QuestionType.choixImage && c.image != null
                      ? StoredImage(
                          path: c.image!,
                          loader: imageLoader,
                          height: 160,
                        )
                      : MathText(c.text),
                  secondary: showCorrection && q.answer.choices.contains(c.id)
                      ? const Icon(Icons.check, color: Colors.green)
                      : null,
                ),
              ),
          ],
        );
      case QuestionType.vraiFaux:
        return SegmentedButton<bool>(
          emptySelectionAllowed: true,
          segments: const [
            ButtonSegment(value: true, label: Text('Vrai')),
            ButtonSegment(value: false, label: Text('Faux')),
          ],
          selected: {?response as bool?},
          onSelectionChanged: enabled ? (s) => onChanged(s.firstOrNull) : null,
        );
      case QuestionType.numerique:
      case QuestionType.courte:
        // Clé stable : l'écran d'évaluation reconstruit la question à chaque
        // seconde (chrono) et à chaque frappe. Une clé liée à l'objet
        // recréerait le champ, ce qui ferme le clavier : l'élève ne pouvait
        // plus écrire. On garde donc le même champ tant que c'est la même
        // question.
        return _TextAnswer(
          key: ValueKey(q.id ?? identityHashCode(q)),
          initial: response as String? ?? '',
          numeric: q.type == QuestionType.numerique,
          unit: q.unit,
          enabled: enabled,
          onChanged: onChanged,
        );
    }
  }
}

class _TextAnswer extends StatefulWidget {
  const _TextAnswer({
    super.key,
    required this.initial,
    required this.numeric,
    required this.enabled,
    required this.onChanged,
    this.unit,
  });

  final String initial;
  final bool numeric;
  final bool enabled;
  final String? unit;
  final ValueChanged<Object?> onChanged;

  @override
  State<_TextAnswer> createState() => _TextAnswerState();
}

class _TextAnswerState extends State<_TextAnswer> {
  late final _ctrl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      enabled: widget.enabled,
      keyboardType: widget.numeric
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: widget.numeric ? 'Votre résultat' : 'Votre réponse',
        helperText: widget.numeric
            ? 'Décimal (2,5) ou fraction (5/2)'
            : 'Exemple : ln(2), 1/x, e^2',
        suffixText: widget.unit,
      ),
      onChanged: widget.onChanged,
    );
  }
}
