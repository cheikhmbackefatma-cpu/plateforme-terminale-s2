import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/exercise_repository.dart';
import '../../../domain/exercise.dart';
import '../../../domain/grading.dart';
import '../../../domain/paper.dart' show formatPoints;
import '../../desktop.dart';
import '../../desktop_widgets.dart' show compte;
import '../../widgets/maquette.dart';
import '../../widgets/math_text.dart';
import '../../widgets/question_input.dart';
import '../../widgets/page_viewer.dart';
import '../eleve_widgets.dart';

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

  /// Ordinateur : chapitre choisi à gauche, le premier par défaut.
  int? _chapterId;

  static String _content(ExerciseSummary e) => e.isPdfOnly
      ? 'Sujet PDF · ${compte(e.pageCount, 'page')}'
      : compte(e.questionCount, 'question');

  static StatusTag _level(ExerciseSummary e) => switch (e.difficulty) {
    1 => const StatusTag.ok('Facile'),
    2 => const StatusTag.neutral('Moyen'),
    _ => const StatusTag.todo('Difficile'),
  };

  static IconData _icon(ExerciseSummary e) =>
      e.isPdfOnly ? Icons.picture_as_pdf : Icons.checklist;

  void _open(ExerciseSummary e) => context.push('/eleve/exercice/${e.id}');

  /// Ordinateur : les chapitres à gauche, leurs exercices à droite.
  Widget _desktop(
    List<Chapter> shown,
    List<ExerciseSummary> Function(Chapter) of,
  ) {
    final current =
        shown.where((c) => c.id == _chapterId).firstOrNull ?? shown.first;
    return MaquettePage(
      wide: true,
      children: [
        TwoColumns(
          leftFlex: 3,
          rightFlex: 8,
          left: [
            const SectionTitle('Chapitres'),
            StudentCard(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  for (final c in shown)
                    ListTile(
                      dense: true,
                      selected: c.id == current.id,
                      selectedTileColor: maquetteTint,
                      selectedColor: maquetteTintText,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      title: Text(
                        c.title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: c.id == current.id
                              ? FontWeight.bold
                              : FontWeight.w500,
                        ),
                      ),
                      trailing: Text(
                        '${of(c).length}',
                        style: const TextStyle(fontSize: 14),
                      ),
                      onTap: () => setState(() => _chapterId = c.id),
                    ),
                ],
              ),
            ),
          ],
          right: [
            SectionTitle(current.title),
            DesktopTable(
              columns: const [('Exercice', 7), ('Contenu', 3), ('Niveau', 2)],
              actions: [for (final _ in of(current)) cardChevron],
              rows: [
                for (final e in of(current))
                  (
                    onTap: () => _open(e),
                    cells: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: CardLine(
                          leading: IconTile(_icon(e)),
                          title: e.title,
                        ),
                      ),
                      Text(_content(e), style: eleveSecondary),
                      _level(e),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// Téléphone : une carte par chapitre, le premier ouvert.
  Widget _phone(
    List<Chapter> shown,
    List<ExerciseSummary> Function(Chapter) of,
  ) => MaquettePage(
    children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(2, 2, 2, 14),
        child: Text(
          'Choisissez un chapitre, puis un exercice. Chaque réponse est '
          'corrigée aussitôt et ne compte pas dans votre moyenne.',
          style: eleveSecondary,
        ),
      ),
      for (final (i, c) in shown.indexed)
        StudentCard(
          padding: EdgeInsets.zero,
          child: ExpansionTile(
            initiallyExpanded: i == 0,
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            title: CardLine(
              leading: const IconTile(Icons.menu_book),
              title: c.title,
              detail: compte(of(c).length, 'exercice'),
            ),
            children: [
              for (final e in of(c)) ...[
                eleveRowLine,
                InkWell(
                  onTap: () => _open(e),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              MathTitle(
                                e.title,
                                style: DefaultTextStyle.of(context).style
                                    .copyWith(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  _level(e),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      _content(e),
                                      style: eleveSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        cardChevron,
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
    ],
  );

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
              child: EmptyState(
                icon: Icons.cloud_off,
                title: 'Impossible de charger les exercices.',
                detail: 'Vérifiez votre connexion internet.',
              ),
            );
          }
          final (chapters, exercises) = snap.data!;
          List<ExerciseSummary> of(Chapter c) =>
              exercises.where((e) => e.chapterId == c.id).toList();
          final shown = [
            for (final c in chapters)
              if (of(c).isNotEmpty) c,
          ];
          if (shown.isEmpty) {
            return const Center(
              child: EmptyState(
                icon: Icons.menu_book,
                title: 'Aucun exercice publié pour le moment.',
              ),
            );
          }
          return isDesktop(context) ? _desktop(shown, of) : _phone(shown, of);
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
            return const Center(
              child: EmptyState(
                icon: Icons.cloud_off,
                title: 'Exercice indisponible.',
                detail: 'Vérifiez votre connexion internet.',
              ),
            );
          }
          final e = snap.data!;
          final obtained = [
            for (final i in _checked)
              gradeQuestion(e.questions[i], _responses[i]),
          ].fold<double>(0, (a, b) => a + b);
          final done = _checked.length == e.questions.length;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  StatementCard(
                    title: e.title,
                    statement: e.statement,
                    children: [
                      StatementPages(
                        title: e.title,
                        count: e.images.length,
                        load: (i) => widget.repo.image(e.images[i]),
                      ),
                    ],
                  ),
                  if (e.questions.isEmpty)
                    const StudentCard(
                      child: CardLine(
                        leading: IconTile(Icons.edit_note),
                        title: 'Exercice à traiter sur papier',
                        detail:
                            'Lisez l\'énoncé et rédigez votre réponse sur une '
                            'feuille.',
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 2, 2, 16),
                      child: ProgressStrip(
                        label:
                            '${compte(_checked.length, 'question')} '
                            '${_checked.length > 1 ? 'corrigées' : 'corrigée'} '
                            'sur ${e.questions.length}',
                        done: _checked.length,
                        total: e.questions.length,
                      ),
                    ),
                  for (final (i, q) in e.questions.indexed) _questionCard(i, q),
                  if (done && e.questions.isNotEmpty)
                    StudentCard(
                      color: Maquette.onlineBg,
                      accent: eleveGreen,
                      child: CardLine(
                        leading: const IconTile.ok(Icons.emoji_events),
                        title:
                            'Note : '
                            '${note2(noteSur20(obtained, e.totalPoints))} / 20',
                        detail:
                            '${formatPoints(obtained)} sur '
                            '${pointsLabel(e.totalPoints)}',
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

  Widget _questionCard(int i, Question q) {
    final checked = _checked.contains(i);
    final ok = checked && isCorrect(q, _responses[i]);
    return QuestionCard(
      number: i + 1,
      points: q.points,
      prompt: q.prompt,
      tag: !checked
          ? null
          : ok
          ? const StatusTag.ok('Bonne réponse')
          : const StatusTag(
              'Réponse incorrecte',
              bg: Color(0xFFFAD4D0),
              fg: Color(0xFF8E1B1B),
            ),
      children: [
        QuestionInput(
          question: q,
          response: _responses[i],
          enabled: !checked,
          showCorrection: checked,
          imageLoader: widget.repo.image,
          onChanged: (v) => setState(() => _responses[i] = v),
        ),
        if (!checked)
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: PillButton(
                'Vérifier',
                onPressed: _responses[i] == null
                    ? null
                    : () => setState(() => _checked.add(i)),
              ),
            ),
          )
        else
          ExplanationBox(
            expected: ok
                ? null
                : switch (q.type) {
                    QuestionType.numerique =>
                      'Valeur attendue : ${frenchNumber(q.answer.number)}',
                    QuestionType.courte =>
                      'Réponse attendue : ${q.answer.accepted.first}',
                    _ => null,
                  },
            explanation: q.explanation,
          ),
      ],
    );
  }
}
