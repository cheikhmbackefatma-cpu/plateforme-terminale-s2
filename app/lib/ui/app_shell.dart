import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop.dart';
import 'widgets/maquette.dart';
import 'widgets/marque.dart';

typedef ShellTab = ({String route, IconData icon, String label});

/// Ce que le menu affiche : les onglets, et sur ordinateur les raccourcis
/// supplémentaires, le nom de la personne et la déconnexion.
class AppMenu {
  const AppMenu({
    required this.tabs,
    this.shortcuts = const [],
    required this.role,
    required this.userName,
    required this.onSignOut,
  });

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

const profTabs = <ShellTab>[
  (route: '/prof', icon: Icons.home, label: 'Accueil'),
  (route: '/prof/evaluations', icon: Icons.assignment, label: 'Évaluations'),
  (route: '/prof/exercices', icon: Icons.library_books, label: 'Exercices'),
  (route: '/prof/bacsen', icon: Icons.school, label: 'BacSen'),
  (route: '/prof/suivi', icon: Icons.insights, label: 'Suivi'),
];

const eleveTabs = <ShellTab>[
  (route: '/eleve', icon: Icons.home, label: 'Accueil'),
  (route: '/eleve/bacsen', icon: Icons.school, label: 'BacSen'),
  (
    route: '/eleve/entrainement',
    icon: Icons.fitness_center,
    label: 'Entraînement',
  ),
  (route: '/eleve/suivi', icon: Icons.insights, label: 'Mon suivi'),
  (route: '/eleve/profil', icon: Icons.account_circle, label: 'Profil'),
];

/// Onglet correspondant à une adresse ; l'accueil (premier) par défaut.
int tabIndexFor(String location, List<ShellTab> tabs) {
  for (var i = 1; i < tabs.length; i++) {
    final r = tabs[i].route;
    if (location == r || location.startsWith('$r/')) return i;
  }
  return 0;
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
  Widget build(BuildContext context) {
    final shortcut = menu.shortcuts.indexWhere((t) => t.route == location);
    final tab = shortcut >= 0 ? -1 : tabIndexFor(location, menu.tabs);
    const discreet = TextStyle(color: Colors.white70, fontSize: 13);
    return Material(
      color: Maquette.blue,
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: 244,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 20, 12, 22),
                child: Row(
                  children: [
                    LogoBacEnPoche(size: 48, onBlue: true),
                    SizedBox(width: 12),
                    Expanded(
                      child: ExcludeSemantics(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: NomBacEnPoche(size: 22),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final (i, t) in menu.tabs.indexed)
                      _SideItem(tab: t, selected: i == tab),
                    if (menu.shortcuts.isNotEmpty)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(14, 20, 0, 6),
                        child: Text('Mes élèves', style: discreet),
                      ),
                    for (final (i, t) in menu.shortcuts.indexed)
                      _SideItem(tab: t, selected: i == shortcut),
                  ],
                ),
              ),
              const Divider(height: 1, color: Colors.white24),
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
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Se déconnecter',
                      color: Colors.white,
                      icon: const Icon(Icons.logout),
                      onPressed: () => menu.onSignOut(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({required this.tab, required this.selected});

  final ShellTab tab;
  final bool selected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: ListTile(
      dense: true,
      selected: selected,
      selectedTileColor: Colors.white,
      selectedColor: Maquette.blue,
      iconColor: Colors.white,
      textColor: Colors.white,
      hoverColor: Colors.white12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
    ),
  );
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
    final tabs = menu.tabs;
    final index = tabIndexFor(location, tabs);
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
