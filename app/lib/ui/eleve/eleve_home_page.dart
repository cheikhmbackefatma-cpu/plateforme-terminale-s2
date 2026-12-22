import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../domain/exercise.dart';
import '../../domain/tracking.dart';
import '../../platform/lockdown.dart';
import '../../services.dart';
import '../desktop.dart';
import '../suivi/progress_chart.dart';
import '../widgets/maquette.dart';
import '../widgets/marque.dart';
import 'evaluations/evaluations_section.dart';
import 'evaluations/pre_exam_page.dart' show installInstructions;
import 'sign_out.dart';

typedef _Chapter = ({String title, int count});

/// Tableau de bord de l'élève : copies à reprendre, évaluations, évolution,
/// entraînement et classe.
class EleveHomePage extends StatefulWidget {
  const EleveHomePage({super.key, required this.services});

  final AppServices services;

  @override
  State<EleveHomePage> createState() => _EleveHomePageState();
}

class _EleveHomePageState extends State<EleveHomePage> {
  final _evals = GlobalKey<EvaluationsSectionState>();

  // Chaque partie se charge à part : sans internet, les évaluations
  // téléchargées restent accessibles même si le reste manque.
  List<SchoolClass>? _classes;
  TrackingGrid? _grid;
  List<_Chapter>? _chapters;
  bool _loading = true;

  StreamSubscription<String>? _push;

  @override
  void initState() {
    super.initState();
    _load();
    // Notification reçue app ouverte : on prévient et on met la liste à jour.
    _push = widget.services.push?.incoming.listen((title) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(title)));
      _reload();
    });
  }

  @override
  void dispose() {
    _push?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final s = widget.services;
    final me = s.session.profile!;
    Future<void> part(Future<void> Function() read) async {
      try {
        await read();
        if (mounted) setState(() {});
      } catch (_) {}
    }

    await Future.wait([
      part(() async => _classes = await s.classes.myClasses()),
      part(() async {
        final d = await s.tracking.mine(me.id, me.fullName);
        _grid = TrackingGrid.build(
          evaluations: d.evaluations,
          students: d.students,
          results: d.results,
        );
      }),
      part(() async {
        final chapters = await s.exercises.chapters();
        final list = await s.exercises.list(status: ExerciseStatus.publie);
        _chapters = [
          for (final c in chapters)
            if (list.where((e) => e.chapterId == c.id).length case final n
                when n > 0)
              (title: c.title, count: n),
        ];
      }),
    ]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _reload() async {
    _evals.currentState?.reload();
    unawaited(widget.services.sync.syncNow());
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.services;
    final profile = s.session.profile!;
    final desktop = isDesktop(context);
    final evaluations = EvaluationsSection(
      key: _evals,
      repo: s.evaluations,
      sync: s.sync,
      studentName: profile.fullName,
    );
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        // Sur ordinateur, le logo et la déconnexion sont dans le menu.
        leading: desktop
            ? null
            : const Center(child: LogoBacEnPoche(size: 48, onBlue: true)),
        leadingWidth: 64,
        titleSpacing: desktop ? null : 4,
        title: TwoLineTitle(
          'Bonjour ${profile.fullName.split(' ').first}',
          [for (final c in _classes ?? const <SchoolClass>[]) c.name]
              .join(' · '),
        ),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
          if (!desktop)
            IconButton(
              tooltip: 'Se déconnecter',
              icon: const Icon(Icons.logout),
              onPressed: () => signOutEleve(context, s),
            ),
        ],
      ),
      body: MaquettePage(
        onRefresh: _reload,
        wide: desktop,
        children: [
          if (const Lockdown().mustInstallWebApp)
            const InfoCard(
              icon: Icons.add_to_home_screen,
              color: maquetteTint,
              title: 'Installez $appName sur votre iPhone',
              subtitle: installInstructions,
            ),
          if (desktop)
            TwoColumns(
              left: [evaluations, _keyNotice],
              right: [
                SyncBanner(sync: s.sync),
                ..._progress(profile.id),
                ..._practice(),
                ..._myClasses(),
              ],
            )
          else ...[
            SyncBanner(sync: s.sync),
            evaluations,
            _keyNotice,
            ..._progress(profile.id),
            ..._practice(),
            ..._myClasses(),
          ],
        ],
      ),
    );
  }

  static final _keyNotice = Container(
    margin: const EdgeInsets.only(top: 4),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      border: Border.all(color: const Color(0xFFD5DAEA)),
      borderRadius: BorderRadius.circular(14),
    ),
    child: const Row(
      children: [
        Icon(Icons.key, color: Maquette.blue),
        SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(
              text: 'Pour commencer, il faut la ',
              children: [
                TextSpan(
                  text: 'clé d\'accès',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                TextSpan(text: ' donnée par le professeur et le '),
                TextSpan(
                  text: 'mode avion',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                TextSpan(text: '.'),
              ],
            ),
            style: TextStyle(color: Maquette.grey),
          ),
        ),
      ],
    ),
  );

  List<Widget> _progress(String id) {
    final curve = _grid?.curve(id) ?? const [];
    return [
      SectionTitle(
        'Mon évolution',
        links: [(label: 'Mon suivi', onTap: () => context.go('/eleve/suivi'))],
      ),
      if (curve.isEmpty)
        InfoCard(
          icon: Icons.insights,
          title: _grid != null
              ? 'Aucune note pour le moment'
              : _loading
              ? 'Chargement…'
              : 'Votre suivi s\'affiche avec internet',
          subtitle: _grid != null
              ? 'Votre courbe apparaîtra après votre première note.'
              : null,
        )
      else ...[
        EvenRow(
          children: [
            FigureTile(
              label: 'Ma moyenne',
              value: note2(_grid!.studentAverage(id)!),
              suffix: '/ 20',
            ),
            FigureTile(
              label: 'Dernière note',
              value: note2(curve.last.note),
              suffix: '/ 20',
            ),
          ],
        ),
        NoticeBox(
          color: Maquette.greyBg,
          margin: const EdgeInsets.only(bottom: 10),
          child: ProgressChart(
            noteLabel: 'Mes notes',
            height: 190,
            points: [
              for (final p in curve)
                (
                  title: p.evaluation.title,
                  date: p.evaluation.date,
                  note: p.note,
                  average: p.classAverage,
                ),
            ],
          ),
        ),
      ],
    ];
  }

  List<Widget> _practice() {
    void open() => context.go('/eleve/entrainement');
    final chapters = _chapters ?? const <_Chapter>[];
    return [
      SectionTitle(
        'Entraînement libre',
        links: [(label: 'Tous les chapitres', onTap: open)],
      ),
      for (final c in chapters.take(2))
        InfoCard(
          icon: Icons.menu_book,
          title: c.title,
          subtitle: c.count == 1 ? '1 exercice' : '${c.count} exercices',
          onTap: open,
        ),
      if (chapters.isEmpty)
        InfoCard(
          icon: Icons.menu_book,
          title: _chapters != null
              ? 'Aucun exercice publié pour le moment'
              : _loading
              ? 'Chargement…'
              : 'Les exercices s\'affichent avec internet',
        ),
    ];
  }

  List<Widget> _myClasses() {
    final list = _classes;
    if (list == null) return const [];
    return [
      SectionTitle(list.length > 1 ? 'Mes classes' : 'Ma classe'),
      if (list.isEmpty)
        const InfoCard(
          icon: Icons.info_outline,
          title: 'Vous n\'êtes rattaché à aucune classe.',
          subtitle: 'Votre professeur vous ajoutera à votre classe.',
        ),
      for (final c in list)
        InfoCard(
          icon: Icons.groups,
          title: c.name,
          subtitle: 'Année ${c.schoolYear}',
        ),
    ];
  }
}
