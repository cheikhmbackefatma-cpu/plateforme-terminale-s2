import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../../data/class_repository.dart';
import '../../data/models.dart';
import '../../domain/connexion.dart';
import 'connexion_eleve.dart';

/// Tous les élèves inscrits, avec leur classe (le prof voit tout).
class StudentsPage extends StatefulWidget {
  const StudentsPage({super.key, required this.classes});

  final ClassRepository classes;

  @override
  State<StudentsPage> createState() => _StudentsPageState();
}

class _StudentsPageState extends State<StudentsPage> {
  late Future<List<StudentRow>> _future = _fetch();
  String _filter = '';
  FiltreConnexion _filtre = FiltreConnexion.tous;
  DateTime? _loadedAt;

  Future<List<StudentRow>> _fetch() async {
    final rows = await widget.classes.students();
    _loadedAt = DateTime.now();
    return rows;
  }

  Future<void> _reload() async {
    final f = _fetch();
    setState(() => _future = f);
    await f;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tous les élèves'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<StudentRow>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Erreur : ${snap.error}'));
          }
          final now = DateTime.now();
          final all = snap.data!;
          final rows = all
              .where((s) => s.fullName.toLowerCase().contains(_filter))
              .where((s) => correspond(s, _filtre, now))
              .toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'Rechercher un élève',
                  ),
                  onChanged: (v) => setState(() => _filter = v.toLowerCase()),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ResumeConnexion(
                  students: all,
                  now: now,
                  filtre: _filtre,
                  onFiltre: (f) => setState(() => _filtre = f),
                  misAJour: _loadedAt,
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final s = rows[i];
                      return ListTile(
                        leading: AvatarConnexion(student: s, now: now),
                        title: Text(s.fullName),
                        subtitle: DetailsConnexion(
                          student: s,
                          now: now,
                          premiereLigne: [
                            s.className ?? 'Sans classe',
                            if (s.phone != null)
                              Identifiant.formatPhone(s.phone!),
                            ?s.email,
                          ].join(' · '),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
