import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../desktop.dart';
import '../../eleve/evaluations/evaluations_section.dart' show formatDate;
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

  void _reload() => setState(() => _future = widget.repo.listAll());

  Future<void> _open(String id) async {
    await context.push('/prof/evaluations/$id');
    if (mounted) _reload();
  }

  /// « Copies », puis le menu ⋮ tant que l'évaluation n'est pas fermée.
  Widget _actions(EvaluationInfo e, DateTime now) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      TextButton(
        onPressed: () => context.push('/prof/evaluations/${e.id}/copies'),
        child: const Text('Copies'),
      ),
      if (e.isClosed(now))
        const SizedBox(width: 48)
      else
        PopupMenuButton<VoidCallback>(
          tooltip: 'Autres actions',
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            for (final (icon, label, action) in [
              (
                Icons.chat,
                'Prévenir sur WhatsApp',
                () => prevenirSurWhatsApp(context, e),
              ),
              (
                Icons.key,
                'Envoyer la clé sur WhatsApp',
                () => envoyerCleSurWhatsApp(context, widget.repo, e),
              ),
            ])
              PopupMenuItem(
                value: action,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: Maquette.blue, size: 20),
                    const SizedBox(width: 10),
                    Text(
                      label,
                      style: const TextStyle(
                        color: Maquette.blue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
    ],
  );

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
      for (final e in list)
        e.published ? _actions(e, now) : const SizedBox.shrink(),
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
                        : e.isClosed(now)
                        ? Icons.lock
                        : Icons.event_available,
                  ),
                  title: Text(e.title),
                  subtitle: Text(
                    '${e.durationMinutes} min · du ${formatDate(e.opensAt)} '
                    'au ${formatDate(e.closesAt)}'
                    '${e.published ? '' : ' · brouillon'}',
                  ),
                  contentPadding: const EdgeInsets.only(left: 16, right: 4),
                  trailing: e.published ? _actions(e, now) : null,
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
