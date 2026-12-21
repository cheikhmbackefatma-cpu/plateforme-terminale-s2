import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/class_repository.dart';
import '../../data/models.dart';
import '../../data/session.dart';
import '../widgets/common.dart';

/// Tableau de bord du prof-administrateur : ses classes.
class ProfHomePage extends StatefulWidget {
  const ProfHomePage({super.key, required this.session, required this.classes});

  final AppSession session;
  final ClassRepository classes;

  @override
  State<ProfHomePage> createState() => _ProfHomePageState();
}

class _ProfHomePageState extends State<ProfHomePage> {
  late Future<List<SchoolClass>> _future = widget.classes.myClasses();

  void _reload() => setState(() => _future = widget.classes.myClasses());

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
      final c = await widget.classes.create(name);
      if (mounted) {
        showInfo(context, 'Classe « ${c.name} » créée.');
      }
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Espace prof'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/prof/connectivite'),
            icon: const Icon(Icons.wifi),
            label: const Text('Connectivité'),
          ),
          TextButton.icon(
            onPressed: () => context.push('/prof/suivi'),
            icon: const Icon(Icons.insights),
            label: const Text('Suivi'),
          ),
          TextButton.icon(
            onPressed: () => context.push('/prof/evaluations'),
            icon: const Icon(Icons.assignment),
            label: const Text('Évaluations'),
          ),
          TextButton.icon(
            onPressed: () => context.push('/prof/exercices'),
            icon: const Icon(Icons.library_books),
            label: const Text('Exercices'),
          ),
          TextButton.icon(
            onPressed: () => context.push('/prof/eleves'),
            icon: const Icon(Icons.people),
            label: const Text('Tous les élèves'),
          ),
          IconButton(
            tooltip: 'Se déconnecter',
            icon: const Icon(Icons.logout),
            onPressed: widget.session.auth.signOut,
          ),
        ],
      ),
      body: FutureBuilder<List<SchoolClass>>(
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
              child: Text(
                'Créez votre première classe, puis ajoutez-y vos élèves.',
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: Colors.green.shade50,
                child: ListTile(
                  leading: const Icon(Icons.wifi, color: Colors.green),
                  title: const Text('Connectivité'),
                  subtitle: const Text(
                    'Voir les élèves en ligne et leur dernière connexion',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/prof/connectivite'),
                ),
              ),
              for (final c in list)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.groups),
                    title: Text(c.name),
                    subtitle: Text(
                      '${c.studentCount ?? 0} élève(s) · ${c.schoolYear}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await context.push('/prof/classe/${c.id}');
                      _reload();
                    },
                  ),
                ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createClass,
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle classe'),
      ),
    );
  }
}
