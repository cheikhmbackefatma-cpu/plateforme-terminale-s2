import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/attempt.dart';
import '../../../domain/evaluation_package.dart';
import '../../../domain/exercise.dart';
import '../../widgets/math_text.dart';
import '../../widgets/question_input.dart';

/// Passage d'une évaluation, entièrement hors ligne.
/// Chaque réponse est enregistrée aussitôt sur l'appareil.
class ExamPage extends StatefulWidget {
  const ExamPage({
    super.key,
    required this.repo,
    required this.package,
    required this.attempt,
  });

  final EvaluationRepository repo;
  final EvaluationPackage package;
  final LocalAttempt attempt;

  @override
  State<ExamPage> createState() => _ExamPageState();
}

class _ExamPageState extends State<ExamPage> {
  late final LocalAttempt a = widget.attempt;
  late final Map<String, Question> _questions = {
    for (final q in widget.package.questions) q.id!: q,
  };
  late final Map<String, Exercise> _exerciseOf = {
    for (final e in widget.package.exercises)
      for (final q in e.questions) q.id!: e,
  };
  final _stopwatch = Stopwatch()..start();
  late final int _elapsedAtOpen = a.elapsedSeconds;
  Timer? _ticker;
  int _remaining = 0;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _tick();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    a.elapsedSeconds = _elapsedAtOpen + _stopwatch.elapsed.inSeconds;
    final r = a.remainingSeconds(DateTime.now());
    if (r <= 0 && !_submitting) {
      _submit(reason: 'temps');
      return;
    }
    if (_stopwatch.elapsed.inSeconds % 15 == 0) widget.repo.saveLocal(a);
    setState(() => _remaining = r);
  }

  Future<void> _answer(String questionId, Object? value) async {
    setState(() => a.responses[questionId] = value);
    await widget.repo.saveLocal(a);
  }

  Future<void> _submit({required String reason}) async {
    if (_submitting) return;
    _submitting = true;
    _ticker?.cancel();
    a
      ..submittedAt = DateTime.now()
      ..submitReason = reason
      ..status = AttemptStatus.aEnvoyer;
    await widget.repo.saveLocal(a);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(reason == 'temps' ? 'Temps écoulé' : 'Copie rendue'),
        content: const Text(
          'Votre copie est enregistrée sur le téléphone. Elle sera envoyée '
          'automatiquement dès que vous aurez de nouveau internet.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Compris'),
          ),
        ],
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _confirmSubmit() async {
    final unanswered = a.questionOrder
        .where((id) => a.responses[id] == null || a.responses[id] == '')
        .length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rendre la copie ?'),
        content: Text(
          unanswered == 0
              ? 'Vous ne pourrez plus modifier vos réponses.'
              : '$unanswered question(s) sans réponse. Vous ne pourrez plus '
                    'modifier vos réponses.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continuer'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Rendre'),
          ),
        ],
      ),
    );
    if (ok == true) await _submit(reason: 'eleve');
  }

  @override
  void dispose() {
    _ticker?.cancel();
    widget.repo.saveLocal(a);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final minutes = _remaining ~/ 60;
    final seconds = (_remaining % 60).toString().padLeft(2, '0');
    final urgent = _remaining < 300;
    final scheme = Theme.of(context).colorScheme;
    Exercise? lastExercise;
    final children = <Widget>[];
    for (final (i, id) in a.questionOrder.indexed) {
      final q = _questions[id];
      if (q == null) continue;
      final ex = _exerciseOf[id]!;
      if (ex != lastExercise &&
          (ex.statement.isNotEmpty || ex.images.isNotEmpty)) {
        children.add(_statement(ex));
        lastExercise = ex;
      }
      children.add(_questionCard(i, q));
    }
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(widget.package.title),
          actions: [
            Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: urgent ? scheme.errorContainer : scheme.primaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const Icon(Icons.timer, size: 18),
                  const SizedBox(width: 4),
                  Text(
                    '$minutes:$seconds',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontFeatures: [FontFeature.tabularFigures()],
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
              padding: const EdgeInsets.all(16),
              children: [
                ...children,
                const SizedBox(height: 16),
                FilledButton.icon(
                  icon: const Icon(Icons.send),
                  label: const Text('Rendre ma copie'),
                  onPressed: _confirmSubmit,
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statement(Exercise e) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(e.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        MathText(e.statement),
        for (final img in e.images)
          if (widget.package.images[img] != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Image.memory(base64Decode(widget.package.images[img]!)),
            ),
      ],
    ),
  );

  Widget _questionCard(int i, Question q) {
    final shuffled = widget.package.shuffle
        ? shuffledChoices(q, a.id)
        : q.choices;
    final displayed = Question(
      id: q.id,
      type: q.type,
      prompt: q.prompt,
      choices: shuffled,
      unit: q.unit,
      points: q.points,
    );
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
            if (q.type.hasChoices)
              const Text(
                'Cochez la ou les bonnes réponses.',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            const SizedBox(height: 8),
            QuestionInput(
              question: displayed,
              response: a.responses[q.id],
              allowMultiple: true,
              imageLoader: (path) async =>
                  base64Decode(widget.package.images[path] ?? ''),
              onChanged: (v) => _answer(q.id!, v),
            ),
          ],
        ),
      ),
    );
  }
}
