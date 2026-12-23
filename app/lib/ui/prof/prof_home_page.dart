import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/prof_dashboard.dart';
import '../../domain/exercise.dart';
import '../../services.dart';
import '../eleve/evaluations/evaluations_section.dart' show formatDate;
import '../suivi/note_style.dart';
import '../desktop.dart';
import '../widgets/common.dart';
import '../widgets/maquette.dart';
import '../../platform/push.dart';
import '../widgets/marque.dart';
import '../widgets/push_test.dart';
import 'desktop_home.dart';

typedef _Data = ({List<SchoolClass> classes, ProfDashboard board, int drafts});

/// Tableau de bord du prof : ce qu'il y a à faire, l'évaluation en cours, les
/// élèves en ligne, puis le suivi, les exercices et les classes.
class ProfHomePage extends StatefulWidget {
  const ProfHomePage({super.key, required this.services});

  final AppServices services;

  @override
  State<ProfHomePage> createState() => _ProfHomePageState();
}

class _ProfHomePageState extends State<ProfHomePage> {
  late Future<_Data> _future = _fetch();

  Future<_Data> _fetch() async {
    final s = widget.services;
    final (classes, students, evaluations, attempts, reopened, drafts) = await (
      s.classes.myClasses(),
      s.classes.students(),
      s.evaluations.listAll(),
      s.evaluations.attempts(),
      s.evaluations.openReopens(),
      s.exercises.list(status: ExerciseStatus.brouillon),
    ).wait;
    return (
      classes: classes,
      board: ProfDashboard.build(
        classes: classes,
        students: students,
        evaluations: evaluations,
        attempts: attempts,
        reopened: reopened,
        now: DateTime.now(),
      ),
      drafts: drafts.length,
    );
  }

  Future<void> _reload() async {
    final f = _fetch();
    setState(() {
      _future = f;
    });
    // L'erreur éventuelle est affichée par le FutureBuilder.
    await f.then((_) {}, onError: (_) {});
  }

  /// Ouvre un écran, puis met le tableau de bord à jour au retour.
  Future<void> _open(String route) async {
    await context.push(route);
    if (mounted) await _reload();
  }

  Future<void> _createClass() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        final ctrl = TextEditingController(text: 'Terminale S2 ');
        return AlertDialog(
          title: const Text('Nouvelle classe'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Nom de la classe'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              child: const Text('Créer'),
            ),
          ],
        );
      },
    );
    if (name == null || name.trim().isEmpty) return;
    try {
      final c = await widget.services.classes.create(name);
      if (mounted) {
        showInfo(context, 'Classe « ${c.name} » créée.');
        await _reload();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Data>(
      future: _future,
      builder: (context, snap) {
        final d = snap.data;
        final desktop = isDesktop(context);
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
              'Espace prof',
              d == null
                  ? ''
                  : '${_count(d.board.studentCount, 'élève')} · '
                        '${_count(d.classes.length, 'classe')}',
            ),
            actions: [
              IconButton(
                tooltip: 'Actualiser',
                icon: const Icon(Icons.refresh),
                onPressed: _reload,
              ),
              if (!desktop && PushService.supported)
                IconButton(
                  tooltip: 'M\'envoyer une notification d\'essai',
                  icon: const Icon(Icons.notification_add_outlined),
                  onPressed: () => showPushTest(context, widget.services),
                ),
              if (!desktop)
                IconButton(
                  tooltip: 'Se déconnecter',
                  icon: const Icon(Icons.logout),
                  onPressed: widget.services.session.auth.signOut,
                ),
            ],
          ),
          body: snap.hasError
              ? MaquettePage(
                  onRefresh: _reload,
                  children: [
                    InfoCard(
                      icon: Icons.cloud_off,
                      title: 'Tableau de bord indisponible',
                      subtitle:
                          'Vérifiez votre connexion internet, puis touchez '
                          'Actualiser.\n${snap.error}',
                    ),
                  ],
                )
              : d == null
              ? const Center(child: CircularProgressIndicator())
              : MaquettePage(
                  onRefresh: _reload,
                  wide: desktop,
                  children: _content(d, desktop),
                ),
        );
      },
    );
  }

  static String _count(int n, String word) => '$n $word${n > 1 ? 's' : ''}';

  List<Widget> _content(_Data d, bool desktop) {
    final b = d.board;
    final figures = [
      FigureTile(label: 'Copies à corriger', value: '${b.toGradeCount}'),
      FigureTile(
        label: 'Élèves en ligne',
        value: '${b.online}',
        suffix: '/ ${b.studentCount}',
      ),
      FigureTile(label: 'Copies renvoyées', value: '${b.returned.length}'),
      FigureTile(
        label: 'Moyenne générale',
        value: b.average == null ? '—' : note2(b.average!),
        suffix: b.average == null ? '' : '/ 20',
      ),
    ];
    return [
      if (d.classes.isEmpty)
        InfoCard(
          icon: Icons.group_add,
          color: maquetteTint,
          title: 'Créez votre première classe',
          subtitle: 'Vous pourrez ensuite y ajouter vos élèves.',
          onTap: _createClass,
        ),
      if (desktop) ...[
        EvenRow(children: figures),
        const SizedBox(height: 8),
        DesktopHome(
          board: b,
          classes: d.classes,
          drafts: d.drafts,
          open: _open,
          go: context.go,
          createClass: _createClass,
        ),
      ] else ...[
        EvenRow(children: figures.sublist(0, 2)),
        EvenRow(children: figures.sublist(2)),
        ..._todo(b),
        ..._connectivity(b),
        ..._tracking(b),
        ..._exercises(d),
        ..._classes(d),
      ],
    ];
  }

  List<Widget> _todo(ProfDashboard b) => [
    const SectionTitle('À faire'),
    if (b.toGrade.isEmpty && b.returned.isEmpty)
      const InfoCard(
        icon: Icons.task_alt,
        title: 'Rien en attente',
        subtitle: 'Aucune copie à corriger pour le moment.',
      ),
    for (final g in b.toGrade)
      InfoCard(
        icon: Icons.edit_document,
        iconColor: const Color(0xFFB85200),
        color: Maquette.orangeBg,
        accent: Maquette.orange,
        title: g.count == 1
            ? '1 copie papier à corriger'
            : '${g.count} copies papier à corriger',
        subtitle: g.info.title,
        action: PillButton(
          'Corriger',
          onPressed: () => _open('/prof/evaluations/${g.info.id}/copies'),
        ),
      ),
    if (b.returned.isNotEmpty) _returned(b),
    if (b.running.isNotEmpty) ...[
      SectionTitle(
        b.running.length > 1 ? 'Évaluations en cours' : 'Évaluation en cours',
        links: [
          (label: 'Tout voir', onTap: () => context.go('/prof/evaluations')),
        ],
      ),
      for (final r in b.running) _running(r),
    ],
  ];

  List<Widget> _connectivity(ProfDashboard b) => [
    const SectionTitle('Connectivité'),
    InfoCard(
      icon: b.online > 0 ? Icons.wifi : Icons.wifi_off,
      iconColor: const Color(0xFF2E7D32),
      color: Maquette.onlineBg,
      title: '${_count(b.online, 'élève')} en ligne',
      subtitle:
          '${_count(b.today, 'venu')} aujourd\'hui · '
          '${_count(b.never, 'jamais connecté')}',
      onTap: () => _open('/prof/connectivite'),
    ),
  ];

  List<Widget> _exercises(_Data d) => [
    SectionTitle(
      'Exercices',
      links: [(label: 'Banque', onTap: () => context.go('/prof/exercices'))],
    ),
    EvenRow(
      children: [
        _BigButton(
          icon: Icons.auto_awesome,
          label: 'Créer un QCM avec une IA',
          onTap: () => _open('/prof/exercices/import'),
        ),
        _BigButton(
          icon: Icons.picture_as_pdf,
          label: 'Déposer un exercice PDF',
          onTap: () => _open('/prof/exercices/pdf'),
        ),
      ],
    ),
    if (d.drafts > 0)
      InfoCard(
        icon: Icons.pending_actions,
        title: '${_count(d.drafts, 'brouillon')} à relire',
        subtitle: 'À valider avant de les donner aux élèves',
        onTap: () => context.go('/prof/exercices'),
      ),
  ];

  List<Widget> _classes(_Data d) => [
    SectionTitle(
      'Mes classes',
      links: [
        (label: '+ Classe', onTap: _createClass),
        (label: 'Tous les élèves', onTap: () => _open('/prof/eleves')),
      ],
    ),
    for (final c in d.classes)
      InfoCard(
        icon: Icons.groups,
        title: c.name,
        subtitle: '${_count(c.studentCount ?? 0, 'élève')} · ${c.schoolYear}',
        onTap: () => _open('/prof/classe/${c.id}'),
      ),
  ];

  Widget _returned(ProfDashboard b) {
    final names = b.returned.map((r) => r.student).toSet().toList();
    final more = names.length - 3;
    // Une seule évaluation concernée : on ouvre directement ses copies.
    final evals = b.returned.map((r) => r.info.id).toSet();
    return InfoCard(
      icon: Icons.replay,
      title: b.returned.length == 1
          ? '1 copie renvoyée en attente'
          : '${b.returned.length} copies renvoyées en attente',
      subtitle:
          '${names.take(3).join(' · ')}${more > 0 ? ' · et $more de plus' : ''}',
      onTap: () => evals.length == 1
          ? _open('/prof/evaluations/${evals.first}/copies')
          : context.go('/prof/evaluations'),
    );
  }

  Widget _running(RunningEvaluation r) => InfoCard(
    title: r.info.title,
    subtitle:
        '${r.info.durationMinutes} min · ferme le ${formatDate(r.info.closesAt)}',
    below: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: r.expected == 0
              ? 0
              : (r.received / r.expected).clamp(0, 1).toDouble(),
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
          color: Maquette.blue,
          backgroundColor: maquetteTint,
        ),
        const SizedBox(height: 6),
        Text(
          '${r.received} ${r.received > 1 ? 'copies rendues' : 'copie rendue'} '
          'sur ${r.expected}',
          style: const TextStyle(fontSize: 14, color: Maquette.grey),
        ),
      ],
    ),
    action: PillButton(
      'Copies',
      tonal: true,
      onPressed: () => _open('/prof/evaluations/${r.info.id}/copies'),
    ),
  );

  List<Widget> _tracking(ProfDashboard b) {
    final g = b.grid;
    final students = b.toWatch(5);
    void open() => context.go('/prof/suivi');
    return [
      SectionTitle(
        'Suivi des élèves',
        links: [(label: 'Grille complète', onTap: open)],
      ),
      if (g == null || students.isEmpty)
        const InfoCard(
          icon: Icons.insights,
          title: 'Aucune note pour le moment',
          subtitle: 'La grille se remplit avec les premières copies notées.',
        )
      else ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
          child: Text(
            '${b.tracked?.name ?? 'Dernière classe évaluée'} · élèves à '
            'suivre d\'abord (moyennes les plus basses)',
            style: const TextStyle(color: Maquette.grey, fontSize: 13.5),
          ),
        ),
        InkWell(
          onTap: open,
          child: Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            columnWidths: const {0: FlexColumnWidth(2.1)},
            children: [
              TableRow(
                children: [
                  _head('Élève', left: true),
                  for (final e in g.evaluations)
                    _head(shortEvaluationTitle(e.title)),
                  _head('Moy.'),
                ],
              ),
              for (final s in students)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Text(
                        s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    for (final e in g.evaluations) _cell(g.note(s.id, e.id)),
                    _cell(g.studentAverage(s.id), bold: true),
                  ],
                ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(3, 6, 3, 6),
          child: Wrap(
            spacing: 14,
            children: [
              _Legend(8, 'moins de 10'),
              _Legend(12, '10 à 14'),
              _Legend(16, 'plus de 14'),
            ],
          ),
        ),
      ],
    ];
  }

  static Widget _head(String text, {bool left = false}) => Padding(
    padding: const EdgeInsets.all(3),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: left ? TextAlign.start : TextAlign.center,
      style: const TextStyle(fontSize: 12.5, color: Maquette.grey),
    ),
  );

  static Widget _cell(double? n, {bool bold = false}) => Container(
    height: 34,
    margin: const EdgeInsets.all(1.5),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: n == null ? Maquette.greyBg : noteBackground(n),
      borderRadius: BorderRadius.circular(6),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        n == null ? '—' : (bold ? note2(n) : formatNote(n)),
        style: TextStyle(fontWeight: bold ? FontWeight.bold : null),
      ),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend(this.note, this.label);
  final double note;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(
          color: noteBackground(note),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 12.5, color: Maquette.grey)),
    ],
  );
}

/// Grande case bleu clair de la maquette (exercices).
class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: maquetteTint,
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          children: [
            Icon(icon, color: maquetteTintText, size: 26),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: maquetteTintText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
