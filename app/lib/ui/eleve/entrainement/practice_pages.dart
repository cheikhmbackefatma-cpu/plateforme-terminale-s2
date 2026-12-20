import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/exercise_repository.dart';
import '../../../domain/exercise.dart';
import '../../../domain/grading.dart';
import '../../widgets/math_text.dart';
import '../../widgets/question_input.dart';
import '../../widgets/page_viewer.dart';

/// Entraînement libre : choix du chapitre puis de l'exercice.
class PracticeHomePage extends StatefulWidget {
  const PracticeHomePage({super.key, required this.repo});

  final ExerciseRepository repo;

  @override
  State<PracticeHomePage> createState() => _PracticeHomePageState();
}

class _PracticeHomePageState extends State<PracticeHomePage> {
  late final _future = () async {
    final chapters = await widget.repo.chapters();
    final exercises = await widget.repo.list(status: ExerciseStatus.publie);
    return (chapters, exercises);
  }();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Entraînement libre')),
      body: FutureBuilder(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return const Center(
              child: Text('Impossible de charger les exercices.'),
            );
          }
          final (chapters, exercises) = snap.data!;
          return ListView(
            children: [
              for (final c in chapters)
                if (exercises.any((e) => e.chapterId == c.id))
                  ExpansionTile(
                    leading: const Icon(Icons.menu_book),
                    title: Text(c.title),
                    subtitle: Text(
                      '${exercises.where((e) => e.chapterId == c.id).length} exercice(s)',
                    ),
                    children: [
                      for (final e in exercises.where(
                        (e) => e.chapterId == c.id,
                      ))
                        ListTile(
                          title: Text(e.title),
                          leading: e.isPdfOnly
                              ? const Icon(Icons.picture_as_pdf)
                              : null,
                          subtitle: Text(
                            '${e.isPdfOnly ? 'PDF · ${e.pageCount} page(s)' : '${e.questionCount} question(s)'} · '
                            '${['Facile', 'Moyen', 'Difficile'][e.difficulty - 1]}',
                          ),
                          trailing: Icon(
                            e.isPdfOnly ? Icons.open_in_full : Icons.play_arrow,
                          ),
                          onTap: () => context.push('/eleve/exercice/${e.id}'),
                        ),
                    ],
                  ),
              if (exercises.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Aucun exercice publié pour le moment.',
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Un exercice d'entraînement, corrigé question par question.
class PracticeExercisePage extends StatefulWidget {
  const PracticeExercisePage({
    super.key,
    required this.repo,
    required this.exerciseId,
  });

  final ExerciseRepository repo;
  final String exerciseId;

  @override
  State<PracticeExercisePage> createState() => _PracticeExercisePageState();
}

class _PracticeExercisePageState extends State<PracticeExercisePage> {
  late final Future<Exercise> _future = widget.repo.load(widget.exerciseId);
  final _responses = <int, Object?>{};
  final _checked = <int>{};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exercice')),
      body: FutureBuilder<Exercise>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return const Center(child: Text('Exercice indisponible.'));
          }
          final e = snap.data!;
          final obtained = [
            for (final i in _checked)
              gradeQuestion(e.questions[i], _responses[i]),
          ].fold<double>(0, (a, b) => a + b);
          final done = _checked.length == e.questions.length;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(e.title, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  if (e.statement.isNotEmpty) MathText(e.statement),
                  StatementPages(
                    title: e.title,
                    count: e.images.length,
                    load: (i) => widget.repo.image(e.images[i]),
                  ),
                  if (e.questions.isEmpty)
                    const Card(
                      child: ListTile(
                        leading: Icon(Icons.edit_note),
                        title: Text('Exercice à traiter sur papier'),
                        subtitle: Text(
                          'Lisez l\'énoncé et rédigez votre réponse sur une '
                          'feuille.',
                        ),
                      ),
                    ),
                  for (final (i, q) in e.questions.indexed)
                    _questionCard(context, i, q),
                  if (done && e.questions.isNotEmpty)
                    Card(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      child: ListTile(
                        leading: const Icon(Icons.emoji_events),
                        title: Text(
                          'Note : ${noteSur20(obtained, e.totalPoints)} / 20',
                        ),
                        subtitle: Text(
                          '$obtained point(s) sur ${e.totalPoints}',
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

  Widget _questionCard(BuildContext context, int i, Question q) {
    final checked = _checked.contains(i);
    final ok = checked && isCorrect(q, _responses[i]);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Question ${i + 1} · ${q.points} pt',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            MathText(q.prompt),
            const SizedBox(height: 8),
            QuestionInput(
              question: q,
              response: _responses[i],
              enabled: !checked,
              showCorrection: checked,
              imageLoader: widget.repo.image,
              onChanged: (v) => setState(() => _responses[i] = v),
            ),
            const SizedBox(height: 8),
            if (!checked)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  onPressed: _responses[i] == null
                      ? null
                      : () => setState(() => _checked.add(i)),
                  child: const Text('Vérifier'),
                ),
              )
            else ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  ok ? Icons.check_circle : Icons.cancel,
                  color: ok ? Colors.green.shade700 : Colors.red.shade700,
                ),
                title: Text(ok ? 'Bonne réponse' : 'Réponse incorrecte'),
                subtitle: q.type == QuestionType.numerique && !ok
                    ? Text('Valeur attendue : ${q.answer.number}')
                    : q.type == QuestionType.courte && !ok
                    ? Text('Réponse attendue : ${q.answer.accepted.first}')
                    : null,
              ),
              if (q.explanation.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(10),
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: MathText('Corrigé : ${q.explanation}'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Raccourci affiché sur l'accueil de l'élève.
class PracticeShortcut extends StatelessWidget {
  const PracticeShortcut({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.fitness_center),
        title: const Text('Entraînement libre'),
        subtitle: const Text('Exercices par chapitre, corrigés aussitôt'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/eleve/entrainement'),
      ),
    );
  }
}
