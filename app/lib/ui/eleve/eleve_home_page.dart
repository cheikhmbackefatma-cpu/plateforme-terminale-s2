import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../platform/lockdown.dart';
import '../../services.dart';
import 'evaluations/evaluations_section.dart';
import 'evaluations/pre_exam_page.dart' show installInstructions;
import 'entrainement/practice_pages.dart';

/// Espace personnel de l'élève. Les évaluations arrivent à l'étape 3.
class EleveHomePage extends StatefulWidget {
  const EleveHomePage({super.key, required this.services});

  final AppServices services;

  @override
  State<EleveHomePage> createState() => _EleveHomePageState();
}

class _EleveHomePageState extends State<EleveHomePage> {
  late Future<List<SchoolClass>> _future = widget.services.classes.myClasses();
  final _evals = GlobalKey<EvaluationsSectionState>();

  StreamSubscription<String>? _push;

  @override
  void initState() {
    super.initState();
    // Notification reçue app ouverte : on prévient et on met la liste à jour.
    _push = widget.services.push?.incoming.listen((title) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(title)));
      _reload();
    });
  }

  @override
  void dispose() {
    _push?.cancel();
    super.dispose();
  }

  void _reload() {
    setState(() => _future = widget.services.classes.myClasses());
    _evals.currentState?.reload();
    widget.services.sync.syncNow();
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.services.session.profile!;
    return Scaffold(
      appBar: AppBar(
        title: Text('Bonjour ${profile.fullName.split(' ').first}'),
        actions: [
          IconButton(
            tooltip: 'Se déconnecter',
            icon: const Icon(Icons.logout),
            onPressed: widget.services.session.auth.signOut,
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
                if (const Lockdown().mustInstallWebApp)
                  Card(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: const ListTile(
                      leading: Icon(Icons.add_to_home_screen),
                      title: Text('Installez la plateforme sur votre iPhone'),
                      subtitle: Text(installInstructions),
                    ),
                  ),
                Text(
                  'Mes évaluations',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                SyncBanner(sync: widget.services.sync),
                EvaluationsSection(
                  key: _evals,
                  repo: widget.services.evaluations,
                  sync: widget.services.sync,
                  studentName: profile.fullName,
                ),
                const SizedBox(height: 24),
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
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.insights),
                    title: const Text('Mon suivi'),
                    subtitle: const Text('Mes notes et mon évolution'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/eleve/suivi'),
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
