import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/attempt.dart';
import '../../../domain/evaluation_package.dart';
import '../../../domain/exam_guard.dart';
import '../../../domain/exercise.dart';
import '../../../platform/lockdown.dart';
import 'paper_capture_page.dart';
import 'review_sheet.dart';
import '../../desktop.dart';
import '../../widgets/maquette.dart';
import '../../widgets/page_viewer.dart';
import '../../widgets/question_input.dart';
import '../eleve_widgets.dart';

/// Passage d'une évaluation, entièrement hors ligne.
/// Chaque réponse est enregistrée aussitôt sur l'appareil. L'écran est verrouillé
/// (épinglage, Accès guidé ou plein écran) et le réseau surveillé : chaque
/// incident est enregistré dans la copie.
class ExamPage extends StatefulWidget {
  const ExamPage({
    super.key,
    required this.repo,
    required this.package,
    required this.attempt,
    this.lockdown = const Lockdown(),
    this.offlineChanges,
    this.studentName = '',
  });

  final EvaluationRepository repo;
  final EvaluationPackage package;
  final LocalAttempt attempt;
  final Lockdown lockdown;
  final String studentName;

  /// Pour les tests : flux « hors ligne ? » (par défaut, celui du système).
  final Stream<bool>? offlineChanges;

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
  bool _reviewOpen = false;
  final _questionKeys = <String, GlobalKey>{};
  final _scroll = ScrollController();

  late final ExamGuard _guard = ExamGuard(
    rule: widget.package.networkRule,
    attempt: a,
  );
  StreamSubscription<bool>? _network;
  AppLifecycleListener? _lifecycle;
  bool _locked = true;

  bool get _desktop =>
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // Version web : copie marquée pour le prof (protections plus faibles).
    if (widget.lockdown.isWeb && !a.incidents.any((i) => i.type == 'web')) {
      a.incidents.add(Incident('web', now));
    }
    // Épreuve déjà commencée puis fermée (app ou page quittée) : signalé.
    // (Sauf à la reprise d'une copie renvoyée par le prof, déjà notée.)
    if (_elapsedAtOpen > 0 &&
        (a.incidents.isEmpty || a.incidents.last.type != 'rouverte')) {
      a.incidents.add(Incident('reprise', now));
    }
    widget.repo.saveLocal(a);
    _tick();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _lock();
    _network = (widget.offlineChanges ?? widget.lockdown.offlineChanges())
        .listen(
          (offline) => _handle(
            _guard.networkChanged(online: !offline, now: DateTime.now()),
            'Internet a été réactivé : incident enregistré. Coupez-le.',
          ),
        );
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        final now = DateTime.now();
        if (state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused ||
            (_desktop && state == AppLifecycleState.inactive)) {
          _guard.left(now);
        } else if (state == AppLifecycleState.resumed) {
          _handle(
            _guard.returned(now),
            'Sortie de l\'application enregistrée et signalée au professeur.',
          );
        }
      },
    );
  }

  Future<void> _lock() async {
    final ok = await widget.lockdown.enter();
    if (mounted) setState(() => _locked = ok);
  }

  /// Vérifie toutes les 3 secondes que l'écran est toujours verrouillé.
  Future<void> _checkLock() async {
    if (!widget.lockdown.lockRequired || _submitting) return;
    final locked = await widget.lockdown.isLocked();
    if (!mounted) return;
    if (!locked && _locked) {
      _handle(
        _guard.lockLost(DateTime.now()),
        'Verrouillage de l\'écran désactivé : incident enregistré.',
      );
    } else if (locked && !_locked) {
      _guard.lockRestored();
    }
    setState(() => _locked = locked);
  }

  void _handle(GuardAction action, String message) {
    if (action == GuardAction.none || _submitting) return;
    widget.repo.saveLocal(a);
    switch (action) {
      case GuardAction.submit:
        _submit(reason: 'incident');
      case GuardAction.warn:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      case GuardAction.suspend:
      case GuardAction.resume:
      case GuardAction.none:
        setState(() {});
    }
  }

  void _tick() {
    a.elapsedSeconds = _elapsedAtOpen + _stopwatch.elapsed.inSeconds;
    final r = a.remainingSeconds(DateTime.now());
    if (r <= 0 && !_submitting) {
      _submit(reason: 'temps');
      return;
    }
    if (_stopwatch.elapsed.inSeconds % 15 == 0) widget.repo.saveLocal(a);
    if (_stopwatch.elapsed.inSeconds % 3 == 0) _checkLock();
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
    // Temps écoulé ou incident pendant la relecture : on la ferme.
    if (_reviewOpen && mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }
    _guard.close(DateTime.now());
    a
      ..submittedAt = DateTime.now()
      ..submitReason = reason
      ..status = AttemptStatus.aEnvoyer;
    await widget.repo.saveLocal(a);
    await widget.lockdown.exit();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(switch (reason) {
          'temps' => 'Temps écoulé',
          'incident' => 'Copie rendue automatiquement',
          _ => 'Copie rendue',
        }),
        content: Text(
          '${reason == 'incident' ? 'Un incident a eu lieu (internet réactivé '
                    'ou sortie de l\'application) : il est signalé au professeur.\n\n' : ''}'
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
    if (!mounted) return;
    if (widget.package.hasPaper) {
      await Navigator.of(context).push(
        MaterialPageRoute<bool>(
          builder: (_) => PaperCapturePage(
            repo: widget.repo,
            attempt: a,
            title: widget.package.title,
            studentName: widget.studentName,
          ),
        ),
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  /// Relecture avant de rendre : récapitulatif des réponses, questions sans
  /// réponse signalées, confirmation.
  Future<void> _confirmSubmit() async {
    // Propositions dans l'ordre affiché : les lettres de la relecture sont
    // celles que l'élève voit sur sa copie.
    final questions = [
      for (final id in a.questionOrder)
        if (_questions[id] case final q?) _displayed(q),
    ];
    _reviewOpen = true;
    final choice = await showDialog<ReviewChoice>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog.fullscreen(
        child: ReviewSheet(
          questions: questions,
          responses: a.responses,
          remaining: _clock,
          paperReminder: widget.package.hasPaper,
        ),
      ),
    );
    _reviewOpen = false;
    if (!mounted || _submitting) return;
    switch (choice) {
      case SubmitCopy():
        await _submit(reason: 'eleve');
      case BackToCopy(:final index?):
        final ctx = _questionKeys[questions[index].id]?.currentContext;
        if (ctx != null && ctx.mounted) {
          await Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 300),
            alignment: 0.1,
          );
        }
      case BackToCopy() || null:
        break;
    }
  }

  String get _clock =>
      '${_remaining ~/ 60}:${(_remaining % 60).toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _ticker?.cancel();
    _network?.cancel();
    _lifecycle?.dispose();
    _scroll.dispose();
    widget.lockdown.exit();
    widget.repo.saveLocal(a);
    super.dispose();
  }

  Widget _blocker(IconData icon, String title, String text, {Widget? action}) =>
      Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: StudentCard(
              accent: Maquette.red,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 52, color: Maquette.red),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15.5, height: 1.4),
                  ),
                  if (action != null) ...[const SizedBox(height: 18), action],
                ],
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final urgent = _remaining < 300;
    Exercise? lastExercise;
    final children = <Widget>[
      // Exercices déposés en PDF (sans question) : réponse sur papier.
      for (final ex in widget.package.exercises)
        if (ex.questions.isEmpty &&
            (ex.statement.isNotEmpty || ex.images.isNotEmpty))
          _statement(ex),
    ];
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
          actions: [Center(child: ExamClock(_clock, urgent: urgent))],
        ),
        body: _guard.suspended
            ? _blocker(
                Icons.wifi_off,
                'Épreuve suspendue',
                'Internet est activé. Remettez le mode avion pour reprendre. '
                    'Le chrono continue.',
              )
            : !_locked && widget.lockdown.lockRequired
            ? _blocker(
                Icons.lock_open,
                'Verrouillez l\'écran pour continuer',
                widget.lockdown.lockInstructions,
                action: FilledButton(
                  onPressed: _lock,
                  child: const Text('Verrouiller'),
                ),
              )
            : Column(
                children: [
                  _progress(),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        // Colonne entière (pas de liste paresseuse) pour
                        // pouvoir revenir sur une question depuis la relecture.
                        child: SingleChildScrollView(
                          controller: _scroll,
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ...children,
                              const SizedBox(height: 4),
                              FilledButton.icon(
                                style: maquetteButton(Maquette.blue),
                                icon: const Icon(Icons.fact_check_outlined),
                                label: boldLabel('Rendre ma copie'),
                                onPressed: _confirmSubmit,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Vous pourrez relire vos réponses avant de '
                                'rendre.',
                                textAlign: TextAlign.center,
                                style: eleveSecondary,
                              ),
                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// Réponses données, toujours visibles sous la barre de titre.
  Widget _progress() {
    final ids = a.questionOrder.where(_questions.containsKey);
    if (ids.isEmpty) return const SizedBox.shrink();
    final done = ids.where((id) => isAnswered(a.responses[id])).length;
    return Material(
      color: Colors.white,
      shape: const Border(bottom: desktopLine),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: ProgressStrip(
              label:
                  '$done ${done > 1 ? 'réponses' : 'réponse'} sur '
                  '${ids.length}',
              done: done,
              total: ids.length,
            ),
          ),
        ),
      ),
    );
  }

  Widget _statement(Exercise e) => StatementCard(
    title: e.title,
    statement: e.statement,
    children: [_pages(e)],
  );

  /// Pages d'énoncé (PDF) lues depuis le paquet hors ligne.
  Widget _pages(Exercise e) {
    final pages = [
      for (final img in e.images)
        if (widget.package.images[img] != null) widget.package.images[img]!,
    ];
    return StatementPages(
      title: e.title,
      count: pages.length,
      load: (i) async => base64Decode(pages[i]),
    );
  }

  /// Question telle qu'affichée : propositions mélangées si le prof l'a
  /// choisi, sans la bonne réponse.
  Question _displayed(Question q) => Question(
    id: q.id,
    type: q.type,
    prompt: q.prompt,
    choices: widget.package.shuffle ? shuffledChoices(q, a.id) : q.choices,
    unit: q.unit,
    points: q.points,
  );

  Widget _questionCard(int i, Question q) => QuestionCard(
    key: _questionKeys.putIfAbsent(q.id!, GlobalKey.new),
    number: i + 1,
    points: q.points,
    prompt: q.prompt,
    hint: q.type.hasChoices ? 'Cochez la ou les bonnes réponses.' : null,
    children: [
      QuestionInput(
        question: _displayed(q),
        response: a.responses[q.id],
        allowMultiple: true,
        imageLoader: (path) async =>
            base64Decode(widget.package.images[path] ?? ''),
        onChanged: (v) => _answer(q.id!, v),
      ),
    ],
  );
}
