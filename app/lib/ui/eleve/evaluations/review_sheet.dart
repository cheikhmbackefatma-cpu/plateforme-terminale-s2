import 'package:material_ui/material_ui.dart';

import '../../../domain/exercise.dart';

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
    final scheme = Theme.of(context).colorScheme;
    final missing = questions.where((q) => !isAnswered(responses[q.id])).length;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Relire ma copie'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Chip(
              avatar: const Icon(Icons.timer, size: 18),
              label: Text(remaining),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: missing == 0
                    ? scheme.secondaryContainer
                    : scheme.errorContainer,
                child: ListTile(
                  leading: Icon(
                    missing == 0 ? Icons.task_alt : Icons.warning_amber,
                  ),
                  title: Text(
                    missing == 0
                        ? 'Toutes les questions ont une réponse.'
                        : missing == 1
                        ? '1 question sans réponse.'
                        : '$missing questions sans réponse.',
                  ),
                  subtitle: const Text('Touchez une question pour y revenir.'),
                ),
              ),
              const SizedBox(height: 8),
              for (final (i, q) in questions.indexed)
                _row(context, i, q, isAnswered(responses[q.id])),
              if (paperReminder)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Après l\'envoi, vous photographierez votre copie papier.',
                  ),
                ),
              const SizedBox(height: 12),
              const Text(
                'Après l\'envoi, vous ne pourrez plus modifier vos réponses.',
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.arrow_back),
                label: const Text('Revenir à ma copie'),
                onPressed: () =>
                    Navigator.pop<ReviewChoice>(context, BackToCopy()),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                ),
                icon: const Icon(Icons.send),
                label: const Text('Rendre définitivement'),
                onPressed: () =>
                    Navigator.pop<ReviewChoice>(context, SubmitCopy()),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, int i, Question q, bool answered) {
    final scheme = Theme.of(context).colorScheme;
    final color = answered ? null : scheme.error;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      color: answered ? null : scheme.errorContainer.withValues(alpha: 0.5),
      child: ListTile(
        dense: true,
        title: Text(
          'Question ${i + 1} · ${_typeLabel(q.type)}',
          style: TextStyle(
            color: color,
            fontWeight: answered ? null : FontWeight.bold,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              answerSummary(q, responses[q.id]),
              style: TextStyle(
                color: color,
                fontWeight: answered ? null : FontWeight.bold,
              ),
            ),
            const SizedBox(width: 6),
            Icon(answered ? Icons.check : Icons.chevron_right, color: color),
          ],
        ),
        onTap: () => Navigator.pop<ReviewChoice>(context, BackToCopy(i)),
      ),
    );
  }
}
