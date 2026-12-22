import 'package:material_ui/material_ui.dart';

import '../../../domain/exercise.dart';
import '../../widgets/maquette.dart';

/// Une réponse est-elle donnée ? (QCM : au moins une case cochée.)
bool isAnswered(Object? response) => switch (response) {
  null => false,
  final String s => s.trim().isNotEmpty,
  final Set<Object?> s => s.isNotEmpty,
  final List<Object?> l => l.isNotEmpty,
  _ => true,
};

/// Résumé court d'une réponse pour la relecture.
String answerSummary(Question q, Object? response) {
  if (!isAnswered(response)) return 'Sans réponse';
  final letters = _letters(q, response);
  if (letters != null) return letters;
  return switch (response) {
    final bool b => b ? 'Vrai' : 'Faux',
    final Set<Object?> s =>
      s.length == 1 ? '1 case cochée' : '${s.length} cases cochées',
    final List<Object?> l =>
      l.length == 1 ? '1 case cochée' : '${l.length} cases cochées',
    _ => _short(
      '$response${q.unit == null || q.unit!.isEmpty ? '' : ' ${q.unit}'}',
    ),
  };
}

/// QCM : lettres des propositions cochées (« B », « A, C »), dans l'ordre
/// affiché. Null si une case ne correspond à aucune proposition connue.
String? _letters(Question q, Object? response) {
  if (!q.type.hasChoices || response is! Iterable<Object?>) return null;
  final picked = response.toSet();
  final idx = [
    for (final (i, c) in q.choices.indexed)
      if (picked.contains(c.id)) i,
  ];
  if (idx.length != picked.length) return null;
  return idx.map((i) => String.fromCharCode(65 + i)).join(', ');
}

String _typeLabel(QuestionType t) => switch (t) {
  QuestionType.qcm => 'QCM',
  QuestionType.vraiFaux => 'Vrai/Faux',
  QuestionType.numerique => 'Numérique',
  QuestionType.courte => 'Réponse courte',
  QuestionType.choixImage => 'Image',
};

String _short(String s) {
  final t = s.trim().replaceAll(RegExp(r'\s+'), ' ');
  return t.length <= 24 ? t : '${t.substring(0, 23)}…';
}

/// Choix de l'élève sur l'écran de relecture.
sealed class ReviewChoice {}

/// Revenir à la copie, éventuellement sur une question (index dans l'ordre).
class BackToCopy extends ReviewChoice {
  BackToCopy([this.index]);
  final int? index;
}

/// Rendre la copie pour de bon.
class SubmitCopy extends ReviewChoice {}

/// Relecture avant de rendre : chaque question avec la réponse donnée, celles
/// sans réponse en rouge. Évite de rendre sa copie par erreur.
class ReviewSheet extends StatelessWidget {
  const ReviewSheet({
    super.key,
    required this.questions,
    required this.responses,
    required this.remaining,
    this.paperReminder = false,
  });

  /// Questions dans l'ordre de la copie.
  final List<Question> questions;
  final Map<String, Object?> responses;

  /// Temps restant, déjà mis en forme (« 12:40 »).
  final String remaining;

  /// Rappel : partie rédigée sur papier à photographier après l'envoi.
  final bool paperReminder;

  @override
  Widget build(BuildContext context) {
    final missing = questions.where((q) => !isAnswered(responses[q.id])).length;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Relire ma copie'),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.timer_outlined, size: 17, color: _ink),
                const SizedBox(width: 4),
                Text(
                  remaining,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              NoticeBox(
                color: missing == 0 ? Maquette.greenBg : Maquette.orangeBg,
                accent: missing == 0 ? Colors.green.shade700 : Maquette.orange,
                child: Text.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 16, height: 1.2),
                    children: [
                      TextSpan(
                        text: missing == 0
                            ? 'Toutes les questions ont une réponse.'
                            : missing == 1
                            ? '1 question sans réponse.'
                            : '$missing questions sans réponse.',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const TextSpan(
                        text: ' Touchez une question pour y revenir.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              for (final (i, q) in questions.indexed)
                _row(context, i, q, isAnswered(responses[q.id])),
              if (paperReminder)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Après l\'envoi, vous photographierez votre copie papier.',
                    style: TextStyle(color: Maquette.grey, fontSize: 15),
                  ),
                ),
              const SizedBox(height: 8),
              const Text(
                'Après l\'envoi, vous ne pourrez plus modifier vos réponses.',
                style: TextStyle(color: Maquette.grey, fontSize: 15),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                style: maquetteButton(Maquette.blue),
                icon: const Icon(Icons.arrow_back, size: 18),
                onPressed: () =>
                    Navigator.pop<ReviewChoice>(context, BackToCopy()),
                label: boldLabel('Revenir à ma copie'),
              ),
              const SizedBox(height: 10),
              FilledButton(
                style: maquetteButton(Maquette.red),
                onPressed: () =>
                    Navigator.pop<ReviewChoice>(context, SubmitCopy()),
                child: boldLabel('Rendre définitivement'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const _ink = Color(0xFF1F3A7A);

  Widget _row(BuildContext context, int i, Question q, bool answered) {
    final style = TextStyle(
      fontSize: 17,
      color: answered ? Colors.black87 : Maquette.red,
      fontWeight: answered ? FontWeight.normal : FontWeight.bold,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: answered ? Maquette.greenBg : Maquette.redBg,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.pop<ReviewChoice>(context, BackToCopy(i)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Question ${i + 1} · ${_typeLabel(q.type)}',
                    style: style,
                  ),
                ),
                Text(
                  answered ? answerSummary(q, responses[q.id]) : 'Sans réponse',
                  style: style,
                ),
                const SizedBox(width: 4),
                Icon(
                  answered ? Icons.check : Icons.chevron_right,
                  size: 20,
                  color: style.color,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
