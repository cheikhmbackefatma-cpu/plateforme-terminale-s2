import 'package:material_ui/material_ui.dart';

/// Couleurs de la maquette « renvoi et relecture »
/// (maquettes/renvoi-et-relecture.png), relevées au pixel près.
abstract final class Maquette {
  /// Bleu des barres de titre et des boutons.
  static const blue = Color(0xFF3557A7);

  /// Ligne sélectionnée (menu ouvert sur une copie).
  static const blueTint = Color(0xFFEEF2FF);

  /// Bandeau d'avertissement : fond crème, liseré orange.
  static const orangeBg = Color(0xFFFFF3E0);
  static const orange = Color(0xFFEF6C00);

  /// Réponse donnée / bandeau « en ligne ».
  static const greenBg = Color(0xFFEEF7EE);
  static const onlineBg = Color(0xFFE8F5E9);

  /// Réponse manquante, bouton « Rendre définitivement ».
  static const redBg = Color(0xFFFDECEA);
  static const red = Color(0xFFC62828);

  /// Carte neutre (devoir terminé).
  static const greyBg = Color(0xFFF2F4F8);

  /// Texte secondaire.
  static const grey = Color(0xFF666666);
}

/// Encadré arrondi, avec un liseré coloré à gauche s'il est fourni
/// (bandeaux orange de la maquette).
class NoticeBox extends StatelessWidget {
  const NoticeBox({
    super.key,
    required this.child,
    this.color = Maquette.orangeBg,
    this.accent,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 12),
    this.margin = EdgeInsets.zero,
  });

  final Widget child;
  final Color color;
  final Color? accent;
  final EdgeInsets padding;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Container(
        decoration: accent == null
            ? null
            : BoxDecoration(
                border: Border(left: BorderSide(color: accent!, width: 4)),
              ),
        padding: padding,
        child: child,
      ),
    );
  }
}

/// Bouton pleine largeur, arrondi, de la maquette.
ButtonStyle maquetteButton(Color bg) => FilledButton.styleFrom(
  backgroundColor: bg,
  foregroundColor: Colors.white,
  minimumSize: const Size.fromHeight(46),
  shape: const StadiumBorder(),
);

/// Libellé gras des boutons de la maquette.
Text boldLabel(String text, {double size = 16}) => Text(
  text,
  style: TextStyle(fontSize: size, fontWeight: FontWeight.bold),
);
