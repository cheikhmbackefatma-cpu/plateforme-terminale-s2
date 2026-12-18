import 'package:material_ui/material_ui.dart';

import '../../data/class_repository.dart';
import '../../data/models.dart';
import '../../data/session.dart';
import '../widgets/common.dart';

/// Espace personnel de l'élève. Les évaluations arrivent à l'étape 3.
class EleveHomePage extends StatefulWidget {
  const EleveHomePage({
    super.key,
    required this.session,
    required this.classes,
  });

  final AppSession session;
  final ClassRepository classes;

  @override
  State<EleveHomePage> createState() => _EleveHomePageState();
}

class _EleveHomePageState extends State<EleveHomePage> {
  late Future<List<SchoolClass>> _future = widget.classes.myClasses();

  void _reload() => setState(() => _future = widget.classes.myClasses());

  Future<void> _joinClass() async {
    final code = await showDialog<String>(
      context: context,
      builder: (context) {
        final ctrl = TextEditingController();
        return AlertDialog(
          title: const Text('Rejoindre une classe'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Code d\'invitation'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              child: const Text('Rejoindre'),
            ),
          ],
        );
      },
    );
    if (code == null || code.trim().isEmpty) return;
    try {
      final name = await widget.session.auth.joinClass(code);
      if (mounted) showInfo(context, 'Vous avez rejoint $name.');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.session.profile!;
    return Scaffold(
      appBar: AppBar(
        title: Text('Bonjour ${profile.fullName.split(' ').first}'),
        actions: [
          IconButton(
            tooltip: 'Se déconnecter',
            icon: const Icon(Icons.logout),
            onPressed: widget.session.auth.signOut,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: FutureBuilder<List<SchoolClass>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Impossible de charger vos classes.\n'
                      'Tirez vers le bas pour réessayer.',
                    ),
                  ),
                ],
              );
            }
            final list = snap.data!;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Mes classes',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (list.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('Vous n\'êtes rattaché à aucune classe.'),
                      subtitle: Text('Demandez le code à votre professeur.'),
                    ),
                  ),
                for (final c in list)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.groups),
                      title: Text(c.name),
                      subtitle: Text('Année ${c.schoolYear}'),
                    ),
                  ),
                const SizedBox(height: 24),
                Text(
                  'Mes évaluations',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.assignment_outlined),
                    title: Text('Aucune évaluation pour le moment'),
                    subtitle: Text(
                      'Les évaluations assignées par votre professeur apparaîtront ici.',
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _joinClass,
        icon: const Icon(Icons.group_add),
        label: const Text('Rejoindre une classe'),
      ),
    );
  }
}
