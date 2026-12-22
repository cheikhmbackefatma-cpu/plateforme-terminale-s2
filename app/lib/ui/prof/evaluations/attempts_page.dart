import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/class_repository.dart';
import '../../../data/evaluation_repository.dart';
import '../../../domain/exam_guard.dart';
import '../../../domain/liste_notes.dart';
import '../../../domain/paper.dart';
import '../../widgets/common.dart';
import '../../desktop.dart';
import '../../desktop_widgets.dart';
import 'desktop_attempts.dart';
import 'notes_print_dialog.dart';
import '../../widgets/maquette.dart';
import '../../eleve/evaluations/evaluations_section.dart' show formatDate;

/// Copies reçues pour une évaluation (la grille de suivi complète vient à l'étape 6).
class AttemptsPage extends StatefulWidget {
  const AttemptsPage({
    super.key,
    required this.repo,
    required this.classes,
    required this.evaluationId,
    this.profName = '',
  });

  /// Nom écrit sur la feuille de notes.
  final String profName;
  final EvaluationRepository repo;
  final ClassRepository classes;
  final String evaluationId;

  @override
  State<AttemptsPage> createState() => _AttemptsPageState();
}

/// Libellé de l'état de la copie papier, ou null s'il n'y en a pas.
String? paperStatusLabel(AttemptRow r) => switch (r.paperStatus) {
  'attendue' => 'copie papier non reçue',
  'recue' => 'copie papier à corriger',
  'corrigee' => 'copie papier corrigée (${formatPoints(r.paperScore ?? 0)} pt)',
  _ => null,
};

class _AttemptsPageState extends State<AttemptsPage> {
  late Future<List<AttemptRow>> _future = _fetch();
  Map<String, ReopenInfo> _reopens = {};
  int _duration = 60;
  String _title = '';
  bool _preparing = false;

  Future<List<AttemptRow>> _fetch() async {
    final rows = await widget.repo.attempts(evaluationId: widget.evaluationId);
    _reopens = await widget.repo.reopenInfos(evaluationId: widget.evaluationId);
    try {
      final e = await widget.repo.get(widget.evaluationId);
      _duration = e.durationMinutes;
      _title = e.title;
    } catch (_) {}
    return rows;
  }

  void _refresh() => setState(() => _future = _fetch());

  /// Copie rendue par erreur : le prof la renvoie à l'élève avec du temps.
  Future<void> _reopen(AttemptRow r) async {
    final suggested = suggestedReopenMinutes(
      _duration,
      r.workedSeconds(_duration),
    );
    final minutes = await showDialog<int>(
      context: context,
      builder: (context) =>
          ReopenDialog(studentName: r.studentName, suggested: suggested),
    );
    if (minutes == null || !mounted) return;
    try {
      await widget.repo.reopen(r.id, minutes);
      if (mounted) {
        showInfo(
          context,
          'Copie renvoyée à ${r.studentName} ($minutes min accordées).',
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
    _refresh();
  }

  Future<void> _cancelReopen(AttemptRow r) async {
    try {
      await widget.repo.cancelReopen(r.id);
      if (mounted) showInfo(context, 'Renvoi annulé : la note est rétablie.');
    } catch (e) {
      if (mounted) showError(context, e);
    }
    _refresh();
  }

  /// Liste des notes de toute la classe, relue au moment d'imprimer.
  Future<void> _print() async {
    if (_preparing) return;
    setState(() => _preparing = true);
    try {
      final e = await widget.repo.get(widget.evaluationId);
      final eleves = await widget.classes.students(classId: e.classId);
      final classe = (await widget.classes.myClasses())
          .where((c) => c.id == e.classId)
          .firstOrNull;
      final copies = await widget.repo.attempts(evaluationId: e.id);
      final renvois = await widget.repo.reopenInfos(evaluationId: e.id);
      if (!mounted) return;
      final lignes = listeNotes(
        classe: {for (final s in eleves) s.id: s.fullName},
        copies: copies,
        renvoyees: {
          for (final r in renvois.values)
            if (r.open) r.attemptId,
        },
      );
      await showDialog<void>(
        context: context,
        builder: (_) => NotesPrintDialog(
          store: widget.repo.store,
          enTete: (
            etablissement: '',
            professeur: widget.profName,
            classe: classe?.name ?? '',
            annee: classe?.schoolYear ?? '',
            titre: e.title,
            date: e.opensAt,
            dureeMinutes: e.durationMinutes,
          ),
          lignes: [
            for (final l in lignes)
              (name: nomPropre(l.name), note: l.note, remark: l.remark),
          ],
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<void> _open(AttemptRow r) async {
    final paper = r.paperStatus == 'recue' || r.paperStatus == 'corrigee';
    await context.push(
      paper ? '/prof/copie/${r.id}/papier' : '/prof/copie/${r.id}',
    );
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Copies reçues'),
        actions: [
          if (isDesktop(context))
            HeaderButton(
              icon: Icons.print,
              label: 'Imprimer les notes',
              onPressed: _print,
            )
          else
            IconButton(
              tooltip: 'Imprimer les notes',
              icon: const Icon(Icons.print),
              onPressed: _print,
            ),
        ],
      ),
      body: FutureBuilder<List<AttemptRow>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Erreur : ${snap.error}'));
          }
          final rows = snap.data!;
          if (rows.isEmpty) {
            return const Center(
              child: Text('Aucune copie reçue pour le moment.'),
            );
          }
          if (isDesktop(context)) {
            return DesktopAttempts(
              title: _title,
              rows: rows,
              reopens: _reopens,
              durationMinutes: _duration,
              onOpen: _open,
              onReopen: _reopen,
              onCancelReopen: _cancelReopen,
            );
          }
          final notes = [for (final r in rows) ?r.note20];
          final toGrade = rows.where((r) => r.paperStatus == 'recue').length;
          final missing = rows.where((r) => r.paperStatus == 'attendue').length;
          final average = notes.isEmpty
              ? '—'
              : (notes.reduce((a, b) => a + b) / notes.length)
                    .toStringAsFixed(2)
                    .replaceAll('.', ',');
          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                child: Text(
                  [
                    '${rows.length} copie(s)',
                    notes.isEmpty ? 'Moyenne : —' : 'Moyenne : $average / 20',
                    if (toGrade > 0) '$toGrade copie(s) papier à corriger',
                    if (missing > 0) '$missing copie(s) papier non reçue(s)',
                  ].join(' · '),
                  style: const TextStyle(color: Maquette.grey, fontSize: 15),
                ),
              ),
              for (final r in rows) ...[_tile(r), const Divider(height: 1)],
            ],
          );
        },
      ),
    );
  }

  /// Copie dont le menu ⋮ est ouvert (ligne surlignée, comme la maquette).
  String? _menuFor;

  Future<void> _menu(AttemptRow r, bool reopened, Offset at) async {
    setState(() => _menuFor = r.id);
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final v = await showMenu<String>(
      context: context,
      color: Colors.white,
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      position: RelativeRect.fromRect(
        Rect.fromLTWH(at.dx, at.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        const PopupMenuItem(
          value: 'voir',
          child: Text('Voir la copie', style: TextStyle(fontSize: 17)),
        ),
        if (!reopened)
          const PopupMenuItem(
            value: 'renvoyer',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.replay, color: Maquette.blue, size: 20),
                SizedBox(width: 6),
                Text(
                  'Renvoyer à l\'élève',
                  style: TextStyle(
                    color: Maquette.blue,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
              ],
            ),
          ),
        if (r.incidents.isNotEmpty)
          const PopupMenuItem(
            value: 'incidents',
            child: Text('Détail des incidents', style: TextStyle(fontSize: 17)),
          ),
        if (reopened)
          const PopupMenuItem(
            value: 'annuler',
            child: Text('Annuler le renvoi', style: TextStyle(fontSize: 17)),
          ),
      ],
    );
    if (mounted) setState(() => _menuFor = null);
    switch (v) {
      case 'voir':
        await _open(r);
      case 'renvoyer':
        await _reopen(r);
      case 'incidents':
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (_) => IncidentsDialog(row: r),
          );
        }
      case 'annuler':
        await _cancelReopen(r);
    }
  }

  Widget _tile(AttemptRow r) {
    final reopen = _reopens[r.id];
    final reopened = reopen?.open ?? false;
    final details = [
      'rendue le ${formatDate(r.submittedAt)}',
      '${r.workedSeconds(_duration) ~/ 60} min',
      if (r.submitReason == 'temps') 'temps écoulé',
      if (r.submitReason == 'incident') 'rendue après incident',
      if (r.late) 'commencée après la fermeture',
      ?paperStatusLabel(r),
      if (isWebAttempt(r.incidents)) webAttemptLabel,
      ...incidentSummary(r.incidents),
    ].join(' · ');
    const sub = TextStyle(color: Maquette.grey, fontSize: 14);
    return Material(
      color: _menuFor == r.id ? Maquette.blueTint : Colors.transparent,
      child: InkWell(
        onTap: () => _open(r),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 0, 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: reopened || r.note20 == null
                    ? Colors.grey.shade200
                    : r.note20! < 10
                    ? Colors.red.shade100
                    : r.note20! < 14
                    ? Colors.orange.shade100
                    : Colors.green.shade100,
                foregroundColor: Colors.black87,
                child: reopened
                    ? const Icon(Icons.replay)
                    : r.note20 == null
                    ? const Icon(Icons.edit_note)
                    : Text(
                        r.note20!.toStringAsFixed(0),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.studentName, style: const TextStyle(fontSize: 17)),
                    if (reopened)
                      Text(
                        'Renvoyée à l\'élève · '
                        '${reopen!.minutes ?? '?'} min accordées',
                        style: const TextStyle(
                          color: Maquette.blue,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      )
                    else
                      Text(details, style: sub),
                    if (!reopened && r.submitReason == 'incident')
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ReopenButton(onPressed: () => _reopen(r)),
                      ),
                  ],
                ),
              ),
              if (reopened)
                const Text('en attente', style: sub)
              else if (r.note20 == null)
                const Text('à corriger', style: sub),
              Builder(
                builder: (btn) => IconButton(
                  tooltip: 'Actions',
                  icon: const Icon(Icons.more_vert),
                  onPressed: () {
                    final box = btn.findRenderObject()! as RenderBox;
                    _menu(
                      r,
                      reopened,
                      box.localToGlobal(box.size.bottomRight(Offset.zero)),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fenêtre « Renvoyer la copie de … ? » (écran 2 de la maquette).
/// Renvoie le nombre de minutes accordées, ou null si annulé.
class ReopenDialog extends StatefulWidget {
  const ReopenDialog({
    super.key,
    required this.studentName,
    required this.suggested,
  });

  final String studentName;
  final int suggested;

  @override
  State<ReopenDialog> createState() => _ReopenDialogState();
}

class _ReopenDialogState extends State<ReopenDialog> {
  late final _ctrl = TextEditingController(text: '${widget.suggested}');
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _confirm() {
    final m = int.tryParse(_ctrl.text.trim());
    if (m == null || m < 1 || m > 600) {
      setState(() => _error = 'Entre 1 et 600 minutes.');
      return;
    }
    Navigator.pop(context, m);
  }

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(fontSize: 17, height: 1.25);
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Renvoyer la copie de ${widget.studentName} ?',
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'L\'élève pourra reprendre son devoir là où il s\'est arrêté, '
                'avec ses réponses déjà données.',
                style: body,
              ),
              const SizedBox(height: 14),
              const Text(
                'Temps accordé (minutes)',
                style: TextStyle(color: Maquette.grey, fontSize: 15),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _ctrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 20),
                onSubmitted: (_) => _confirm(),
                decoration: InputDecoration(
                  errorText: _error,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: const BorderSide(
                      color: Maquette.blue,
                      width: 2,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: const BorderSide(
                      color: Maquette.blue,
                      width: 2.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Proposé : le temps qui lui restait (${widget.suggested} min).',
                style: const TextStyle(color: Maquette.grey, fontSize: 15),
              ),
              const SizedBox(height: 14),
              const NoticeBox(
                accent: Maquette.orange,
                child: Text(
                  'Sa note actuelle est retirée jusqu\'au nouvel envoi. Il lui '
                  'faudra internet pour voir la copie renvoyée, puis la clé '
                  'd\'accès et le mode avion comme d\'habitude.',
                  style: TextStyle(fontSize: 15, height: 1.2),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(foregroundColor: Maquette.blue),
                    child: boldLabel('Annuler', size: 17),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: _confirm,
                    style: maquetteButton(Maquette.blue).copyWith(
                      minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
                    ),
                    child: boldLabel('Renvoyer', size: 17),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
