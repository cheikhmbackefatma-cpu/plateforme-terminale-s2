import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../../data/class_repository.dart';
import '../../data/models.dart';
import '../widgets/common.dart';
import 'student_dialogs.dart';

/// Détail d'une classe : code d'invitation et liste des élèves.
class ClassDetailPage extends StatefulWidget {
  const ClassDetailPage({
    super.key,
    required this.classId,
    required this.classes,
  });

  final String classId;
  final ClassRepository classes;

  @override
  State<ClassDetailPage> createState() => _ClassDetailPageState();
}

class _ClassDetailPageState extends State<ClassDetailPage> {
  SchoolClass? _class;
  List<StudentRow> _students = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final all = await widget.classes.myClasses();
      final students = await widget.classes.students(classId: widget.classId);
      setState(() {
        _class = all.firstWhere((c) => c.id == widget.classId);
        _students = students;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) showInfo(context, done);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _class;
    return Scaffold(
      appBar: AppBar(title: Text(c?.name ?? 'Classe')),
      body: _loading && c == null
          ? const Center(child: CircularProgressIndicator())
          : c == null
          ? const Center(child: Text('Classe introuvable'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Code d\'invitation'),
                        Row(
                          children: [
                            SelectableText(
                              c.inviteCode ?? '',
                              style: Theme.of(context).textTheme.displaySmall
                                  ?.copyWith(letterSpacing: 6),
                            ),
                            IconButton(
                              tooltip: 'Copier',
                              icon: const Icon(Icons.copy),
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: c.inviteCode ?? ''),
                                );
                                showInfo(context, 'Code copié');
                              },
                            ),
                          ],
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Inscriptions ouvertes'),
                          value: c.inviteOpen,
                          onChanged: (v) => _run(
                            () => widget.classes.setInviteOpen(c.id, v),
                            v
                                ? 'Inscriptions ouvertes'
                                : 'Inscriptions fermées',
                          ),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.refresh),
                          label: const Text('Générer un nouveau code'),
                          onPressed: () => _run(
                            () => widget.classes.regenerateCode(c.id),
                            'Nouveau code généré',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '${_students.length} élève(s)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final s in _students)
                  ListTile(
                    leading: const Icon(Icons.person),
                    title: Text(s.fullName),
                    subtitle: Text(
                      s.phone != null
                          ? Identifiant.formatPhone(s.phone!)
                          : (s.email ?? ''),
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) async {
                        if (action == 'password') {
                          final pwd = await askNewPassword(context, s.fullName);
                          if (pwd != null) {
                            await _run(
                              () => widget.classes.resetStudentPassword(
                                s.id,
                                pwd,
                              ),
                              'Mot de passe de ${s.fullName} changé',
                            );
                          }
                        } else if (action == 'remove') {
                          await _run(
                            () => widget.classes.removeStudent(c.id, s.id),
                            '${s.fullName} retiré de la classe',
                          );
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'password',
                          child: Text('Nouveau mot de passe'),
                        ),
                        PopupMenuItem(
                          value: 'remove',
                          child: Text('Retirer de la classe'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
      floatingActionButton: c == null
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.person_add),
              label: const Text('Ajouter un élève'),
              onPressed: () async {
                final data = await askNewStudent(context);
                if (data != null) {
                  await _run(
                    () => widget.classes.createStudent(
                      fullName: data.fullName,
                      identifier: data.identifier,
                      password: data.password,
                      classId: c.id,
                    ),
                    'Compte de ${data.fullName} créé',
                  );
                }
              },
            ),
    );
  }
}
