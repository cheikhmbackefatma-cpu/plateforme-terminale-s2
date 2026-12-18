import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../../data/class_repository.dart';
import '../../data/models.dart';
import '../widgets/common.dart';
import 'credentials_sheet.dart';
import 'student_dialogs.dart';

/// Détail d'une classe : le prof y crée les comptes de ses élèves.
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

  Future<void> _addOne() async {
    final s = await askNewStudent(context);
    if (s == null) return;
    try {
      await widget.classes.createStudent(s, classId: widget.classId);
      await _load();
      if (!mounted) return;
      await showCredentialsSheet(context, [
        Credentials(
          fullName: s.fullName,
          identifier: s.identifier,
          password: s.password,
        ),
      ]);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _addList() async {
    final list = await askStudentList(context);
    if (list == null || list.isEmpty) return;
    try {
      final errors = await widget.classes.createStudents(
        list,
        classId: widget.classId,
      );
      await _load();
      if (!mounted) return;
      await showCredentialsSheet(
        context,
        [
          for (final (i, s) in list.indexed)
            if (errors[i] == null)
              Credentials(
                fullName: s.fullName,
                identifier: s.identifier,
                password: s.password,
              ),
        ],
        errors: [
          for (final (i, s) in list.indexed)
            if (errors[i] != null) '${s.fullName} : ${errors[i]}',
        ],
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _resetPassword(StudentRow s) async {
    final pwd = await askNewPassword(context, s.fullName);
    if (pwd == null) return;
    try {
      await widget.classes.resetStudentPassword(s.id, pwd);
      if (!mounted) return;
      await showCredentialsSheet(context, [
        Credentials(
          fullName: s.fullName,
          identifier: s.loginLabel,
          password: pwd,
        ),
      ]);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _remove(StudentRow s) async {
    try {
      await widget.classes.removeStudent(widget.classId, s.id);
      if (mounted) showInfo(context, '${s.fullName} retiré de la classe');
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _class;
    return Scaffold(
      appBar: AppBar(
        title: Text(c?.name ?? 'Classe'),
        actions: [
          if (c != null)
            TextButton.icon(
              onPressed: _addList,
              icon: const Icon(Icons.playlist_add),
              label: const Text('Ajouter une liste'),
            ),
        ],
      ),
      body: _loading && c == null
          ? const Center(child: CircularProgressIndicator())
          : c == null
          ? const Center(child: Text('Classe introuvable'))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    '${_students.length} élève(s) · ${c.schoolYear}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (_students.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'Ajoutez vos élèves un par un, ou collez une liste. '
                        'Chaque élève reçoit ses identifiants par WhatsApp, '
                        'SMS ou e-mail.',
                      ),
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
                        onSelected: (action) => action == 'password'
                            ? _resetPassword(s)
                            : _remove(s),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'password',
                            child: Text('Nouveau mot de passe provisoire'),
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
            ),
      floatingActionButton: c == null
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.person_add),
              label: const Text('Ajouter un élève'),
              onPressed: _addOne,
            ),
    );
  }
}
