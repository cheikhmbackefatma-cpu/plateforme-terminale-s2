import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models.dart';
import '../../../data/tracking_repository.dart';
import '../../../domain/exercise.dart';
import '../../../domain/tracking.dart';
import '../../desktop.dart';
import '../../desktop_widgets.dart';
import '../../eleve/evaluations/evaluations_section.dart' show formatDate;
import '../../suivi/desktop_tracking_table.dart';
import '../../suivi/note_style.dart';
import '../../suivi/progress_chart.dart';
import '../../suivi/student_progress_view.dart';
import '../../suivi/tracking_table.dart';
import '../../widgets/common.dart';
import '../../widgets/maquette.dart';
import '../../widgets/math_text.dart';

/// Grille de suivi de la classe et tableau de bord du prof.
class TrackingPage extends StatefulWidget {
  const TrackingPage({super.key, required this.repo});

  final TrackingRepository repo;

  @override
  State<TrackingPage> createState() => _TrackingPageState();
}

class _TrackingPageState extends State<TrackingPage> {
  List<SchoolClass> _classes = [];
  String? _classId;
  TrackingData? _data;
  Object? _error;
  bool _loading = true;
  int? _chapter;
  DateTimeRange? _period;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      _classes = await widget.repo.classes.myClasses();
      _classId = _classes.firstOrNull?.id;
      await _load();
    } catch (e) {
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _load() async {
    if (_classId == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    try {
      final d = await widget.repo.forClass(_classId!);
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  TrackingGrid? get _grid => _data == null
      ? null
      : TrackingGrid.build(
          evaluations: _data!.evaluations,
          students: _data!.students,
          results: _data!.results,
          chapter: _chapter,
          from: _period?.start,
          to: _period?.end.add(const Duration(days: 1)),
        );

  Future<void> _pickPeriod() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(DateTime.now().year - 2),
      lastDate: DateTime(DateTime.now().year + 1, 12, 31),
      initialDateRange: _period,
    );
    if (r != null) setState(() => _period = r);
  }

  Future<void> _copyCsv(TrackingGrid g) async {
    await Clipboard.setData(ClipboardData(text: g.toCsv()));
    if (mounted) {
      showInfo(
        context,
        'Grille copiée : collez-la dans Excel, LibreOffice ou Google Sheets.',
      );
    }
  }

  void _openStudent(TrackingGrid g, TrackedStudent s) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(isDesktop(context) ? nomPropre(s.name) : s.name),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isDesktop(context) ? desktopWidth : 860,
              ),
              child: StudentProgressView(grid: g, student: s),
            ),
          ),
        ),
      ),
    );
  }

  Widget _filters(List<Chapter> chapters, TrackingGrid? g) {
    String day(DateTime d) => formatDate(d).split(" ").first;
    final period = _period == null
        ? 'Toute l\'année'
        : '${day(_period!.start)} → ${day(_period!.end)}';
    if (isDesktop(context)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(desktopMargin, 20, desktopMargin, 0),
        child: DesktopToolbar(
          trailing: g == null
              ? null
              : ToolbarButton(
                  icon: Icons.table_view,
                  label: 'Copier pour un tableur',
                  onPressed: () => _copyCsv(g),
                ),
          children: [
            if (_classes.length > 1)
              FilterMenu<String?>(
                icon: Icons.groups,
                width: 200,
                value: _classId,
                items: [for (final c in _classes) (c.id, c.name)],
                onChanged: (v) {
                  _classId = v;
                  _load();
                },
              ),
            FilterMenu<int?>(
              icon: Icons.menu_book,
              value: _chapter,
              items: [
                (null, 'Tous les chapitres'),
                for (final c in chapters) (c.id, c.title),
              ],
              onChanged: (v) => setState(() => _chapter = v),
            ),
            ToolbarButton(
              icon: Icons.date_range,
              label: period,
              onPressed: _pickPeriod,
            ),
            if (_period != null)
              IconButton(
                tooltip: 'Toute l\'année',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _period = null),
              ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (_classes.length > 1)
            DropdownButton<String>(
              value: _classId,
              items: [
                for (final c in _classes)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) {
                _classId = v;
                _load();
              },
            ),
          DropdownButton<int?>(
            value: _chapter,
            hint: const Text('Tous les chapitres'),
            items: [
              const DropdownMenuItem(child: Text('Tous les chapitres')),
              for (final c in chapters)
                DropdownMenuItem(value: c.id, child: Text(c.title)),
            ],
            onChanged: (v) => setState(() => _chapter = v),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.date_range),
            label: Text(period),
            onPressed: _pickPeriod,
          ),
          if (_period != null)
            IconButton(
              tooltip: 'Toute l\'année',
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _period = null),
            ),
          if (g != null)
            TextButton.icon(
              icon: const Icon(Icons.table_view),
              label: const Text('Copier pour un tableur'),
              onPressed: () => _copyCsv(g),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = _grid;
    Widget content(Widget Function(TrackingGrid) child) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      if (_error != null) return Center(child: Text('Erreur : $_error'));
      if (_classId == null) {
        return const Center(child: Text('Créez d\'abord une classe.'));
      }
      if (g == null || g.evaluations.isEmpty || g.students.isEmpty) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Rien à afficher : aucune évaluation publiée ou aucun élève '
              'pour ces filtres.',
              textAlign: TextAlign.center,
            ),
          ),
        );
      }
      return child(g);
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Suivi des élèves'),
          actions: [
            IconButton(
              tooltip: 'Actualiser',
              icon: const Icon(Icons.refresh),
              onPressed: _load,
            ),
          ],
          bottom: TabBar(
            isScrollable: isDesktop(context),
            tabAlignment: isDesktop(context) ? TabAlignment.start : null,
            padding: isDesktop(context)
                ? const EdgeInsets.only(left: desktopMargin - 16)
                : null,
            tabs: const [
              Tab(text: 'Grille de suivi'),
              Tab(text: 'Tableau de bord'),
            ],
          ),
        ),
        body: Column(
          crossAxisAlignment: isDesktop(context)
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            _filters(_data?.chapters ?? const [], g),
            Expanded(
              child: TabBarView(
                children: [
                  content(
                    (g) => isDesktop(context)
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(
                              desktopMargin,
                              0,
                              desktopMargin,
                              16,
                            ),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: DesktopTrackingTable(
                                grid: g,
                                onStudent: (s) => _openStudent(g, s),
                              ),
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.all(16),
                            child: TrackingTable(
                              grid: g,
                              onStudent: (s) => _openStudent(g, s),
                            ),
                          ),
                  ),
                  content((g) => DashboardView(grid: g, repo: widget.repo)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tableau de bord : moyennes de la classe et réussite par question.
class DashboardView extends StatefulWidget {
  const DashboardView({super.key, required this.grid, required this.repo});

  final TrackingGrid grid;
  final TrackingRepository repo;

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  String? _evaluationId;
  Future<List<QuestionStat>>? _stats;

  @override
  void initState() {
    super.initState();
    _select(widget.grid.evaluations.last.id);
  }

  @override
  void didUpdateWidget(DashboardView old) {
    super.didUpdateWidget(old);
    if (!widget.grid.evaluations.any((e) => e.id == _evaluationId)) {
      _select(widget.grid.evaluations.last.id);
    }
  }

  void _select(String id) {
    _evaluationId = id;
    _stats = widget.repo.questionStats(id);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.grid;
    final theme = Theme.of(context);
    final avg = g.classAverage();
    final below = g.students
        .where((s) => (g.studentAverage(s.id) ?? 20) < 10)
        .length;
    final figures = Wrap(
      spacing: 40,
      runSpacing: 12,
      children: [
        _figure(
          context,
          'Moyenne de la classe',
          avg == null ? '—' : '${formatNote(avg)} / 20',
        ),
        _figure(context, 'Élèves sous 10 de moyenne', '$below'),
        _figure(context, 'Évaluations', '${g.evaluations.length}'),
      ],
    );
    final averages = <Widget>[
      Text(
        'Moyenne de la classe par évaluation',
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      ProgressChart(
        noteLabel: 'Moyenne de la classe',
        showAverage: false,
        points: [
          for (final e in g.evaluations)
            if (g.evaluationAverage(e.id) case final a?)
              (title: e.title, date: e.date, note: a, average: null),
        ],
      ),
    ];
    final questions = <Widget>[
      Row(
        children: [
          Expanded(
            child: Text(
              'Réussite par question',
              style: theme.textTheme.titleMedium,
            ),
          ),
          DropdownButton<String>(
            value: _evaluationId,
            items: [
              for (final e in g.evaluations.reversed)
                DropdownMenuItem(value: e.id, child: Text(e.title)),
            ],
            onChanged: (v) => setState(() => _select(v!)),
          ),
        ],
      ),
      FutureBuilder<List<QuestionStat>>(
        future: _stats,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (snap.hasError) return Text('Erreur : ${snap.error}');
          final stats = snap.data!;
          if (stats.isEmpty || stats.first.attempts == 0) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Aucune copie reçue pour cette évaluation.'),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  '${stats.first.attempts} copie(s). Les questions les moins '
                  'réussies sont à reprendre en classe.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              for (final s in stats) _QuestionBar(stat: s),
            ],
          );
        },
      ),
    ];
    if (isDesktop(context)) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
          desktopMargin,
          0,
          desktopMargin,
          desktopMargin,
        ),
        children: [
          EvenRow(
            children: [
              FigureTile(
                label: 'Moyenne de la classe',
                value: avg == null ? '—' : formatNote(avg),
                suffix: avg == null ? '' : '/ 20',
              ),
              FigureTile(label: 'Élèves sous 10 de moyenne', value: '$below'),
              FigureTile(
                label: 'Évaluations',
                value: '${g.evaluations.length}',
              ),
            ],
          ),
          const SizedBox(height: 10),
          TwoColumns(
            left: [DesktopPanel(children: averages)],
            right: [DesktopPanel(children: questions)],
          ),
        ],
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            figures,
            const SizedBox(height: 24),
            ...averages,
            const SizedBox(height: 24),
            ...questions,
          ],
        ),
      ),
    );
  }

  Widget _figure(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(value, style: theme.textTheme.headlineSmall),
      ],
    );
  }
}

class _QuestionBar extends StatelessWidget {
  const _QuestionBar({required this.stat});

  final QuestionStat stat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rate = stat.successRate ?? 0;
    final pct = (rate * 100).round();
    return Tooltip(
      message:
          '${stat.correct} bonne(s) réponse(s) sur ${stat.attempts} copie(s)'
          '${stat.answered < stat.attempts ? ', ${stat.attempts - stat.answered} sans réponse' : ''}',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 36,
              child: Text(
                'Q${stat.position}',
                style: theme.textTheme.labelLarge,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MathText(stat.prompt),
                  const SizedBox(height: 4),
                  LayoutBuilder(
                    builder: (context, box) => Stack(
                      children: [
                        Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        Container(
                          width: box.maxWidth * rate,
                          height: 10,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 56,
              child: Text(
                '$pct %',
                textAlign: TextAlign.right,
                style: theme.textTheme.labelLarge,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
