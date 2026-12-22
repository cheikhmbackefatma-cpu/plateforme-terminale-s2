import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/maquette.dart';

typedef ShellTab = ({String route, IconData icon, String label});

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

/// Écran avec le menu du bas de la maquette. Chaque onglet est rechargé quand
/// on y revient : ce qui est affiché est toujours à jour.
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.tabs,
    required this.location,
    required this.child,
  });

  final List<ShellTab> tabs;
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final index = tabIndexFor(location, tabs);
    // Bouton « retour » d'Android : d'un onglet, on revient à l'accueil.
    return PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(tabs.first.route);
      },
      child: Scaffold(
        body: child,
        bottomNavigationBar: MediaQuery.withClampedTextScaling(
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
                  NavigationDestination(icon: Icon(t.icon), label: t.label),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
