import 'package:material_ui/material_ui.dart';

import 'desktop.dart';
import 'widgets/maquette.dart';

/// Thème lisible sur petit écran, contrastes suffisants (cahier des charges).
/// Couleurs reprises de la maquette : barre de titre bleue, texte blanc.
ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Maquette.blue)
      .copyWith(primary: Maquette.blue, onPrimary: Colors.white);
  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    pageTransitionsTheme: const AppPageTransitions(),
    visualDensity: VisualDensity.standard,
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
    ),
  );
  return base.copyWith(
    // Onglets placés dans la barre bleue : texte blanc.
    tabBarTheme: const TabBarThemeData(
      labelColor: Colors.white,
      unselectedLabelColor: Colors.white70,
      indicatorColor: Colors.white,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Maquette.blue,
      foregroundColor: Colors.white,
      titleTextStyle: base.textTheme.titleLarge!.copyWith(
        color: Colors.white,
        fontSize: 21,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
