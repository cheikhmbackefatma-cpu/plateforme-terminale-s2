import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../../data/class_repository.dart';
import '../../data/models.dart';
import '../../domain/connexion.dart';
import '../widgets/common.dart';
import '../desktop.dart';
import '../desktop_widgets.dart';
import 'connexion_eleve.dart';
import 'credentials_sheet.dart';
import 'student_dialogs.dart';
import 'student_table.dart';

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
  List<StudentRow> _withoutClass = [];
  bool _loading = true;
  FiltreConnexion _filtre = FiltreConnexion.tous;
  DateTime? _loadedAt;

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
      final withoutClass = await widget.classes.studentsWithoutClass();
      setState(() {
        _class = all.firstWhere((c) => c.id == widget.classId);
        _students = students;
        _withoutClass = withoutClass;
        _loadedAt = DateTime.now();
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

  /// Remet dans la classe des élèves qui existent déjà mais n'ont plus de
  /// classe, puis propose de leur donner de nouveaux mots de passe.
  Future<void> _addWithoutClass() async {
    final picked = await askStudentsToAdd(context, _withoutClass);
    if (picked == null || picked.isEmpty) return;
    try {
      await widget.classes.addExistingStudents(widget.classId, [
        for (final s in picked) s.id,
      ]);
      await _load();
      if (!mounted) return;
      showInfo(context, '${picked.length} élève(s) remis dans la classe');
      await _resetPasswords(picked);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// Nouveaux mots de passe provisoires pour plusieurs élèves, puis liste à
  /// envoyer. Les comptes et les résultats des élèves ne sont pas touchés.
  Future<void> _resetPasswords(List<StudentRow> students) async {
    if (students.isEmpty) return;
    final ok = await confirmResetPasswords(context, students.length);
    if (!ok || !mounted) return;
    final items = [
      for (final s in students)
        (userId: s.id, password: generateTemporaryPassword()),
    ];
    final progress = ValueNotifier(0);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: ValueListenableBuilder<int>(
          valueListenable: progress,
          builder: (context, done, _) => Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 16),
              Expanded(child: Text('Mots de passe : $done / ${items.length}')),
            ],
          ),
        ),
      ),
    );
    List<String?> errors;
    try {
      errors = await widget.classes.resetStudentPasswords(
        items,
        onProgress: (done) => progress.value = done,
      );
    } finally {
      if (mounted) Navigator.of(context).pop();
    }
    if (!mounted) return;
    await showCredentialsSheet(
      context,
      [
        for (final (i, s) in students.indexed)
          if (errors[i] == null)
            Credentials(
              fullName: s.fullName,
              identifier: s.loginLabel,
              password: items[i].password,
            ),
      ],
      errors: [
        for (final (i, s) in students.indexed)
          if (errors[i] != null) '${s.fullName} : ${errors[i]}',
      ],
      title: 'Nouveaux mots de passe : envoyez-les aux élèves',
    );
  }

  Future<void> _remove(StudentRow s) async {
    final ok = await confirmAction(
      context,
      title: 'Retirer ${s.fullName} de la classe ?',
      message:
          'L\'élève ne verra plus les évaluations de cette classe. Son compte '
          'et ses notes sont gardés : vous pourrez le remettre dans la classe.',
      action: 'Retirer',
    );
    if (!ok || !mounted) return;
    try {
      await widget.classes.removeStudent(widget.classId, s.id);
      if (mounted) showInfo(context, '${s.fullName} retiré de la classe');
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Widget _studentMenu(StudentRow s) => PopupMenuButton<String>(
    tooltip: 'Actions',
    onSelected: (action) =>
        action == 'password' ? _resetPassword(s) : _remove(s),
    itemBuilder: (_) => const [
      PopupMenuItem(
        value: 'password',
        child: Text('Nouveau mot de passe provisoire'),
      ),
      PopupMenuItem(value: 'remove', child: Text('Retirer de la classe')),
    ],
  );

  List<Widget> _desktopStudents(DateTime now) => [
    const SizedBox(height: 16),
    DesktopToolbar(
      trailing: ToolbarButton(
        icon: Icons.key,
        label: 'Nouveaux mots de passe',
        onPressed: () => _resetPasswords(_students),
      ),
      children: [
        FiltresConnexion(
          students: _students,
          now: now,
          filtre: _filtre,
          onFiltre: (f) => setState(() => _filtre = f),
        ),
      ],
    ),
    StudentTable(
      students: [
        for (final s in _students)
          if (correspond(s, _filtre, now)) s,
      ],
      now: now,
      actions: _studentMenu,
    ),
    const SizedBox(height: 10),
    NoteConnexion(misAJour: _loadedAt),
  ];

  @override
  Widget build(BuildContext context) {
    final c = _class;
    final now = DateTime.now();
    final desktop = isDesktop(context);
    final tiles = [
      for (final s in _students.where((s) => correspond(s, _filtre, now)))
        ListTile(
          leading: AvatarConnexion(student: s, now: now),
          title: Text(s.fullName),
          subtitle: DetailsConnexion(
            student: s,
            now: now,
            premiereLigne: s.phone != null
                ? Identifiant.formatPhone(s.phone!)
                : (s.email ?? ''),
          ),
          trailing: _studentMenu(s),
        ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(c?.name ?? 'Classe'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
          if (c != null)
            TextButton.icon(
              style: appBarButtonStyle(context),
              onPressed: _addList,
              icon: const Icon(Icons.playlist_add),
              label: const Text('Ajouter une liste'),
            ),
          if (c != null)
            PopupMenuButton<String>(
              tooltip: 'Plus d\'actions',
              onSelected: (action) => action == 'existing'
                  ? _addWithoutClass()
                  : _resetPasswords(_students),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'existing',
                  enabled: _withoutClass.isNotEmpty,
                  child: ListTile(
                    leading: const Icon(Icons.group_add),
                    title: Text(
                      'Remettre des élèves sans classe '
                      '(${_withoutClass.length})',
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: 'passwords',
                  enabled: _students.isNotEmpty,
                  child: const ListTile(
                    leading: Icon(Icons.key),
                    title: Text('Nouveaux mots de passe pour toute la classe'),
                  ),
                ),
              ],
            ),
          if (c != null && desktop)
            HeaderButton(
              icon: Icons.person_add,
              label: 'Ajouter un élève',
              onPressed: _addOne,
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
                padding: EdgeInsets.all(desktop ? desktopMargin : 16),
                children: [
                  Text(
                    '${desktop ? compte(_students.length, 'élève') : '${_students.length} élève(s)'}'
                    ' · ${c.schoolYear}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (_withoutClass.isNotEmpty)
                    Card(
                      margin: const EdgeInsets.symmetric(vertical: 12),
                      child: ListTile(
                        leading: const Icon(Icons.group_add),
                        title: Text(
                          '${_withoutClass.length} élève(s) sans classe',
                        ),
                        subtitle: const Text(
                          'Leurs comptes existent toujours. Remettez-les dans '
                          'cette classe et envoyez-leur un nouveau mot de passe.',
                        ),
                        trailing: FilledButton(
                          onPressed: _addWithoutClass,
                          child: const Text('Remettre'),
                        ),
                        isThreeLine: true,
                      ),
                    ),
                  if (_students.isNotEmpty && !desktop)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _resetPasswords(_students),
                        icon: const Icon(Icons.key),
                        label: const Text(
                          'Nouveaux mots de passe pour toute la classe',
                        ),
                      ),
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
                  if (_students.isNotEmpty && !desktop)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: ResumeConnexion(
                        students: _students,
                        now: now,
                        filtre: _filtre,
                        onFiltre: (f) => setState(() => _filtre = f),
                        misAJour: _loadedAt,
                      ),
                    ),
                  if (!desktop)
                    ...tiles
                  else if (_students.isNotEmpty)
                    ..._desktopStudents(now),
                ],
              ),
            ),
      floatingActionButton: c == null || desktop
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.person_add),
              label: const Text('Ajouter un élève'),
              onPressed: _addOne,
            ),
    );
  }
}
