import 'package:material_ui/material_ui.dart';

import 'maquette.dart';

/// Nom de l'application, tel qu'il est affiché à l'écran.
const appName = 'BacEnPoche';

/// Logo choisi : un B et une courbe de fonction dans un cercle, aux couleurs de
/// l'application ([Maquette]). Même dessin que l'icône.
class LogoBacEnPoche extends StatelessWidget {
  const LogoBacEnPoche({super.key, this.size = 128, this.onBlue = false});

  final double size;

  /// Dans une barre de titre bleue : cercle blanc, B bleu.
  final bool onBlue;

  @override
  Widget build(BuildContext context) => Image.asset(
    onBlue ? 'assets/marque/logo_blanc.png' : 'assets/marque/logo.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    semanticLabel: appName,
  );
}

/// Logo suivi du nom sur trois lignes, « Bac / En / Poche ».
class MarqueBacEnPoche extends StatelessWidget {
  const MarqueBacEnPoche({super.key, this.onBlue = false});

  final bool onBlue;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      LogoBacEnPoche(size: 120, onBlue: onBlue),
      const SizedBox(width: 18),
      ExcludeSemantics(
        child: Text.rich(
          TextSpan(
            text: 'Bac\n',
            children: [
              TextSpan(
                text: 'En\n',
                style: TextStyle(
                  color: onBlue ? Colors.white : Maquette.orange,
                ),
              ),
              const TextSpan(text: 'Poche'),
            ],
          ),
          // Logo : taille fixe, quel que soit le réglage du téléphone.
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontFamily: 'BacEnPoche',
            fontWeight: FontWeight.w700,
            fontSize: 42,
            height: 0.96,
            letterSpacing: -0.8,
            color: onBlue ? Colors.white : Maquette.blue,
          ),
        ),
      ),
    ],
  );
}

/// Nom sur une ligne, en blanc, pour le menu bleu de l'ordinateur.
class NomBacEnPoche extends StatelessWidget {
  const NomBacEnPoche({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Text(
    appName,
    textScaler: TextScaler.noScaling,
    style: TextStyle(
      fontFamily: 'BacEnPoche',
      fontWeight: FontWeight.w700,
      fontSize: size,
      letterSpacing: -0.3,
      color: Colors.white,
    ),
  );
}
