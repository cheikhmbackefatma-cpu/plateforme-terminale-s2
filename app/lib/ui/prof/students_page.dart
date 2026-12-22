import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../../data/class_repository.dart';
import '../../data/models.dart';
import '../../domain/connexion.dart';
import '../desktop.dart';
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
          final side = isDesktop(context) ? desktopMargin : 16.0;
          return Column(
            crossAxisAlignment: isDesktop(context)
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(side, 16, side, 16),
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'Rechercher un élève',
                  ),
                  onChanged: (v) => setState(() => _filter = v.toLowerCase()),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: side),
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
                  child: LayoutBuilder(
                    builder: (context, box) {
                      // Ordinateur : deux ou trois élèves par rangée.
                      final n = isDesktop(context)
                          ? (box.maxWidth / 420).floor().clamp(1, 4)
                          : 1;
                      Widget tile(StudentRow s) => ListTile(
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
                      return ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.symmetric(
                          horizontal: isDesktop(context) ? 12 : 0,
                        ),
                        itemCount: (rows.length / n).ceil(),
                        itemBuilder: (context, i) => n == 1
                            ? tile(rows[i])
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (var j = i * n; j < (i + 1) * n; j++)
                                    Expanded(
                                      child: j < rows.length
                                          ? tile(rows[j])
                                          : const SizedBox.shrink(),
                                    ),
                                ],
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
