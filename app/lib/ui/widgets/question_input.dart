import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../domain/exercise.dart';
import 'maquette.dart';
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
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Plusieurs réponses possibles',
                  style: TextStyle(color: Maquette.grey),
                ),
              ),
            for (final (i, c) in q.choices.indexed)
              _Option(
                letter: String.fromCharCode(65 + i),
                selected: selected.contains(c.id),
                correct: showCorrection
                    ? q.answer.choices.contains(c.id)
                    : null,
                multiple: multiple,
                onTap: enabled
                    ? () {
                        final next = multiple ? {...selected} : <String>{};
                        selected.contains(c.id)
                            ? next.remove(c.id)
                            : next.add(c.id);
                        onChanged(next);
                      }
                    : null,
                child: q.type == QuestionType.choixImage && c.image != null
                    ? StoredImage(
                        path: c.image!,
                        loader: imageLoader,
                        height: 160,
                      )
                    : MathText(
                        c.text,
                        style: DefaultTextStyle.of(context).style
                            .copyWith(fontSize: 15.5, height: 1.35),
                      ),
              ),
          ],
        );
      case QuestionType.vraiFaux:
        final picked = response as bool?;
        return Row(
          children: [
            for (final v in const [true, false]) ...[
              if (!v) const SizedBox(width: 10),
              Expanded(
                child: _Option(
                  selected: picked == v,
                  correct: showCorrection ? q.answer.boolValue == v : null,
                  onTap: enabled
                      ? () => onChanged(picked == v ? null : v)
                      : null,
                  child: Text(
                    v ? 'Vrai' : 'Faux',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      case QuestionType.numerique:
      case QuestionType.courte:
        if (showCorrection) {
          final given = '${response ?? ''}'.trim();
          final unit = q.unit == null || q.unit!.isEmpty ? '' : ' ${q.unit}';
          return Text(
            given.isEmpty ? 'Sans réponse' : 'Votre réponse : $given$unit',
            style: const TextStyle(fontSize: 15.5),
          );
        }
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

/// Une proposition : lettre, texte, puis case (ou rond si une seule réponse).
/// Après correction, la bonne réponse est verte et une erreur cochée, rouge ;
/// l'icône le dit aussi, pour ne pas dépendre de la couleur.
class _Option extends StatelessWidget {
  const _Option({
    required this.selected,
    required this.child,
    required this.onTap,
    this.letter,
    this.correct,
    this.multiple = false,
  });

  final String? letter;
  final bool selected;

  /// Null tant que la question n'est pas corrigée.
  final bool? correct;
  final bool multiple;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color line, Color fg, IconData icon) = switch (correct) {
      true => (
        Maquette.onlineBg,
        const Color(0xFF2E7D32),
        const Color(0xFF2E7D32),
        Icons.check_circle,
      ),
      false when selected => (
        Maquette.redBg,
        Maquette.red,
        Maquette.red,
        Icons.cancel,
      ),
      _ when selected => (
        Maquette.blueTint,
        Maquette.blue,
        Maquette.blue,
        multiple ? Icons.check_box : Icons.radio_button_checked,
      ),
      _ => (
        Colors.white,
        const Color(0xFFC9D0E3),
        Maquette.grey,
        multiple ? Icons.check_box_outline_blank : Icons.radio_button_unchecked,
      ),
    };
    final strong = selected || correct == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        checked: selected,
        enabled: onTap != null,
        // « Bonne réponse » / « Réponse fausse » pour les lecteurs d'écran.
        hint: switch (correct) {
          true => 'Bonne réponse',
          false when selected => 'Réponse fausse',
          _ => null,
        },
        child: Material(
          color: bg,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: line, width: strong ? 1.6 : 1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    if (letter != null) ...[
                      ExcludeSemantics(
                        child: Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: strong ? fg : Maquette.greyBg,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            letter!,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: strong ? Colors.white : maquetteTintText,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(child: child),
                    const SizedBox(width: 8),
                    Icon(icon, size: 22, color: fg),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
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
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFC9D0E3)),
        ),
      ),
      onChanged: widget.onChanged,
    );
  }
}
