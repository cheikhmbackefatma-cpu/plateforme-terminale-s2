import 'package:material_ui/material_ui.dart';

import '../../data/class_repository.dart';
import '../../data/models.dart';
import '../../data/session.dart';
import 'entrainement/practice_pages.dart';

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
                      subtitle: Text(
                        'Votre professeur vous ajoutera à votre classe.',
                      ),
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
                const PracticeShortcut(),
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
    );
  }
}
