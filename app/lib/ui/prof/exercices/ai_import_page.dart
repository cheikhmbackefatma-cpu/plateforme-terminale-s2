import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/exercise_repository.dart';
import '../../../domain/ai_import.dart';
import '../../../domain/exercise.dart';
import '../../desktop.dart';
import '../../desktop_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/maquette.dart';

/// Création d'un QCM avec une IA externe gratuite, sans clé d'API :
/// le prof copie la consigne dans l'IA, puis colle sa réponse ici.
class AiImportPage extends StatefulWidget {
  const AiImportPage({super.key, required this.repo});

  final ExerciseRepository repo;

  @override
  State<AiImportPage> createState() => _AiImportPageState();
}

class _AiImportPageState extends State<AiImportPage> {
  final _source = TextEditingController();
  final _response = TextEditingController();
  List<Chapter> _chapters = [];
  int? _chapterId;
  int _count = 5;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.repo.chapters().then((c) => setState(() => _chapters = c));
  }

  @override
  void dispose() {
    _source.dispose();
    _response.dispose();
    super.dispose();
  }

  String get _prompt => buildAiPrompt(
    exercise: _source.text.trim().isEmpty
        ? '(voir le fichier joint : photo ou PDF)'
        : _source.text.trim(),
    chapter: _chapters
        .where((c) => c.id == _chapterId && !c.isNone)
        .firstOrNull
        ?.title,
    questionCount: _count,
  );

  void _analyse() {
    try {
      final r = parseAiResponse(
        _response.text,
        chapters: _chapters,
        defaultChapterId:
            _chapterId ?? Chapter.defaultId(_chapters) ?? _chapters.first.id,
      );
      if (_chapterId != null) r.exercise.chapterId = _chapterId!;
      setState(() => _error = null);
      context.pushReplacement(
        '/prof/exercices/nouveau',
        extra: (exercise: r.exercise, warnings: r.warnings),
      );
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: _prompt));
    showInfo(context, 'Consigne copiée : collez-la dans l\'IA');
  }

  Widget _step(int n, String title, List<Widget> children) => DesktopPanel(
    children: [
      Row(
        children: [
          RowBadge(text: '$n'),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      ...children,
    ],
  );

  Widget _desktop() {
    const gap = SizedBox(height: 16);
    const help = TextStyle(fontSize: 13.5, height: 1.45, color: Maquette.grey);
    return Scaffold(
      appBar: AppBar(title: const Text('Créer un QCM avec une IA')),
      body: ListView(
        padding: const EdgeInsets.all(28),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _step(1, 'Votre exercice', [
                      Labeled(
                        'Énoncé',
                        child: TextField(
                          controller: _source,
                          onChanged: (_) => setState(() {}),
                          minLines: 6,
                          maxLines: 12,
                          decoration: const InputDecoration(
                            hintText:
                                'Collez ou tapez l\'énoncé. Avec une photo ou '
                                'un PDF, laissez vide et joignez le fichier '
                                'dans l\'IA.',
                          ),
                        ),
                      ),
                      gap,
                      Row(
                        children: [
                          Expanded(
                            child: Labeled(
                              'Chapitre',
                              child: DropdownButtonFormField<int?>(
                                key: ValueKey(_chapters.length),
                                initialValue: _chapterId,
                                isExpanded: true,
                                items: [
                                  const DropdownMenuItem(
                                    value: null,
                                    child: Text('Laisser l\'IA proposer'),
                                  ),
                                  for (final c in _chapters)
                                    DropdownMenuItem(
                                      value: c.id,
                                      child: Text(c.title),
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _chapterId = v),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          SizedBox(
                            width: 180,
                            child: Labeled(
                              'Nombre de questions',
                              child: DropdownButtonFormField<int>(
                                initialValue: _count,
                                isExpanded: true,
                                items: [
                                  for (final n in [3, 4, 5, 6, 8, 10])
                                    DropdownMenuItem(
                                      value: n,
                                      child: Text('$n'),
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _count = v ?? 5),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ]),
                    const SizedBox(height: 18),
                    _step(2, 'Copiez la consigne dans une IA gratuite', [
                      const Text(
                        'ChatGPT, Gemini, Claude ou une autre. Ajoutez la '
                        'photo ou le PDF de l\'énoncé si besoin.',
                        style: help,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          ToolbarButton(
                            icon: Icons.copy,
                            label: 'Copier la consigne',
                            onPressed: _copy,
                          ),
                        ],
                      ),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        shape: const Border(),
                        title: const Text('Voir la consigne'),
                        children: [SelectableText(_prompt)],
                      ),
                    ]),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: _step(3, 'Collez la réponse de l\'IA', [
                  TextField(
                    controller: _response,
                    minLines: 14,
                    maxLines: 20,
                    decoration: InputDecoration(
                      hintText: '{ "titre": ..., "questions": [...] }',
                      errorText: _error,
                      errorMaxLines: 3,
                    ),
                  ),
                  gap,
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Le QCM s\'ouvre en brouillon : vous vérifiez chaque '
                          'bonne réponse avant de le publier.',
                          style: help,
                        ),
                      ),
                      const SizedBox(width: 16),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 42),
                        ),
                        onPressed: _chapters.isEmpty ? null : _analyse,
                        child: const Text('Analyser et relire'),
                      ),
                    ],
                  ),
                ]),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isDesktop(context)) return _desktop();
    final title = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('Créer un QCM avec une IA')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('1. Votre exercice', style: title),
              const SizedBox(height: 8),
              TextField(
                controller: _source,
                minLines: 5,
                maxLines: 12,
                decoration: const InputDecoration(
                  hintText:
                      'Collez ou tapez l\'énoncé (formules en LaTeX possibles). '
                      'Avec une photo ou un PDF, laissez vide et joignez le fichier dans l\'IA.',
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DropdownMenu<int?>(
                    label: const Text('Chapitre'),
                    initialSelection: _chapterId,
                    dropdownMenuEntries: [
                      const DropdownMenuEntry(
                        value: null,
                        label: 'Laisser l\'IA proposer',
                      ),
                      for (final c in _chapters)
                        DropdownMenuEntry(value: c.id, label: c.title),
                    ],
                    onSelected: (v) => setState(() => _chapterId = v),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Questions : '),
                      DropdownButton<int>(
                        value: _count,
                        items: [
                          for (final n in [3, 4, 5, 6, 8, 10])
                            DropdownMenuItem(value: n, child: Text('$n')),
                        ],
                        onChanged: (v) => setState(() => _count = v ?? 5),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text('2. Copiez la consigne dans une IA gratuite', style: title),
              const SizedBox(height: 4),
              const Text(
                'ChatGPT, Gemini, Claude ou une autre. Ajoutez la photo ou le PDF '
                'de l\'énoncé si besoin.',
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.copy),
                label: const Text('Copier la consigne'),
                onPressed: _copy,
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Voir la consigne'),
                children: [SelectableText(_prompt)],
              ),
              const SizedBox(height: 16),
              Text('3. Collez la réponse de l\'IA', style: title),
              const SizedBox(height: 8),
              TextField(
                controller: _response,
                minLines: 6,
                maxLines: 16,
                decoration: InputDecoration(
                  hintText: '{ "titre": ..., "questions": [...] }',
                  errorText: _error,
                  errorMaxLines: 3,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.fact_check),
                label: const Text('Analyser et relire'),
                onPressed: _chapters.isEmpty ? null : _analyse,
              ),
              const SizedBox(height: 8),
              const Text(
                'Le QCM s\'ouvre en brouillon : vous vérifiez chaque bonne '
                'réponse avant de le publier.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
