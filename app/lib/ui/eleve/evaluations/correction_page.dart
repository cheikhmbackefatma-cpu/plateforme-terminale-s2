import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/exercise.dart';
import '../../../domain/paper.dart';
import '../../desktop.dart';
import '../../widgets/maquette.dart';
import '../../widgets/question_input.dart';
import '../eleve_widgets.dart';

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
            final closed = snap.error.toString().contains('fermeture');
            return Center(
              child: EmptyState(
                icon: closed ? Icons.schedule : Icons.cloud_off,
                title: closed
                    ? 'Corrigé pas encore disponible'
                    : 'Corrigé indisponible',
                detail: closed
                    ? 'Le corrigé sera disponible après la fermeture de l\'évaluation.'
                    : 'Une connexion internet est nécessaire.',
              ),
            );
          }
          final rows = snap.data!;
          final right = rows.where((r) => r.correct);
          final score = right.fold<double>(0, (s, r) => s + r.question.points);
          final total = rows.fold<double>(0, (s, r) => s + r.question.points);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (rows.isNotEmpty)
                    EvenRow(
                      children: [
                        FigureTile(
                          label: 'Questions justes',
                          value: '${right.length}',
                          suffix: '/ ${rows.length}',
                        ),
                        FigureTile(
                          label: 'Points obtenus',
                          value: formatPoints(score),
                          suffix: '/ ${formatPoints(total)}',
                        ),
                      ],
                    ),
                  PaperFeedback(repo: repo, attemptId: attemptId),
                  if (rows.isNotEmpty)
                    const SectionTitle('Question par question'),
                  for (final (i, r) in rows.indexed)
                    QuestionCard(
                      number: i + 1,
                      points: r.question.points,
                      prompt: r.question.prompt,
                      tag: r.correct
                          ? const StatusTag.ok('Juste')
                          : const StatusTag(
                              'À revoir',
                              bg: Color(0xFFFAD4D0),
                              fg: Color(0xFF8E1B1B),
                            ),
                      children: [
                        QuestionInput(
                          question: r.question,
                          response: r.response,
                          enabled: false,
                          showCorrection: true,
                          imageLoader: (_) async => throw UnsupportedError(''),
                          onChanged: (_) {},
                        ),
                        ExplanationBox(
                          expected: switch (r.question.type) {
                            QuestionType.numerique =>
                              'Valeur attendue : '
                                  '${frenchNumber(r.question.answer.number)}',
                            QuestionType.courte =>
                              'Réponse attendue : '
                                  '${r.question.answer.accepted.join(' ou ')}',
                            _ => null,
                          },
                          explanation: r.question.explanation,
                        ),
                      ],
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
        return StudentCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _line(
                'Partie rédigée',
                '${formatPoints(a.paperScore ?? 0)} / '
                    '${formatPoints(e.paperPoints)}',
                const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              for (final c in e.rubric) ...[
                eleveRowLine,
                _line(
                  c.label,
                  '${formatPoints(a.paperRubric[c.id] ?? 0)} / '
                  '${formatPoints(c.points)}',
                  const TextStyle(fontSize: 14.5),
                ),
              ],
              if (a.paperAnnotations.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Remarques',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                for (final n in a.paperAnnotations)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Page ${n.page} : ${n.text}'),
                  ),
              ],
              if ((a.paperComment ?? '').isNotEmpty)
                NoticeBox(
                  margin: const EdgeInsets.only(top: 12),
                  color: Maquette.blueTint,
                  accent: Maquette.blue,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Commentaire du professeur',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        a.paperComment!,
                        style: const TextStyle(height: 1.4),
                      ),
                    ],
                  ),
                ),
              if (correctedPath != null) ...[
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: maquetteButton(Maquette.blue),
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
        );
      },
    );
  }

  Widget _line(String label, String value, TextStyle style) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(child: Text(label, style: style)),
        const SizedBox(width: 12),
        Text(value, style: style.copyWith(fontWeight: FontWeight.w600)),
      ],
    ),
  );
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
