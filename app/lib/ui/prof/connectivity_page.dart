import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/class_repository.dart';
import '../../data/models.dart';
import '../../domain/connexion.dart';
import '../desktop.dart';
import '../desktop_widgets.dart';
import '../widgets/maquette.dart';
import 'connexion_eleve.dart';
import 'student_table.dart';

/// Espace réservé à la connectivité : qui est en ligne maintenant, qui est
/// venu aujourd'hui, qui ne s'est jamais connecté. Actualisé chaque minute
/// tant que la page est ouverte (une seule petite requête).
class ConnectivityPage extends StatefulWidget {
  const ConnectivityPage({
    super.key,
    required this.classes,
    this.refreshEvery = const Duration(minutes: 1),
  });

  final ClassRepository classes;
  final Duration refreshEvery;

  @override
  State<ConnectivityPage> createState() => _ConnectivityPageState();
}

class _ConnectivityPageState extends State<ConnectivityPage> {
  List<StudentRow>? _students;
  Object? _error;
  DateTime? _loadedAt;
  bool _loading = false;
  String? _classId; // null = toutes les classes
  int _vue = 0; // ordinateur : groupe affiché dans le tableau
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(widget.refreshEvery, (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final rows = await widget.classes.students();
      if (!mounted) return;
      setState(() {
        _students = rows;
        _error = null;
        _loadedAt = DateTime.now();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !isDesktop(context),
        title: const Text('Connectivité'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final all = _students;
    if (all == null) {
      return _error != null
          ? Center(child: Text('Erreur : $_error'))
          : const Center(child: CircularProgressIndicator());
    }
    final now = DateTime.now();

    // Un élève peut être dans plusieurs classes : une ligne par élève.
    final classes = <String, String>{
      for (final s in all)
        if (s.classId != null) s.classId!: s.className ?? 'Classe',
    };
    final rows = <String, StudentRow>{};
    final classNames = <String, List<String>>{};
    for (final s in all) {
      if (_classId != null && s.classId != _classId) continue;
      rows.putIfAbsent(s.id, () => s);
      if (s.className != null) {
        classNames.putIfAbsent(s.id, () => []).add(s.className!);
      }
    }
    final students = rows.values.toList();
    String classesOf(StudentRow s) =>
        (classNames[s.id] ?? const ['Sans classe']).join(', ');

    final online =
        students
            .where((s) => etatConnexion(s, now) == EtatConnexion.enLigne)
            .toList()
          ..sort((a, b) => b.lastSeenAt!.compareTo(a.lastSeenAt!));
    final today =
        students
            .where(
              (s) =>
                  etatConnexion(s, now) != EtatConnexion.enLigne &&
                  s.lastSeenAt != null &&
                  memeJour(s.lastSeenAt!, now),
            )
            .toList()
          ..sort((a, b) => b.lastSeenAt!.compareTo(a.lastSeenAt!));
    final never = students.where((s) => s.lastSeenAt == null).toList();
    final older =
        students
            .where((s) => s.lastSeenAt != null && !memeJour(s.lastSeenAt!, now))
            .toList()
          ..sort((a, b) => b.lastSeenAt!.compareTo(a.lastSeenAt!));

    Widget tile(StudentRow s) => ListTile(
      leading: AvatarConnexion(student: s, now: now),
      title: Text(s.fullName),
      subtitle: DetailsConnexion(
        student: s,
        now: now,
        premiereLigne: classesOf(s),
      ),
    );

    if (isDesktop(context)) {
      return _desktop(now, classes, classesOf, [
        ('Tous les élèves', [...online, ...today, ...older, ...never]),
        ('En ligne', online),
        ('Venus aujourd\'hui', [...online, ...today]),
        ('Venus avant aujourd\'hui', older),
        ('Jamais connectés', never),
      ]);
    }

    List<Widget> tiles(List<StudentRow> list) => [
      for (final s in list) tile(s),
    ];

    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (classes.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String?>(
                initialValue: _classId,
                decoration: const InputDecoration(labelText: 'Classe'),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Toutes les classes'),
                  ),
                  for (final e in classes.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => setState(() => _classId = v),
              ),
            ),
          Card(
            color: online.isEmpty
                ? theme.colorScheme.surfaceContainerHighest
                : Colors.green.shade50,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    online.isEmpty ? Icons.wifi_off : Icons.wifi,
                    size: 40,
                    color: online.isEmpty ? Colors.grey : Colors.green,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          online.length == 1
                              ? '1 élève en ligne'
                              : '${online.length} élèves en ligne',
                          style: theme.textTheme.headlineSmall,
                        ),
                        Text(
                          'sur ${students.length} · '
                          '${today.length + online.length} venus aujourd\'hui · '
                          '${never.length} jamais connectés',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_loadedAt != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Mis à jour à ${_hhmm(_loadedAt!)}, actualisation automatique '
                'chaque minute. « En ligne » = application ouverte avec du '
                'réseau dans les 7 dernières minutes.'
                '${_error != null ? ' Dernière actualisation échouée.' : ''}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          _Section(
            title: 'En ligne maintenant',
            count: online.length,
            initiallyExpanded: true,
            empty: 'Personne n\'a l\'application ouverte en ce moment.',
            children: tiles(online),
          ),
          _Section(
            title: 'Venus aujourd\'hui',
            count: today.length,
            initiallyExpanded: true,
            children: tiles(today),
          ),
          _Section(
            title: 'Jamais connectés',
            count: never.length,
            children: tiles(never),
          ),
          _Section(
            title: 'Venus avant aujourd\'hui',
            count: older.length,
            children: tiles(older),
          ),
        ],
      ),
    );
  }

  /// Ordinateur : les chiffres du haut servent de filtres au tableau.
  Widget _desktop(
    DateTime now,
    Map<String, String> classes,
    String Function(StudentRow) classesOf,
    List<(String, List<StudentRow>)> groups,
  ) {
    final shown = groups[_vue].$2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(desktopMargin, 20, desktopMargin, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (classes.length > 1)
            DesktopToolbar(
              children: [
                FilterMenu<String?>(
                  icon: Icons.groups_outlined,
                  value: _classId,
                  items: [
                    (null, 'Toutes les classes'),
                    for (final e in classes.entries) (e.key, e.value),
                  ],
                  onChanged: (v) => setState(() => _classId = v),
                ),
              ],
            ),
          Row(
            children: [
              for (final (i, (label, list)) in groups.indexed) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(
                  child: _Chiffre(
                    label: label,
                    value: list.length,
                    online: i == 1,
                    selected: i == _vue,
                    onTap: () => setState(() => _vue = i),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(48),
              child: Text(
                _vue == 1
                    ? 'Personne n\'a l\'application ouverte en ce moment.'
                    : 'Aucun élève dans ce groupe.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Maquette.grey),
              ),
            )
          else
            Flexible(
              child: StudentTable(
                students: shown,
                now: now,
                classOf: classesOf,
                scrollable: true,
              ),
            ),
          const SizedBox(height: 10),
          if (_error != null)
            const Text(
              'La dernière actualisation a échoué.',
              style: TextStyle(fontSize: 13, color: Color(0xFFB85200)),
            ),
          NoteConnexion(misAJour: _loadedAt),
        ],
      ),
    );
  }

  static String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// Nombre d'élèves d'un groupe ; un clic l'affiche dans le tableau.
class _Chiffre extends StatelessWidget {
  const _Chiffre({
    required this.label,
    required this.value,
    required this.online,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int value;
  final bool online;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: selected
            ? const BorderSide(color: Maquette.blue, width: 2)
            : desktopLine,
        borderRadius: BorderRadius.circular(14),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: selected ? maquetteTintText : Maquette.grey,
                  fontWeight: selected ? FontWeight.w600 : null,
                ),
              ),
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: online && value > 0
                      ? const Color(0xFF1B5E20)
                      : const Color(0xFF2B3345),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.count,
    required this.children,
    this.initiallyExpanded = false,
    this.empty,
  });

  final String title;
  final int count;
  final List<Widget> children;
  final bool initiallyExpanded;
  final String? empty;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      title: Text('$title ($count)'),
      initiallyExpanded: initiallyExpanded,
      tilePadding: EdgeInsets.zero,
      children: children.isEmpty && empty != null
          ? [Padding(padding: const EdgeInsets.all(8), child: Text(empty!))]
          : children,
    );
  }
}
