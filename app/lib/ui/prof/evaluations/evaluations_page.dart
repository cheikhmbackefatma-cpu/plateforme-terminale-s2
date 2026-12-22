import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../desktop.dart';
import '../../eleve/evaluations/evaluations_section.dart' show formatDate;
import '../../widgets/common.dart';
import '../../widgets/maquette.dart';
import 'prevenir_whatsapp.dart';

/// Liste des évaluations du prof.
class EvaluationsPage extends StatefulWidget {
  const EvaluationsPage({super.key, required this.repo});

  final EvaluationRepository repo;

  @override
  State<EvaluationsPage> createState() => _EvaluationsPageState();
}

class _EvaluationsPageState extends State<EvaluationsPage> {
  late Future<List<EvaluationInfo>> _future = widget.repo.listAll();

  /// Évaluation en cours de retrait ou de remise en publication.
  String? _busy;

  void _reload() => setState(() {
    _future = widget.repo.listAll();
  });

  Future<void> _open(String id) async {
    await context.push('/prof/evaluations/$id');
    if (mounted) _reload();
  }

  /// « Copies », puis le menu ⋮ : messages WhatsApp tant que l'épreuve
  /// n'est pas finie, retrait ou remise en publication.
  Widget _actions(EvaluationInfo e) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      TextButton(
        onPressed: () => context.push('/prof/evaluations/${e.id}/copies'),
        child: const Text('Copies'),
      ),
      if (_busy == e.id)
        const Padding(
          padding: EdgeInsets.all(14),
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        )
      else
        PopupMenuButton<VoidCallback>(
          tooltip: 'Autres actions',
          enabled: _busy == null,
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            if (!e.withdrawn && !e.isClosed(DateTime.now())) ...[
              PopupMenuItem(
                value: () => prevenirSurWhatsApp(context, e),
                child: const _MenuLine(
                  Icons.chat,
                  'Prévenir sur WhatsApp',
                  Maquette.blue,
                ),
              ),
              PopupMenuItem(
                value: () => envoyerCleSurWhatsApp(context, widget.repo, e),
                child: const _MenuLine(
                  Icons.key,
                  'Envoyer la clé sur WhatsApp',
                  Maquette.blue,
                ),
              ),
            ],
            e.withdrawn
                ? PopupMenuItem(
                    value: () => _restore(e),
                    child: const _MenuLine(
                      Icons.publish,
                      'Remettre en publication',
                      Maquette.blue,
                    ),
                  )
                : PopupMenuItem(
                    value: () => _withdraw(e),
                    child: const _MenuLine(
                      Icons.unpublished_outlined,
                      'Retirer de la publication',
                      Maquette.red,
                    ),
                  ),
          ],
        ),
    ],
  );

  Future<void> _withdraw(EvaluationInfo e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => WithdrawDialog(title: e.title),
    );
    if (ok != true) return;
    await _run(e, () => widget.repo.withdraw(e.id), 'Évaluation retirée.');
  }

  Future<void> _restore(EvaluationInfo e) => _run(
    e,
    () => widget.repo.restore(e),
    e.isClosed(DateTime.now())
        ? 'Évaluation remise en publication. Sa date de fermeture est passée : '
              'ouvrez-la pour choisir de nouvelles dates.'
        : 'Évaluation remise en publication.',
  );

  Future<void> _run(
    EvaluationInfo e,
    Future<void> Function() action,
    String done,
  ) async {
    setState(() => _busy = e.id);
    try {
      await action();
      if (mounted) showInfo(context, done);
    } catch (err) {
      if (mounted) showError(context, err);
    } finally {
      if (mounted) {
        _busy = null;
        _reload();
      }
    }
  }

  Widget _table(List<EvaluationInfo> list, DateTime now) => DesktopTable(
    columns: const [
      ('Évaluation', 6),
      ('État', 2),
      ('Durée', 2),
      ('Ouverture', 3),
      ('Fermeture', 3),
    ],
    rows: [
      for (final e in list)
        (
          onTap: () => _open(e.id),
          cells: [
            Text(
              e.title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            !e.published
                ? const StatusTag.todo('Brouillon')
                : e.withdrawn
                ? const StatusTag(
                    'Retirée',
                    bg: Color(0xFFE4E6EB),
                    fg: Color(0xFF4A4F5C),
                  )
                : e.isClosed(now)
                ? const StatusTag.neutral('Fermée')
                : e.isOpen(now)
                ? const StatusTag.ok('Ouverte')
                : const StatusTag.neutral('À venir'),
            Text('${e.durationMinutes} min'),
            Text(formatDate(e.opensAt)),
            Text(formatDate(e.closesAt)),
          ],
        ),
    ],
    actionsWidth: 124,
    actions: [
      for (final e in list) e.published ? _actions(e) : const SizedBox.shrink(),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final desktop = isDesktop(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Évaluations'),
        actions: [
          if (desktop)
            HeaderButton(
              icon: Icons.add,
              label: 'Nouvelle évaluation',
              onPressed: () => _open('nouveau'),
            ),
        ],
      ),
      body: FutureBuilder<List<EvaluationInfo>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Erreur : ${snap.error}'));
          }
          final list = snap.data!;
          if (list.isEmpty) {
            return const Center(
              child: Text('Composez votre première évaluation.'),
            );
          }
          if (desktop) {
            return MaquettePage(wide: true, children: [_table(list, now)]);
          }
          return ListView(
            children: [
              for (final e in list)
                ListTile(
                  leading: Icon(
                    !e.published
                        ? Icons.edit_note
                        : e.withdrawn
                        ? Icons.unpublished_outlined
                        : e.isClosed(now)
                        ? Icons.lock
                        : Icons.event_available,
                  ),
                  title: Text(e.title),
                  subtitle: Text(
                    '${e.withdrawn ? 'Retirée · ' : ''}'
                    '${e.durationMinutes} min · du ${formatDate(e.opensAt)} '
                    'au ${formatDate(e.closesAt)}'
                    '${e.published ? '' : ' · brouillon'}',
                  ),
                  contentPadding: const EdgeInsets.only(left: 16, right: 4),
                  trailing: e.published ? _actions(e) : null,
                  onTap: () => _open(e.id),
                ),
            ],
          );
        },
      ),
      floatingActionButton: desktop
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.add),
              label: const Text('Nouvelle évaluation'),
              onPressed: () => _open('nouveau'),
            ),
    );
  }
}

class _MenuLine extends StatelessWidget {
  const _MenuLine(this.icon, this.label, this.color);

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: color, size: 20),
      const SizedBox(width: 10),
      Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    ],
  );
}

/// Confirmation du retrait : dit ce qui change et ce qui est gardé.
class WithdrawDialog extends StatelessWidget {
  const WithdrawDialog({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Retirer cette évaluation ?'),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '« $title » ne sera plus proposée aux élèves qui ne l\'ont pas '
              'faite.',
            ),
            const SizedBox(height: 12),
            for (final (icon, text) in const [
              (Icons.folder_outlined, 'Les copies et les notes sont gardées.'),
              (
                Icons.visibility_outlined,
                'Les élèves qui l\'ont faite voient toujours leur note.',
              ),
              (
                Icons.edit_outlined,
                'Un élève en train de composer peut finir et rendre sa copie.',
              ),
              (
                Icons.wifi_off,
                'Un téléphone sans internet peut encore l\'afficher jusqu\'à '
                    'sa prochaine connexion.',
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 20, color: Maquette.blue),
                    const SizedBox(width: 10),
                    Expanded(child: Text(text)),
                  ],
                ),
              ),
            const Text('Vous pourrez la remettre en publication plus tard.'),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Annuler'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Maquette.red,
          minimumSize: const Size(0, 42),
        ),
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Retirer'),
      ),
    ],
  );
}
