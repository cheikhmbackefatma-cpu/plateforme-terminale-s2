import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/exercise.dart';
import '../../widgets/math_text.dart';
import '../../widgets/question_input.dart';

/// Corrigé d'une copie : réponses de l'élève, bonnes réponses, explications.
/// Disponible pour l'élève après la fermeture de l'évaluation.
class CorrectionPage extends StatelessWidget {
  const CorrectionPage({
    super.key,
    required this.repo,
    required this.attemptId,
    this.title = 'Corrigé',
  });

  final EvaluationRepository repo;
  final String attemptId;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: FutureBuilder<List<CorrectionRow>>(
        future: repo.correction(attemptId),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  snap.error.toString().contains('fermeture')
                      ? 'Le corrigé sera disponible après la fermeture de l\'évaluation.'
                      : 'Corrigé indisponible (connexion requise).',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final rows = snap.data!;
          final score = rows
              .where((r) => r.correct)
              .fold<double>(0, (s, r) => s + r.question.points);
          final total = rows.fold<double>(0, (s, r) => s + r.question.points);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Partie corrigée automatiquement : $score / $total points',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final (i, r) in rows.indexed)
                    Card(
                      margin: const EdgeInsets.symmetric(vertical: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  r.correct ? Icons.check_circle : Icons.cancel,
                                  color: r.correct
                                      ? Colors.green.shade700
                                      : Colors.red.shade700,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Question ${i + 1} · ${r.question.points} pt',
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            MathText(r.question.prompt),
                            const SizedBox(height: 8),
                            QuestionInput(
                              question: r.question,
                              response: r.response,
                              enabled: false,
                              showCorrection: true,
                              imageLoader: (_) async =>
                                  throw UnsupportedError(''),
                              onChanged: (_) {},
                            ),
                            if (r.question.type == QuestionType.numerique)
                              Text(
                                'Valeur attendue : ${r.question.answer.number}',
                              ),
                            if (r.question.type == QuestionType.courte)
                              Text(
                                'Réponse attendue : ${r.question.answer.accepted.join(' ou ')}',
                              ),
                            if (r.question.type == QuestionType.vraiFaux)
                              Text(
                                'Réponse attendue : ${r.question.answer.boolValue == true ? 'Vrai' : 'Faux'}',
                              ),
                            if (r.question.explanation.isNotEmpty)
                              Container(
                                margin: const EdgeInsets.only(top: 8),
                                padding: const EdgeInsets.all(10),
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                child: MathText(
                                  'Corrigé : ${r.question.explanation}',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
