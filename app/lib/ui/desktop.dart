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

/// Arrondi des champs et des boutons sur ordinateur.
const desktopRadius = BorderRadius.all(Radius.circular(8));

const desktopLine = BorderSide(color: Color(0xFFD5DAEA));

/// Sur ordinateur, le bleu est porté par le menu de gauche : la barre de titre
/// devient blanche, avec un titre plus grand.
ThemeData desktopTheme(ThemeData base) {
  // Texte un peu plus petit et sans espace ajouté entre les lettres : les
  // réglages de Material sont pensés pour un téléphone tenu à la main.
  TextStyle t(TextStyle? s, double size, [FontWeight? w]) =>
      s!.copyWith(fontSize: size, letterSpacing: 0, fontWeight: w);
  final m = base.textTheme;
  final text = m.copyWith(
    titleLarge: t(m.titleLarge, 20, FontWeight.w600),
    titleMedium: t(m.titleMedium, 16, FontWeight.w600),
    titleSmall: t(m.titleSmall, 14.5, FontWeight.w600),
    bodyLarge: t(m.bodyLarge, 15),
    bodyMedium: t(m.bodyMedium, 14.5),
    bodySmall: t(m.bodySmall, 13),
    labelLarge: t(m.labelLarge, 14.5, FontWeight.w500),
    labelMedium: t(m.labelMedium, 13),
    labelSmall: t(m.labelSmall, 12),
  );
  const shape = RoundedRectangleBorder(borderRadius: desktopRadius);
  const line = BorderSide(color: Color(0xFFC9D0E0));
  OutlineInputBorder field(BorderSide side) =>
      OutlineInputBorder(borderRadius: desktopRadius, borderSide: side);
  return base.copyWith(
    textTheme: text,
    dividerColor: const Color(0xFFE6EAF3),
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
        fontSize: 22,
        letterSpacing: 0,
        fontWeight: FontWeight.bold,
      ),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: Maquette.blue,
      unselectedLabelColor: Maquette.grey,
      indicatorColor: Maquette.blue,
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      hintStyle: const TextStyle(color: Color(0xFF8A93A6)),
      helperStyle: const TextStyle(fontSize: 12.5, color: Maquette.grey),
      border: field(line),
      enabledBorder: field(line),
      focusedBorder: field(const BorderSide(color: Maquette.blue, width: 1.6)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: base.filledButtonTheme.style!.copyWith(
        shape: const WidgetStatePropertyAll(shape),
      ),
    ),
    outlinedButtonTheme: const OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(0, 42)),
        shape: WidgetStatePropertyAll(shape),
        side: WidgetStatePropertyAll(line),
        backgroundColor: WidgetStatePropertyAll(Colors.white),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      selectedIcon: const SizedBox.shrink(),
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const WidgetStatePropertyAll(shape),
        side: const WidgetStatePropertyAll(line),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? maquetteTint : Colors.white,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? maquetteTintText
              : const Color(0xFF3D4660),
        ),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      side: const BorderSide(color: Color(0xFF8A93A6), width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: Colors.white,
      side: line,
      shape: shape,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

/// Boutons du bas d'un éditeur : toute la largeur sur téléphone, à droite et de
/// taille normale sur ordinateur.
class BottomButtons extends StatelessWidget {
  const BottomButtons({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: isDesktop(context) ? 480 : double.infinity,
      ),
      child: child,
    ),
  );
}

/// Éditeur en plein écran : même barre de titre blanche que les autres pages
/// sur ordinateur, sans le menu de gauche.
class EditorFrame extends StatelessWidget {
  const EditorFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: isDesktop(context) ? desktopTheme(theme) : theme,
      child: child,
    );
  }
}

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
  const DesktopTable({
    super.key,
    required this.columns,
    required this.rows,
    this.actions,
    this.actionsWidth = 84,
    this.scrollable = false,
  });

  /// Titre et largeur relative de chaque colonne.
  final List<(String, int)> columns;
  final List<({List<Widget> cells, VoidCallback? onTap})> rows;

  /// Boutons au bout de chaque ligne : largeur fixe, sans titre.
  final List<Widget>? actions;
  final double actionsWidth;

  /// Les lignes défilent sous les titres, qui restent visibles. Le tableau doit
  /// alors être placé dans un [Flexible].
  final bool scrollable;

  Widget _line(List<Widget> cells, [Widget? action]) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
    child: Row(
      children: [
        for (final (i, c) in cells.indexed) ...[
          if (i > 0) const SizedBox(width: 16),
          Expanded(flex: columns[i].$2, child: c),
        ],
        if (actions != null)
          Container(
            width: actionsWidth,
            alignment: Alignment.centerRight,
            child: action,
          ),
      ],
    ),
  );

  Widget _row(int i) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(height: 1, color: Color(0xFFE6EAF3)),
      InkWell(
        onTap: rows[i].onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Align(
            heightFactor: 1,
            child: _line(rows[i].cells, actions?[i]),
          ),
        ),
      ),
    ],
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
      mainAxisSize: MainAxisSize.min,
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
            ]),
          ),
        ),
        if (scrollable)
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: rows.length,
              itemBuilder: (_, i) => _row(i),
            ),
          )
        else
          for (var i = 0; i < rows.length; i++) _row(i),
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

  const StatusTag.off(this.label, {super.key})
    : bg = const Color(0xFFE4E6EB),
      fg = const Color(0xFF4A4F5C);

  const StatusTag.neutral(this.label, {super.key})
    : bg = maquetteTint,
      fg = maquetteTintText;

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    widthFactor: 1,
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
      ),
      icon: Icon(icon, size: 20),
      label: Text(label),
      onPressed: onPressed,
    ),
  );
}
