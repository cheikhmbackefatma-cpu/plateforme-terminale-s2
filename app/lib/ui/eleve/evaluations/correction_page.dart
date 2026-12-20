import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/exercise.dart';
import '../../../domain/paper.dart';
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
                  PaperFeedback(repo: repo, attemptId: attemptId),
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

/// Correction de la partie rédigée (grille, remarques, commentaire), affichée
/// seulement une fois la copie papier corrigée par le prof.
class PaperFeedback extends StatelessWidget {
  const PaperFeedback({super.key, required this.repo, required this.attemptId});

  final EvaluationRepository repo;
  final String attemptId;

  Future<(AttemptRow, EvaluationInfo, String?)?> _load() async {
    final a = await repo.attempt(attemptId);
    if (a.paperStatus != 'corrigee') return null;
    return (
      a,
      await repo.get(a.evaluationId),
      await repo.correctedCopyPath(a.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _load(),
      builder: (context, snap) {
        final data = snap.data;
        if (data == null) return const SizedBox.shrink();
        final (a, e, correctedPath) = data;
        final theme = Theme.of(context);
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Partie rédigée : ${formatPoints(a.paperScore ?? 0)} / '
                  '${formatPoints(e.paperPoints)} points',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                for (final c in e.rubric)
                  Row(
                    children: [
                      Expanded(child: Text(c.label)),
                      Text(
                        '${formatPoints(a.paperRubric[c.id] ?? 0)} / '
                        '${formatPoints(c.points)}',
                      ),
                    ],
                  ),
                if (a.paperAnnotations.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Remarques', style: theme.textTheme.titleSmall),
                  for (final n in a.paperAnnotations)
                    Text('Page ${n.page} : ${n.text}'),
                ],
                if ((a.paperComment ?? '').isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    a.paperComment!,
                    style: const TextStyle(fontStyle: FontStyle.italic),
                  ),
                ],
                if (correctedPath != null) ...[
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('Voir ma copie corrigée'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CorrectedCopyPage(
                          repo: repo,
                          path: correctedPath,
                          title: e.title,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Copie annotée par le prof, que l'élève peut lire et enregistrer.
class CorrectedCopyPage extends StatelessWidget {
  const CorrectedCopyPage({
    super.key,
    required this.repo,
    required this.path,
    required this.title,
  });

  final EvaluationRepository repo;
  final String path;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ma copie corrigée')),
      body: PdfPreview(
        build: (_) => repo.paperPdf(path),
        allowPrinting: true,
        allowSharing: true,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        pdfFileName: 'copie-corrigee-$title.pdf',
      ),
    );
  }
}
