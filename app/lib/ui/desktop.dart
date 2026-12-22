import 'package:material_ui/material_ui.dart';

import 'widgets/maquette.dart';

/// Présentation « ordinateur » : grande fenêtre (site ou application Windows).
/// En dessous, c'est la présentation « téléphone », avec le menu du bas. La
/// hauteur compte aussi : un téléphone couché reste un téléphone.
bool isDesktop(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width >= 1000 && size.height >= 500;
}

/// Largeur utile maximale d'un écran d'ordinateur.
const desktopWidth = 1600.0;

/// Marge de chaque côté du contenu, alignée sur le titre de la page.
const desktopMargin = 28.0;

const desktopLine = BorderSide(color: Color(0xFFD5DAEA));

/// Sur ordinateur, le bleu est porté par le menu de gauche : la barre de titre
/// devient blanche, avec un titre plus grand.
ThemeData desktopTheme(ThemeData base) => base.copyWith(
  appBarTheme: AppBarTheme(
    backgroundColor: Colors.white,
    foregroundColor: maquetteTintText,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    titleSpacing: desktopMargin,
    actionsPadding: const EdgeInsets.only(right: desktopMargin - 8),
    shape: const Border(bottom: desktopLine),
    titleTextStyle: base.appBarTheme.titleTextStyle!.copyWith(
      color: maquetteTintText,
      fontSize: 24,
      fontWeight: FontWeight.bold,
    ),
  ),
  tabBarTheme: const TabBarThemeData(
    labelColor: Maquette.blue,
    unselectedLabelColor: Maquette.grey,
    indicatorColor: Maquette.blue,
  ),
);

/// Sur ordinateur, on change d'écran sans animation : le menu de gauche reste
/// en place. Sur téléphone, les animations habituelles sont gardées.
class AppPageTransitions extends PageTransitionsTheme {
  const AppPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => isDesktop(context)
      ? child
      : super.buildTransitions(
          route,
          context,
          animation,
          secondaryAnimation,
          child,
        );
}

/// Deux colonnes, la première un peu plus large.
class TwoColumns extends StatelessWidget {
  const TwoColumns({
    super.key,
    required this.left,
    required this.right,
    this.leftFlex = 6,
    this.rightFlex = 5,
  });

  final List<Widget> left;
  final List<Widget> right;
  final int leftFlex;
  final int rightFlex;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        flex: leftFlex,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: left,
        ),
      ),
      const SizedBox(width: 32),
      Expanded(
        flex: rightFlex,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: right,
        ),
      ),
    ],
  );
}

/// Cartes côte à côte, autant que la largeur le permet, de même hauteur sur
/// une rangée ([sameHeight]), ou lignes de liste alignées en haut.
class CardGrid extends StatelessWidget {
  const CardGrid({
    super.key,
    required this.children,
    this.minWidth = 320,
    this.sameHeight = true,
  });

  final List<Widget> children;
  final double minWidth;
  final bool sameHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 14.0;
      final n = ((box.maxWidth + gap) / (minWidth + gap)).floor().clamp(1, 4);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i += n)
            if (sameHeight)
              IntrinsicHeight(child: _row(i, n, gap))
            else
              _row(i, n, gap),
        ],
      );
    },
  );

  Widget _row(int start, int n, double gap) => Row(
    crossAxisAlignment: sameHeight
        ? CrossAxisAlignment.stretch
        : CrossAxisAlignment.start,
    children: [
      for (var j = start; j < start + n; j++) ...[
        if (j > start) SizedBox(width: gap),
        Expanded(
          child: j < children.length ? children[j] : const SizedBox.shrink(),
        ),
      ],
    ],
  );
}

/// Tableau d'ordinateur : une ligne par élément, des colonnes alignées.
class DesktopTable extends StatelessWidget {
  const DesktopTable({super.key, required this.columns, required this.rows});

  /// Titre et largeur relative de chaque colonne. Les boutons d'action, en
  /// dernière cellule, ont une largeur fixe et pas de titre.
  final List<(String, int)> columns;
  final List<({List<Widget> cells, VoidCallback onTap})> rows;

  Widget _line(List<Widget> cells) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
    child: Row(
      children: [
        for (final (i, c) in cells.indexed) ...[
          if (i > 0) const SizedBox(width: 16),
          i < columns.length
              ? Expanded(flex: columns[i].$2, child: c)
              : SizedBox(width: 100, child: c),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      side: desktopLine,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: Maquette.greyBg,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 42),
            child: _line([
              for (final (label, _) in columns)
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Maquette.grey,
                  ),
                ),
              const SizedBox.shrink(),
            ]),
          ),
        ),
        for (final r in rows) ...[
          const Divider(height: 1),
          InkWell(
            onTap: r.onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: Align(child: _line(r.cells)),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Pastille d'état (« Ouverte », « Brouillon »…).
class StatusTag extends StatelessWidget {
  const StatusTag(this.label, {super.key, required this.bg, required this.fg});

  const StatusTag.ok(this.label, {super.key})
    : bg = const Color(0xFFCDEBCF),
      fg = const Color(0xFF1B5E20);

  const StatusTag.todo(this.label, {super.key})
    : bg = const Color(0xFFFCE3B6),
      fg = const Color(0xFF7A3D00);

  const StatusTag.neutral(this.label, {super.key})
    : bg = maquetteTint,
      fg = maquetteTintText;

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: fg,
        ),
      ),
    ),
  );
}

/// Bouton principal d'un écran d'ordinateur, dans la barre de titre (à la
/// place du bouton flottant du téléphone).
class HeaderButton extends StatelessWidget {
  const HeaderButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 12, right: 8),
    child: FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: const StadiumBorder(),
      ),
      icon: Icon(icon, size: 20),
      label: Text(label),
      onPressed: onPressed,
    ),
  );
}
