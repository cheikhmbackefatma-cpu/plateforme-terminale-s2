import 'package:material_ui/material_ui.dart';

/// Nom de l'application, tel qu'il est affiché à l'écran.
const appName = 'BacEnPoche';

/// Logo choisi : un B et une courbe de fonction sur fond bleu nuit. Même
/// dessin que l'icône de l'application.
class LogoBacEnPoche extends StatelessWidget {
  const LogoBacEnPoche({super.key, this.size = 128});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/marque/logo.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    semanticLabel: appName,
  );
}

/// Logo suivi du nom sur trois lignes, « Bac / En / Poche ».
class MarqueBacEnPoche extends StatelessWidget {
  const MarqueBacEnPoche({super.key});

  static const _nuit = Color(0xFF1B2A4E);
  static const _orange = Color(0xFFEA8318);

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      LogoBacEnPoche(size: 120),
      SizedBox(width: 18),
      ExcludeSemantics(
        child: Text.rich(
          TextSpan(
            text: 'Bac\n',
            children: [
              TextSpan(text: 'En\n', style: TextStyle(color: _orange)),
              TextSpan(text: 'Poche'),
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
            color: _nuit,
          ),
        ),
      ),
    ],
  );
}
