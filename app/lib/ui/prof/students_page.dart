import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../../data/class_repository.dart';
import '../../data/models.dart';

/// Tous les élèves inscrits, avec leur classe (le prof voit tout).
class StudentsPage extends StatefulWidget {
  const StudentsPage({super.key, required this.classes});

  final ClassRepository classes;

  @override
  State<StudentsPage> createState() => _StudentsPageState();
}

class _StudentsPageState extends State<StudentsPage> {
  late final Future<List<StudentRow>> _future = widget.classes.students();
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tous les élèves')),
      body: FutureBuilder<List<StudentRow>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Erreur : ${snap.error}'));
          }
          final rows = snap.data!
              .where((s) => s.fullName.toLowerCase().contains(_filter))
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
              Expanded(
                child: ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final s = rows[i];
                    return ListTile(
                      leading: const Icon(Icons.person),
                      title: Text(s.fullName),
                      subtitle: Text(
                        [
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
            ],
          );
        },
      ),
    );
  }
}
