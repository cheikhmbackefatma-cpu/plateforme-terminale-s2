import 'package:material_ui/material_ui.dart';

import 'maquette.dart';

/// Nom de l'application, tel qu'il est affiché à l'écran.
const appName = 'BacEnPoche';

/// Logo : le nom écrit sur trois lignes, « Bac / En / Poche », dans un carré
/// bleu arrondi. Même dessin que l'icône de l'application.
class LogoBacEnPoche extends StatelessWidget {
  const LogoBacEnPoche({super.key, this.size = 128, this.onBlue = false});

  final double size;

  /// Dans une barre de titre bleue : carré blanc, lettres bleues.
  final bool onBlue;

  @override
  Widget build(BuildContext context) {
    final fond = onBlue ? Colors.white : Maquette.blue;
    final lettres = onBlue ? Maquette.blue : Colors.white;
    return Semantics(
      label: appName,
      image: true,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.1),
        decoration: BoxDecoration(
          color: fond,
          borderRadius: BorderRadius.circular(size * 0.22),
        ),
        child: FittedBox(
          child: Text(
            'Bac\nEn\nPoche',
            textAlign: TextAlign.center,
            // Logo : taille fixe, quel que soit le réglage du téléphone.
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: lettres,
              fontSize: 40,
              height: 1,
              letterSpacing: 0,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}
