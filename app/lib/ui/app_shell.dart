import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../data/local/local_store.dart';
import '../domain/bac_paper.dart' show bacsenArea;
import '../domain/dev_paper.dart' show devsenArea;
import 'desktop.dart';
import 'widgets/maquette.dart';
import 'widgets/marque.dart';

typedef ShellTab = ({String route, IconData icon, String label});

/// Menu de gauche ouvert (icônes et noms) ou réduit (icônes seules). Le choix
/// est gardé sur l'appareil.
class MenuOpen extends ValueNotifier<bool> {
  MenuOpen(this._store) : super(true) {
    _restore();
  }

  static const _key = 'menu_ouvert';
  final LocalStore _store;
  bool _touched = false;

  Future<void> _restore() async {
    try {
      final saved = await _store.read(_key);
      if (!_touched && saved != null) value = saved == 'true';
    } catch (_) {
      // Réglage de confort : sans lui, le menu reste ouvert.
    }
  }

  Future<void> toggle() async {
    _touched = true;
    value = !value;
    try {
      await _store.write(_key, '$value');
    } catch (_) {
      // Le choix vaut alors jusqu'à la fermeture de l'application.
    }
  }
}

/// Ce que le menu affiche : les onglets, et sur ordinateur les raccourcis
/// supplémentaires, le nom de la personne et la déconnexion.
class AppMenu {
  const AppMenu({
    required this.tabs,
    this.shortcuts = const [],
    required this.role,
    required this.userName,
    required this.onSignOut,
    required this.open,
  });

  final MenuOpen open;
  final List<ShellTab> tabs;
  final List<ShellTab> shortcuts;
  final String role;
  final String Function() userName;
  final void Function(BuildContext context) onSignOut;
}

/// Raccourcis du menu de gauche (ordinateur) : la place ne manque pas.
const profShortcuts = <ShellTab>[
  (route: '/prof/eleves', icon: Icons.groups, label: 'Tous les élèves'),
  (route: '/prof/connectivite', icon: Icons.wifi, label: 'Connectivité'),
];

final profTabs = <ShellTab>[
  (route: '/prof', icon: Icons.home, label: 'Accueil'),
  (route: '/prof/evaluations', icon: Icons.assignment, label: 'Évaluations'),
  (route: '/prof/exercices', icon: Icons.library_books, label: 'Exercices'),
  (route: '/prof/bacsen', icon: Icons.school, label: bacsenArea.name),
  (route: '/prof/devsen', icon: Icons.history_edu, label: devsenArea.name),
  (route: '/prof/suivi', icon: Icons.insights, label: 'Suivi'),
];

final eleveTabs = <ShellTab>[
  (route: '/eleve', icon: Icons.home, label: 'Accueil'),
  (route: '/eleve/bacsen', icon: Icons.school, label: bacsenArea.name),
  (route: '/eleve/devsen', icon: Icons.history_edu, label: devsenArea.name),
  (
    route: '/eleve/entrainement',
    icon: Icons.fitness_center,
    label: 'Entraînement',
  ),
  (route: '/eleve/suivi', icon: Icons.insights, label: 'Mon suivi'),
  (route: '/eleve/profil', icon: Icons.account_circle, label: 'Profil'),
];

/// Le menu du bas (téléphone) n'a de place que pour cinq onglets : DevSen
/// s'y ouvre depuis l'onglet BacSen.
const phoneParentTab = {
  '/prof/devsen': '/prof/bacsen',
  '/eleve/devsen': '/eleve/bacsen',
};

List<ShellTab> phoneTabs(List<ShellTab> tabs) => [
  for (final t in tabs)
    if (!phoneParentTab.containsKey(t.route)) t,
];

/// Onglet correspondant à une adresse ; l'accueil (premier) par défaut.
int tabIndexFor(String location, List<ShellTab> tabs) {
  for (var i = 1; i < tabs.length; i++) {
    final r = tabs[i].route;
    if (location == r || location.startsWith('$r/')) return i;
  }
  return 0;
}

/// Onglet du téléphone : une page sans onglet à elle garde celui qui l'ouvre.
int phoneTabIndexFor(String location, List<ShellTab> phoneTabs) {
  for (final e in phoneParentTab.entries) {
    if (location == e.key || location.startsWith('${e.key}/')) {
      return tabIndexFor(e.value, phoneTabs);
    }
  }
  return tabIndexFor(location, phoneTabs);
}

/// Menu bleu à gauche sur ordinateur ; rien sur téléphone. La page garde sa
/// place dans l'arbre : agrandir ou réduire la fenêtre ne perd rien.
class DesktopFrame extends StatelessWidget {
  const DesktopFrame({
    super.key,
    required this.menu,
    required this.location,
    required this.child,
  });

  final AppMenu menu;
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (desktop) _SideMenu(menu: menu, location: location),
        Expanded(
          key: const ValueKey('page'),
          child: Theme(
            data: desktop ? desktopTheme(theme) : theme,
            child: child,
          ),
        ),
      ],
    );
  }
}

class _SideMenu extends StatelessWidget {
  const _SideMenu({required this.menu, required this.location});

  final AppMenu menu;
  final String location;

  @override
  Widget build(BuildContext context) => Material(
    color: Maquette.blue,
    child: SafeArea(
      right: false,
      child: ValueListenableBuilder(
        valueListenable: menu.open,
        builder: (context, open, _) =>
            SizedBox(width: open ? 244 : 76, child: _content(context, open)),
      ),
    ),
  );

  Widget _content(BuildContext context, bool open) {
    final shortcut = menu.shortcuts.indexWhere((t) => t.route == location);
    final tab = shortcut >= 0 ? -1 : tabIndexFor(location, menu.tabs);
    const discreet = TextStyle(color: Colors.white70, fontSize: 13);
    const logo = LogoBacEnPoche(size: 44, onBlue: true);
    final toggle = IconButton(
      tooltip: open ? 'Réduire le menu' : 'Ouvrir le menu',
      color: Colors.white,
      icon: Icon(open ? Icons.menu_open : Icons.menu),
      onPressed: menu.open.toggle,
    );
    final logout = IconButton(
      tooltip: 'Se déconnecter',
      color: Colors.white,
      icon: const Icon(Icons.logout),
      onPressed: () => menu.onSignOut(context),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 8, 22),
            child: Row(
              children: [
                logo,
                const SizedBox(width: 10),
                const Expanded(
                  child: ExcludeSemantics(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: NomBacEnPoche(size: 22),
                    ),
                  ),
                ),
                toggle,
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 20, 0, 10),
            child: Column(children: [logo, const SizedBox(height: 8), toggle]),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final (i, t) in menu.tabs.indexed)
                _SideItem(tab: t, selected: i == tab, open: open),
              if (menu.shortcuts.isNotEmpty)
                open
                    ? const Padding(
                        padding: EdgeInsets.fromLTRB(14, 20, 0, 6),
                        child: Text('Mes élèves', style: discreet),
                      )
                    : const Divider(height: 24, color: Colors.white24),
              for (final (i, t) in menu.shortcuts.indexed)
                _SideItem(tab: t, selected: i == shortcut, open: open),
            ],
          ),
        ),
        const Divider(height: 1, color: Colors.white24),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        menu.userName(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(menu.role, style: discreet),
                      if (AppConfig.version.isNotEmpty)
                        const Text(
                          'Version ${AppConfig.version}',
                          style: discreet,
                        ),
                    ],
                  ),
                ),
                logout,
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: logout,
          ),
      ],
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.tab,
    required this.selected,
    required this.open,
  });

  final ShellTab tab;
  final bool selected;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: open
          ? ListTile(
              dense: true,
              selected: selected,
              selectedTileColor: Colors.white,
              selectedColor: Maquette.blue,
              iconColor: Colors.white,
              textColor: Colors.white,
              hoverColor: Colors.white12,
              shape: shape,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
              horizontalTitleGap: 12,
              leading: Icon(tab.icon),
              title: Text(
                tab.label,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                ),
              ),
              onTap: () => context.go(tab.route),
            )
          // Menu réduit : l'icône seule, son nom au passage de la souris.
          : Semantics(
              selected: selected,
              child: IconButton(
                tooltip: tab.label,
                style: IconButton.styleFrom(
                  fixedSize: const Size(52, 48),
                  shape: shape,
                  backgroundColor: selected ? Colors.white : null,
                  foregroundColor: selected ? Maquette.blue : Colors.white,
                ),
                icon: Icon(tab.icon),
                onPressed: () => context.go(tab.route),
              ),
            ),
    );
  }
}

/// Écran avec le menu : en bas sur téléphone (maquette), à gauche sur
/// ordinateur. Chaque onglet est rechargé quand
/// on y revient : ce qui est affiché est toujours à jour.
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.menu,
    required this.location,
    required this.child,
  });

  final AppMenu menu;
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tabs = phoneTabs(menu.tabs);
    final index = phoneTabIndexFor(location, tabs);
    // Bouton « retour » d'Android : d'un onglet, on revient à l'accueil.
    return PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(tabs.first.route);
      },
      child: Scaffold(
        body: DesktopFrame(menu: menu, location: location, child: child),
        bottomNavigationBar: isDesktop(context)
            ? null
            : MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.1,
                child: NavigationBarTheme(
                  data: NavigationBarThemeData(
                    backgroundColor: Maquette.greyBg,
                    indicatorColor: maquetteTint,
                    height: 68,
                    iconTheme: WidgetStateProperty.resolveWith(
                      (s) => IconThemeData(
                        color: s.contains(WidgetState.selected)
                            ? Maquette.blue
                            : Maquette.grey,
                      ),
                    ),
                    labelTextStyle: WidgetStateProperty.resolveWith(
                      (s) => TextStyle(
                        fontSize: 11.5,
                        fontWeight: s.contains(WidgetState.selected)
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: s.contains(WidgetState.selected)
                            ? Maquette.blue
                            : Maquette.grey,
                      ),
                    ),
                  ),
                  child: NavigationBar(
                    selectedIndex: index,
                    onDestinationSelected: (i) => context.go(tabs[i].route),
                    destinations: [
                      for (final t in tabs)
                        NavigationDestination(
                          icon: Icon(t.icon),
                          label: t.label,
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
