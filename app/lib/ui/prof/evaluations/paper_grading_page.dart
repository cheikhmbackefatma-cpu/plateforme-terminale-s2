import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/paper.dart';
import '../../widgets/common.dart';
import 'copy_annotator_page.dart';

/// Correction de la partie rédigée : copie photographiée (PDF) à gauche,
/// grille de critères, remarques par page et commentaire à droite.
class PaperGradingPage extends StatefulWidget {
  const PaperGradingPage({
    super.key,
    required this.repo,
    required this.attemptId,
  });

  final EvaluationRepository repo;
  final String attemptId;

  @override
  State<PaperGradingPage> createState() => _PaperGradingPageState();
}

class _PaperGradingPageState extends State<PaperGradingPage> {
  AttemptRow? _attempt;
  EvaluationInfo? _evaluation;
  Uint8List? _pdf;

  /// Copie annotée au crayon et rendue à l'élève.
  Uint8List? _corrected;
  bool _showCorrected = true;
  Object? _error;
  final _scores = <String, double>{};
  final _annotations = <({int page, String text})>[];
  final _comment = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final a = await widget.repo.attempt(widget.attemptId);
      final e = await widget.repo.get(a.evaluationId);
      final pdf = a.paperPath == null
          ? null
          : await widget.repo.paperPdf(a.paperPath!);
      final correctedPath = await widget.repo.correctedCopyPath(a.id);
      final corrected = correctedPath == null
          ? null
          : await widget.repo.paperPdf(correctedPath);
      setState(() {
        _corrected = corrected;
        _attempt = a;
        _evaluation = e;
        _pdf = pdf;
        for (final c in e.rubric) {
          _scores[c.id] = a.paperRubric[c.id] ?? 0;
        }
        _annotations.addAll(a.paperAnnotations);
        _comment.text = a.paperComment ?? '';
      });
    } catch (e) {
      setState(() => _error = e);
    }
  }

  Future<void> _annotate() async {
    final a = _attempt!;
    final annotated = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CopyAnnotatorPage(
          // On repart de la copie déjà annotée pour garder les traits.
          pdf: _corrected ?? _pdf!,
          title: '${_evaluation!.title} · ${a.studentName} · corrigée',
        ),
      ),
    );
    if (annotated == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repo.saveCorrectedCopy(a, annotated);
      if (!mounted) return;
      setState(() {
        _corrected = annotated;
        _showCorrected = true;
      });
      showInfo(
        context,
        'Copie annotée rendue. L\'élève la verra quand la correction '
        'sera enregistrée.',
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  double get _paperScore => _scores.values.fold(0, (s, v) => s + v);

  Future<void> _addAnnotation() async {
    final pages = _attempt?.paperPages ?? 1;
    var page = 1;
    final text = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Remarque'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (pages > 1)
                DropdownButtonFormField<int>(
                  initialValue: page,
                  decoration: const InputDecoration(labelText: 'Page'),
                  items: [
                    for (var p = 1; p <= pages; p++)
                      DropdownMenuItem(value: p, child: Text('Page $p')),
                  ],
                  onChanged: (v) => setLocal(() => page = v ?? 1),
                ),
              TextField(
                controller: text,
                autofocus: true,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Ex. : « f\'(x) mal factorisée, ligne 3 »',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Ajouter'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && text.text.trim().isNotEmpty) {
      setState(() => _annotations.add((page: page, text: text.text.trim())));
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final note = await widget.repo.gradePaper(
        widget.attemptId,
        rubric: _scores,
        annotations: _annotations,
        comment: _comment.text.trim(),
      );
      if (!mounted) return;
      showInfo(
        context,
        'Correction enregistrée : ${note == null ? '—' : formatPoints(note)} / 20',
      );
      context.pop(true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _grid(BuildContext context) {
    final a = _attempt!;
    final e = _evaluation!;
    final theme = Theme.of(context);
    final final20 = note20(
      a.autoScore ?? 0,
      a.autoTotal ?? 0,
      _paperScore,
      e.paperPoints,
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(a.studentName, style: theme.textTheme.titleLarge),
        Text(
          [
            '${a.paperPages ?? 0} page(s)',
            if (a.paperDelaySeconds != null)
              'photographiée ${_delay(a.paperDelaySeconds!)} après la remise',
          ].join(' · '),
        ),
        if ((a.paperDelaySeconds ?? 0) > 30 * 60)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Photos prises plus de 30 min après la remise : à vérifier.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 16),
        Text('Grille de correction', style: theme.textTheme.titleMedium),
        for (final c in e.rubric) _criterion(c),
        const Divider(),
        Text(
          'Partie papier : ${formatPoints(_paperScore)} / ${formatPoints(e.paperPoints)}',
        ),
        Text(
          'Partie automatique : ${formatPoints(a.autoScore ?? 0)} / '
          '${formatPoints(a.autoTotal ?? 0)}',
        ),
        TextButton(
          onPressed: () => context.push('/prof/copie/${a.id}'),
          child: const Text('Voir les réponses automatiques'),
        ),
        Text(
          'Note finale : ${formatPoints(final20)} / 20',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text('Remarques', style: theme.textTheme.titleMedium),
            ),
            TextButton.icon(
              icon: const Icon(Icons.add_comment_outlined),
              label: const Text('Ajouter'),
              onPressed: _addAnnotation,
            ),
          ],
        ),
        for (final n in _annotations)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(radius: 14, child: Text('${n.page}')),
            title: Text(n.text),
            trailing: IconButton(
              tooltip: 'Retirer',
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _annotations.remove(n)),
            ),
          ),
        TextField(
          controller: _comment,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Commentaire général pour l\'élève',
          ),
        ),
        const SizedBox(height: 16),
        BusyButton(
          busy: _busy,
          label: a.paperStatus == 'corrigee'
              ? 'Mettre à jour la correction'
              : 'Enregistrer la correction',
          onPressed: _save,
        ),
      ],
    );
  }

  Widget _criterion(RubricCriterion c) {
    final v = _scores[c.id] ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(c.label)),
              Text('${formatPoints(v)} / ${formatPoints(c.points)}'),
            ],
          ),
          Slider(
            value: v.clamp(0, c.points),
            max: c.points,
            divisions: (c.points * 4).round().clamp(1, 400),
            label: formatPoints(v),
            onChanged: (x) =>
                setState(() => _scores[c.id] = (x * 4).round() / 4),
          ),
        ],
      ),
    );
  }

  static String _delay(int s) => s < 60
      ? '$s s'
      : s < 3600
      ? '${s ~/ 60} min'
      : '${s ~/ 3600} h ${(s % 3600) ~/ 60} min';

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_error != null) {
      body = Center(child: Text('Erreur : $_error'));
    } else if (_attempt == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_pdf == null) {
      body = const Center(
        child: Text('La copie papier n\'est pas encore arrivée.'),
      );
    } else {
      final shown = _showCorrected && _corrected != null ? _corrected! : _pdf!;
      final viewer = Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.edit),
                  label: const Text('Écrire sur la copie'),
                  onPressed: _busy ? null : _annotate,
                ),
                if (_corrected != null)
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('Originale')),
                      ButtonSegment(value: true, label: Text('Annotée')),
                    ],
                    selected: {_showCorrected},
                    onSelectionChanged: (v) =>
                        setState(() => _showCorrected = v.first),
                  ),
              ],
            ),
          ),
          Expanded(
            child: PdfPreview(
              key: ValueKey(shown),
              build: (_) async => shown,
              allowPrinting: true,
              allowSharing: false,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
              pdfFileName: 'copie-${_attempt!.studentName}.pdf',
            ),
          ),
        ],
      );
      body = LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 900
            ? Row(
                children: [
                  Expanded(flex: 3, child: viewer),
                  const VerticalDivider(width: 1),
                  SizedBox(width: 380, child: _grid(context)),
                ],
              )
            : DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    const TabBar(
                      tabs: [
                        Tab(text: 'Copie'),
                        Tab(text: 'Grille'),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(children: [viewer, _grid(context)]),
                    ),
                  ],
                ),
              ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Correction de la copie papier')),
      body: body,
    );
  }
}
