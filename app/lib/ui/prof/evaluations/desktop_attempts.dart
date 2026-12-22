import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/attempt.dart';
import '../../../domain/exam_guard.dart';
import '../../desktop.dart';
import '../../desktop_widgets.dart';
import '../../eleve/evaluations/evaluations_section.dart' show formatDate;
import '../../suivi/note_style.dart';
import '../../widgets/maquette.dart';

enum _Vue { toutes, aCorriger, incidents }

/// Copies reçues sur ordinateur : une ligne courte par copie. Les incidents
/// sont résumés ; leur détail s'ouvre à la demande.
class DesktopAttempts extends StatefulWidget {
  const DesktopAttempts({
    super.key,
    required this.title,
    required this.rows,
    required this.reopens,
    required this.durationMinutes,
    required this.onOpen,
    required this.onReopen,
    required this.onCancelReopen,
  });

  final String title;
  final List<AttemptRow> rows;
  final Map<String, ReopenInfo> reopens;
  final int durationMinutes;
  final ValueChanged<AttemptRow> onOpen;
  final ValueChanged<AttemptRow> onReopen;
  final ValueChanged<AttemptRow> onCancelReopen;

  @override
  State<DesktopAttempts> createState() => _DesktopAttemptsState();
}

class _DesktopAttemptsState extends State<DesktopAttempts> {
  _Vue _vue = _Vue.toutes;

  bool _reopened(AttemptRow r) => widget.reopens[r.id]?.open ?? false;

  bool _in(_Vue v, AttemptRow r) => switch (v) {
    _Vue.toutes => true,
    _Vue.aCorriger => r.paperStatus == 'recue' && !_reopened(r),
    _Vue.incidents => incidentSummary(r.incidents).isNotEmpty,
  };

  int _count(_Vue v) => widget.rows.where((r) => _in(v, r)).length;

  @override
  Widget build(BuildContext context) {
    final notes = [for (final r in widget.rows) ?r.note20];
    final shown = widget.rows.where((r) => _in(_vue, r)).toList();
    String note(double Function() n) => notes.isEmpty ? '—' : note2(n());
    return ListView(
      padding: const EdgeInsets.fromLTRB(desktopMargin, 20, desktopMargin, 24),
      children: [
        if (widget.title.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              widget.title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
        Row(
          children: [
            for (final (i, (label, value, suffix)) in [
              ('Copies reçues', '${widget.rows.length}', ''),
              (
                'Moyenne',
                note(() => notes.reduce((a, b) => a + b) / notes.length),
                '/ 20',
              ),
              (
                'Meilleure note',
                note(() => notes.reduce((a, b) => a > b ? a : b)),
                '/ 20',
              ),
              (
                'Note la plus basse',
                note(() => notes.reduce((a, b) => a < b ? a : b)),
                '/ 20',
              ),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 14),
              Expanded(
                child: FigureTile(
                  label: label,
                  value: value,
                  suffix: value == '—' ? '' : suffix,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 18),
        DesktopToolbar(
          children: [
            FilterTabs<_Vue>(
              value: _vue,
              items: [
                (_Vue.toutes, 'Toutes', widget.rows.length),
                if (_count(_Vue.aCorriger) > 0 || _vue == _Vue.aCorriger)
                  (_Vue.aCorriger, 'À corriger', _count(_Vue.aCorriger)),
                if (_count(_Vue.incidents) > 0 || _vue == _Vue.incidents)
                  (_Vue.incidents, 'Avec incidents', _count(_Vue.incidents)),
              ],
              onChanged: (v) => setState(() => _vue = v),
            ),
          ],
        ),
        DesktopTable(
          columns: const [
            ('Élève', 5),
            ('Note / 20', 4),
            ('Rendue le', 3),
            ('Durée', 2),
            ('Surveillance', 6),
          ],
          rows: [
            for (final r in shown)
              (
                onTap: () => widget.onOpen(r),
                cells: [
                  Text(
                    nomPropre(r.studentName),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  _note(r),
                  Text(formatDate(r.submittedAt)),
                  Text(dureeLisible(r.workedSeconds(widget.durationMinutes))),
                  _surveillance(r),
                ],
              ),
          ],
          actionsWidth: 234,
          actions: [
            for (final r in shown)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (r.submitReason == 'incident' && !_reopened(r))
                    ReopenButton(onPressed: () => widget.onReopen(r)),
                  _menu(r),
                ],
              ),
          ],
        ),
      ],
    );
  }

  Widget _note(AttemptRow r) {
    if (_reopened(r)) {
      final m = widget.reopens[r.id]?.minutes;
      return StatusTag.neutral(m == null ? 'Renvoyée' : 'Renvoyée · $m min');
    }
    final n = r.note20;
    if (n != null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: 62,
          padding: const EdgeInsets.symmetric(vertical: 5),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: noteBackground(n),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            note2(n),
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
          ),
        ),
      );
    }
    return r.paperStatus == 'attendue'
        ? const StatusTag.neutral('Copie papier attendue')
        : const StatusTag.todo('À corriger');
  }

  Widget _surveillance(AttemptRow r) {
    final summary = incidentSummary(r.incidents);
    final others = [
      if (r.submitReason == 'temps') 'Temps écoulé',
      if (r.submitReason == 'incident') 'Rendue après incident',
      if (r.late) 'Commencée après la fermeture',
      if (isWebAttempt(r.incidents)) 'Passée dans Safari',
    ];
    if (summary.isEmpty && others.isEmpty) {
      return const Text(
        'Rien à signaler',
        style: TextStyle(color: Maquette.grey),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.isNotEmpty) Text(summary.join(' · ')),
        if (others.isNotEmpty)
          Text(
            others.join(' · '),
            style: const TextStyle(fontSize: 13, color: Maquette.grey),
          ),
      ],
    );
  }

  Widget _menu(AttemptRow r) => PopupMenuButton<VoidCallback>(
    tooltip: 'Actions',
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: () => widget.onOpen(r),
        child: const Text('Voir la copie'),
      ),
      if (r.incidents.isNotEmpty)
        PopupMenuItem(
          value: () => showDialog<void>(
            context: context,
            builder: (_) => IncidentsDialog(row: r),
          ),
          child: const Text('Détail des incidents'),
        ),
      if (_reopened(r))
        PopupMenuItem(
          value: () => widget.onCancelReopen(r),
          child: const Text('Annuler le renvoi'),
        )
      else
        PopupMenuItem(
          value: () => widget.onReopen(r),
          child: const Text('Renvoyer à l\'élève'),
        ),
    ],
  );
}

/// Copie rendue après un incident : redonner la main à l'élève sans chercher
/// dans le menu ⋮.
class ReopenButton extends StatelessWidget {
  const ReopenButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      backgroundColor: maquetteTint,
      foregroundColor: maquetteTintText,
      shape: const StadiumBorder(),
    ),
    icon: const Icon(Icons.replay, size: 18),
    label: const Text('Renvoyer à l\'élève'),
    onPressed: onPressed,
  );
}

/// Tous les incidents d'une copie, dans l'ordre, avec leur heure.
class IncidentsDialog extends StatelessWidget {
  const IncidentsDialog({super.key, required this.row});

  final AttemptRow row;

  @override
  Widget build(BuildContext context) {
    final list = [...row.incidents]..sort((a, b) => a.at.compareTo(b.at));
    final summary = incidentSummary(list);
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      title: Text('Incidents de ${nomPropre(row.studentName)}'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (summary.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(summary.join(' · ')),
              ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: list.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, color: Color(0xFFE6EAF3)),
                itemBuilder: (_, i) => _line(list[i]),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  Widget _line(Incident i) {
    final t = i.at.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final timed = i.type == 'sortie' || i.type == 'reseau';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          SizedBox(
            width: 84,
            child: Text(
              '${two(t.hour)}:${two(t.minute)}:${two(t.second)}',
              style: const TextStyle(color: Maquette.grey),
            ),
          ),
          Expanded(
            child: Text(switch (i.type) {
              'sortie' => 'Sortie de l\'application',
              'reseau' => 'Internet réactivé',
              _ => incidentLabel(i),
            }),
          ),
          if (timed) Text(dureeLisible(i.seconds)),
        ],
      ),
    );
  }
}
