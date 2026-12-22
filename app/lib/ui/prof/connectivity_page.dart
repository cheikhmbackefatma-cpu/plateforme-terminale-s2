import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/class_repository.dart';
import '../../data/models.dart';
import '../../domain/connexion.dart';
import '../desktop.dart';
import 'connexion_eleve.dart';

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

    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(isDesktop(context) ? desktopMargin : 16),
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
            children: [for (final s in online) tile(s)],
          ),
          _Section(
            title: 'Venus aujourd\'hui',
            count: today.length,
            initiallyExpanded: true,
            children: [for (final s in today) tile(s)],
          ),
          _Section(
            title: 'Jamais connectés',
            count: never.length,
            children: [for (final s in never) tile(s)],
          ),
          _Section(
            title: 'Venus avant aujourd\'hui',
            count: older.length,
            children: [for (final s in older) tile(s)],
          ),
        ],
      ),
    );
  }

  static String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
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
      children: isDesktop(context) && children.isNotEmpty
          ? [CardGrid(minWidth: 400, sameHeight: false, children: children)]
          : children.isEmpty && empty != null
          ? [Padding(padding: const EdgeInsets.all(8), child: Text(empty!))]
          : children,
    );
  }
}
