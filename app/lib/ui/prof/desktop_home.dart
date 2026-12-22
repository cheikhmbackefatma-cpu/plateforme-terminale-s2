import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/prof_dashboard.dart';
import '../desktop.dart';
import '../desktop_widgets.dart';
import '../eleve/evaluations/evaluations_section.dart' show formatDate;
import '../widgets/maquette.dart';

/// Accueil du prof sur ordinateur : le travail à gauche, les raccourcis à
/// droite. Mêmes informations que sur le téléphone.
class DesktopHome extends StatelessWidget {
  const DesktopHome({
    super.key,
    required this.board,
    required this.classes,
    required this.drafts,
    required this.open,
    required this.go,
    required this.createClass,
  });

  final ProfDashboard board;
  final List<SchoolClass> classes;
  final int drafts;

  /// Ouvre un écran par-dessus l'accueil.
  final ValueChanged<String> open;

  /// Va à un onglet du menu.
  final ValueChanged<String> go;
  final VoidCallback createClass;

  @override
  Widget build(BuildContext context) => TwoColumns(
    leftFlex: 7,
    rightFlex: 4,
    left: [
      _todo(),
      if (board.running.isNotEmpty) _running(),
      _tracking(context),
    ],
    right: [_connectivity(), _exercises(), _classes()],
  );

  Widget _todo() {
    final names = board.returned.map((r) => r.student).toSet().toList();
    final more = names.length - 3;
    // Une seule évaluation concernée : on ouvre directement ses copies.
    final evals = board.returned.map((r) => r.info.id).toSet();
    return _Panel(
      title: 'À faire',
      children: [
        if (board.toGrade.isEmpty && board.returned.isEmpty)
          const _Line(
            icon: Icons.task_alt,
            title: 'Rien en attente',
            detail: 'Aucune copie à corriger pour le moment.',
          ),
        for (final g in board.toGrade)
          _Line(
            icon: Icons.edit_document,
            urgent: true,
            title: '${compte(g.count, 'copie')} papier à corriger',
            detail: g.info.title,
            trailing: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => open('/prof/evaluations/${g.info.id}/copies'),
              child: const Text('Corriger'),
            ),
          ),
        if (board.returned.isNotEmpty)
          _Line(
            icon: Icons.replay,
            title:
                '${board.returned.length} '
                '${board.returned.length > 1 ? 'copies renvoyées' : 'copie renvoyée'} '
                'en attente',
            detail:
                '${names.take(3).map(nomPropre).join(' · ')}'
                '${more > 0 ? ' · et $more de plus' : ''}',
            onTap: () => evals.length == 1
                ? open('/prof/evaluations/${evals.first}/copies')
                : go('/prof/evaluations'),
          ),
      ],
    );
  }

  Widget _running() => _Panel(
    title: board.running.length > 1
        ? 'Évaluations en cours'
        : 'Évaluation en cours',
    links: [(label: 'Tout voir', onTap: () => go('/prof/evaluations'))],
    children: [
      for (final r in board.running)
        _Row(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.info.title, style: _titleStyle),
                    const SizedBox(height: 2),
                    Text(
                      '${r.info.durationMinutes} min · ferme le '
                      '${formatDate(r.info.closesAt)}',
                      style: _detailStyle,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: LinearProgressIndicator(
                            value: r.expected == 0
                                ? 0
                                : (r.received / r.expected)
                                      .clamp(0, 1)
                                      .toDouble(),
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(3),
                            color: Maquette.blue,
                            backgroundColor: maquetteTint,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Text(
                          '${r.received} '
                          '${r.received > 1 ? 'copies rendues' : 'copie rendue'} '
                          'sur ${r.expected}',
                          style: _detailStyle,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              ToolbarButton(
                icon: Icons.inbox_outlined,
                label: 'Copies',
                onPressed: () => open('/prof/evaluations/${r.info.id}/copies'),
              ),
            ],
          ),
        ),
    ],
  );

  Widget _tracking(BuildContext context) {
    final g = board.grid;
    final students = board.toWatch(5);
    void all() => go('/prof/suivi');
    if (g == null || students.isEmpty) {
      return const _Panel(
        title: 'Élèves à suivre',
        children: [
          _Line(
            icon: Icons.insights,
            title: 'Aucune note pour le moment',
            detail: 'La grille se remplit avec les premières copies notées.',
          ),
        ],
      );
    }
    Widget cell(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
      child: child,
    );
    Widget head(String text) => cell(
      Tooltip(
        message: text,
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Maquette.grey,
          ),
        ),
      ),
    );
    Widget note(double? n) => cell(
      n == null
          ? const Text('—', style: TextStyle(color: Maquette.grey))
          : NotePill(n),
    );
    return _Panel(
      title: 'Élèves à suivre',
      detail:
          '${board.tracked?.name ?? 'Dernière classe évaluée'} · les moyennes '
          'les plus basses',
      links: [(label: 'Grille complète', onTap: all)],
      children: [
        _Row(
          onTap: all,
          child: Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            columnWidths: const {0: FlexColumnWidth(1.8)},
            border: const TableBorder(
              horizontalInside: BorderSide(color: Color(0xFFE6EAF3)),
            ),
            children: [
              TableRow(
                children: [
                  head('Élève'),
                  for (final e in g.evaluations) head(e.title),
                  head('Moyenne'),
                ],
              ),
              for (final s in students)
                TableRow(
                  children: [
                    cell(
                      Text(
                        nomPropre(s.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _titleStyle,
                      ),
                    ),
                    for (final e in g.evaluations) note(g.note(s.id, e.id)),
                    note(g.studentAverage(s.id)),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _connectivity() {
    Widget line(String label, int n, {Color? dot}) => _Row(
      onTap: () => open('/prof/connectivite'),
      child: Row(
        children: [
          Icon(Icons.circle, size: 9, color: dot ?? const Color(0xFFB4BAC8)),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
          Text(
            '$n',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
    return _Panel(
      title: 'Connectivité',
      links: [(label: 'Détail', onTap: () => open('/prof/connectivite'))],
      children: [
        line(
          'En ligne maintenant',
          board.online,
          dot: board.online > 0 ? const Color(0xFF2E7D32) : null,
        ),
        line('Venus aujourd\'hui', board.today),
        line(
          'Jamais connectés',
          board.never,
          dot: board.never > 0 ? Maquette.orange : null,
        ),
      ],
    );
  }

  Widget _exercises() => _Panel(
    title: 'Exercices',
    links: [(label: 'Banque', onTap: () => go('/prof/exercices'))],
    children: [
      _Line(
        icon: Icons.auto_awesome,
        title: 'Créer un QCM avec une IA',
        onTap: () => open('/prof/exercices/import'),
      ),
      _Line(
        icon: Icons.picture_as_pdf,
        title: 'Déposer un exercice PDF',
        onTap: () => open('/prof/exercices/pdf'),
      ),
      if (drafts > 0)
        _Line(
          icon: Icons.pending_actions,
          title: '${compte(drafts, 'brouillon')} à relire',
          detail: 'À valider avant de les donner aux élèves',
          onTap: () => go('/prof/exercices'),
        ),
    ],
  );

  Widget _classes() => _Panel(
    title: 'Mes classes',
    links: [(label: '+ Classe', onTap: createClass)],
    children: [
      for (final c in classes)
        _Line(
          icon: Icons.groups,
          title: c.name,
          detail: '${compte(c.studentCount ?? 0, 'élève')} · ${c.schoolYear}',
          onTap: () => open('/prof/classe/${c.id}'),
        ),
    ],
  );
}

const _titleStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
const _detailStyle = TextStyle(fontSize: 13.5, color: Maquette.grey);

/// Cadre blanc : titre, liens à droite, puis des lignes séparées d'un trait.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.children,
    this.detail,
    this.links = const [],
  });

  final String title;
  final String? detail;
  final List<({String label, VoidCallback onTap})> links;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        side: desktopLine,
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.only(left: 20, right: 10),
            child: Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    detail ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _detailStyle,
                  ),
                ),
                for (final l in links)
                  TextButton(onPressed: l.onTap, child: Text(l.label)),
              ],
            ),
          ),
          for (final c in children) ...[
            const Divider(height: 1, color: Color(0xFFE6EAF3)),
            c,
          ],
        ],
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      child: child,
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.title,
    this.detail,
    this.trailing,
    this.onTap,
    this.urgent = false,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool urgent;

  @override
  Widget build(BuildContext context) => _Row(
    onTap: onTap,
    child: Row(
      children: [
        urgent
            ? Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Maquette.orangeBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 20, color: const Color(0xFFB85200)),
              )
            : RowBadge(icon: icon, round: false),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: _titleStyle),
              if (detail != null) ...[
                const SizedBox(height: 2),
                Text(
                  detail!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _detailStyle,
                ),
              ],
            ],
          ),
        ),
        if (trailing != null)
          trailing!
        else if (onTap != null)
          const Icon(Icons.chevron_right, color: Maquette.grey),
      ],
    ),
  );
}
