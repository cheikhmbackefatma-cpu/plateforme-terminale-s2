import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../desktop.dart';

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

/// Bleu clair des boutons secondaires et de l'onglet choisi.
const maquetteTint = Color(0xFFDCE4F9);
const maquetteTintText = Color(0xFF24407F);

/// Note sur 20 toujours avec deux décimales : « 10,50 ».
String note2(double n) => n.toStringAsFixed(2).replaceAll('.', ',');

/// Petit bouton arrondi des cartes (« Corriger », « Reprendre »…).
class PillButton extends StatelessWidget {
  const PillButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.tonal = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool tonal;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: tonal ? maquetteTint : Maquette.blue,
      foregroundColor: tonal ? maquetteTintText : Colors.white,
      minimumSize: const Size(0, 42),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      shape: const StadiumBorder(),
    ),
    onPressed: onPressed,
    child: Text(label, textAlign: TextAlign.center),
  );
}

/// Titre d'une partie de l'écran, avec des liens à droite.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.links = const []});

  final String title;
  final List<({String label, VoidCallback onTap})> links;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(2, 10, 0, 4),
    constraints: const BoxConstraints(minHeight: 54),
    alignment: Alignment.centerLeft,
    // Écran étroit : les liens passent à la ligne au lieu de déborder.
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          if (links.isNotEmpty)
            Wrap(
              children: [
                for (final l in links)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: l.onTap,
                    child: Text(l.label),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

/// Carte de la maquette : icône, titre, détail, puis bouton ou chevron.
class InfoCard extends StatelessWidget {
  const InfoCard({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.subtitle,
    this.below,
    this.action,
    this.onTap,
    this.color = Maquette.greyBg,
    this.accent,
    this.iconColor = Maquette.blue,
  });

  final IconData? icon;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? below;
  final Widget? action;
  final VoidCallback? onTap;
  final Color color;
  final Color? accent;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final lead =
        leading ??
        (icon == null ? null : Icon(icon, size: 26, color: iconColor));
    final card = NoticeBox(
      // Couleur portée par le Material : l'effet au toucher reste visible.
      color: Colors.transparent,
      accent: accent,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          if (lead != null) ...[lead, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Maquette.grey,
                      ),
                    ),
                  ),
                ?below,
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: 10), action!],
          if (action == null && onTap != null)
            Icon(Icons.chevron_right, color: iconColor),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? card : InkWell(onTap: onTap, child: card),
      ),
    );
  }
}

/// Chiffre clé : libellé discret, valeur en grand.
class FigureTile extends StatelessWidget {
  const FigureTile({
    super.key,
    required this.label,
    required this.value,
    this.suffix = '',
    this.centered = false,
  });

  final String label;
  final String value;
  final String suffix;
  final bool centered;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: centered ? 6 : 14, vertical: 10),
    decoration: BoxDecoration(
      color: isDesktop(context) ? Colors.white : Maquette.greyBg,
      border: isDesktop(context)
          ? const Border.fromBorderSide(desktopLine)
          : null,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Maquette.grey),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(
              text: value,
              style: TextStyle(
                fontSize: centered ? 21 : 26,
                fontWeight: FontWeight.bold,
              ),
              children: [
                if (suffix.isNotEmpty)
                  TextSpan(
                    text: ' $suffix',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.normal,
                      color: Maquette.grey,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Rangée de cases de même largeur.
class EvenRow extends StatelessWidget {
  const EvenRow({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, c) in children.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: c),
          ],
        ],
      ),
    ),
  );
}

/// Colonne d'écran : marges, largeur limitée sur ordinateur, tirer pour
/// actualiser.
class MaquettePage extends StatelessWidget {
  const MaquettePage({
    super.key,
    required this.children,
    this.onRefresh,
    this.wide = false,
  });

  /// Écran d'ordinateur en colonnes : toute la largeur, au lieu d'une seule
  /// colonne centrée.
  final bool wide;

  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = LayoutBuilder(
      builder: (context, box) {
        final side = wide
            ? math.max(desktopMargin, (box.maxWidth - desktopWidth) / 2)
            : box.maxWidth > 792
            ? (box.maxWidth - 760) / 2
            : 16.0;
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(side, wide ? 24 : 14, side, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        );
      },
    );
    return onRefresh == null
        ? list
        : RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// Titre de barre avec une deuxième ligne plus petite.
class TwoLineTitle extends StatelessWidget {
  const TwoLineTitle(this.title, this.subtitle, {super.key});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title),
      if (subtitle.isNotEmpty)
        Text(
          subtitle,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.normal),
        ),
    ],
  );
}
