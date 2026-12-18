import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../eleve/evaluations/evaluations_section.dart' show formatDate;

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

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Évaluations')),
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
                  trailing: e.published
                      ? TextButton(
                          onPressed: () =>
                              context.push('/prof/evaluations/${e.id}/copies'),
                          child: const Text('Copies'),
                        )
                      : null,
                  onTap: () async {
                    await context.push('/prof/evaluations/${e.id}');
                    _reload();
                  },
                ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle évaluation'),
        onPressed: () async {
          await context.push('/prof/evaluations/nouveau');
          _reload();
        },
      ),
    );
  }
}
