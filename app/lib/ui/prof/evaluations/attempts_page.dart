import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/exam_guard.dart';
import '../../../domain/paper.dart';
import '../../widgets/common.dart';
import '../../eleve/evaluations/evaluations_section.dart' show formatDate;

/// Copies reçues pour une évaluation (la grille de suivi complète vient à l'étape 6).
class AttemptsPage extends StatefulWidget {
  const AttemptsPage({
    super.key,
    required this.repo,
    required this.evaluationId,
  });

  final EvaluationRepository repo;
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

  Future<List<AttemptRow>> _fetch() async {
    final rows = await widget.repo.attempts(evaluationId: widget.evaluationId);
    _reopens = await widget.repo.reopenInfos(evaluationId: widget.evaluationId);
    try {
      _duration = (await widget.repo.get(widget.evaluationId)).durationMinutes;
    } catch (_) {}
    return rows;
  }

  void _refresh() => setState(() => _future = _fetch());

  /// Copie rendue par erreur : le prof la renvoie à l'élève avec du temps.
  Future<void> _reopen(AttemptRow r) async {
    final suggested = suggestedReopenMinutes(_duration, r.elapsedSeconds);
    final ctrl = TextEditingController(text: '$suggested');
    final minutes = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Renvoyer la copie de ${r.studentName} ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'L\'élève pourra reprendre son devoir là où il s\'est arrêté, '
              'avec ses réponses déjà données.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Temps accordé (minutes)',
                helperText:
                    'Proposé : le temps qui lui restait ($suggested min).',
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Sa note est retirée jusqu\'au nouvel envoi. Il lui faudra '
              'internet pour voir la copie renvoyée, puis la clé d\'accès et '
              'le mode avion comme d\'habitude.',
              style: TextStyle(fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              final m = int.tryParse(ctrl.text.trim());
              if (m != null && m >= 1 && m <= 600) Navigator.pop(context, m);
            },
            child: const Text('Renvoyer'),
          ),
        ],
      ),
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
      appBar: AppBar(title: const Text('Copies reçues')),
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
          final notes = [for (final r in rows) ?r.note20];
          final toGrade = rows.where((r) => r.paperStatus == 'recue').length;
          final missing = rows.where((r) => r.paperStatus == 'attendue').length;
          return ListView(
            children: [
              ListTile(
                title: Text('${rows.length} copie(s)'),
                subtitle: Text(
                  [
                    notes.isEmpty
                        ? 'Moyenne : —'
                        : 'Moyenne : ${(notes.reduce((a, b) => a + b) / notes.length).toStringAsFixed(2)} / 20',
                    if (toGrade > 0) '$toGrade copie(s) papier à corriger',
                    if (missing > 0) '$missing copie(s) papier non reçue(s)',
                  ].join(' · '),
                ),
              ),
              for (final r in rows) _tile(r),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(AttemptRow r) {
    final reopen = _reopens[r.id];
    final reopened = reopen?.open ?? false;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: r.note20 == null
            ? Colors.grey.shade200
            : r.note20! < 10
            ? Colors.red.shade100
            : r.note20! < 14
            ? Colors.orange.shade100
            : Colors.green.shade100,
        child: reopened
            ? const Icon(Icons.replay)
            : r.note20 == null
            ? const Icon(Icons.edit_note)
            : Text(r.note20!.toStringAsFixed(0)),
      ),
      title: Text(r.studentName),
      subtitle: Text(
        [
          if (reopened)
            'Renvoyée à l\'élève · ${reopen!.minutes ?? '?'} min accordées',
          'rendue le ${formatDate(r.submittedAt)}',
          '${r.elapsedSeconds ~/ 60} min',
          if (r.submitReason == 'temps') 'temps écoulé',
          if (r.submitReason == 'incident') 'rendue après incident',
          if (r.late) 'commencée après la fermeture',
          ?paperStatusLabel(r),
          if (isWebAttempt(r.incidents)) webAttemptLabel,
          if (realIncidents(r.incidents).isNotEmpty)
            '${realIncidents(r.incidents).length} incident(s) : '
                '${realIncidents(r.incidents).map(incidentLabel).join(' ; ')}',
        ].join(' · '),
      ),
      isThreeLine: r.incidents.isNotEmpty || r.paperStatus != 'aucune',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            reopened
                ? 'en attente'
                : r.note20 == null
                ? 'à corriger'
                : '${formatPoints(r.note20!)} / 20',
          ),
          PopupMenuButton<String>(
            tooltip: 'Actions',
            onSelected: (v) => switch (v) {
              'voir' => _open(r),
              'renvoyer' => _reopen(r),
              _ => _cancelReopen(r),
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'voir', child: Text('Voir la copie')),
              if (!reopened)
                const PopupMenuItem(
                  value: 'renvoyer',
                  child: ListTile(
                    leading: Icon(Icons.replay),
                    title: Text('Renvoyer à l\'élève'),
                  ),
                ),
              if (reopened)
                const PopupMenuItem(
                  value: 'annuler',
                  child: Text('Annuler le renvoi'),
                ),
            ],
          ),
        ],
      ),
      onTap: () => _open(r),
    );
  }
}
