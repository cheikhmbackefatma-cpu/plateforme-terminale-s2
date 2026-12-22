import 'package:material_ui/material_ui.dart';

import 'desktop.dart';
import 'suivi/note_style.dart';
import 'widgets/maquette.dart';

/// Outils communs aux pages de gestion sur ordinateur : même hauteur, mêmes
/// bords, même texte pour la recherche, les filtres et les boutons.
const _height = 42.0;
const _text = TextStyle(fontSize: 14.5, color: Color(0xFF2B3345));

/// « 1 question », « 10 questions ».
String compte(int n, String mot) => '$n $mot${n > 1 ? 's' : ''}';

/// Nom affiché proprement : « adama  Bah » → « Adama Bah ». La donnée
/// enregistrée n'est pas modifiée.
String nomPropre(String nom) => nom
    .trim()
    .split(RegExp(r'\s+'))
    .map(
      (m) => m.isEmpty
          ? m
          : m.characters.first.toUpperCase() + m.characters.skip(1).toString(),
    )
    .join(' ');

/// Rangée d'outils au-dessus d'un tableau ; [trailing] est poussé à droite.
class DesktopToolbar extends StatelessWidget {
  const DesktopToolbar({super.key, required this.children, this.trailing});

  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Wrap(spacing: 12, runSpacing: 10, children: children)),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    ),
  );
}

class SearchBox extends StatelessWidget {
  const SearchBox({super.key, required this.hint, required this.onChanged});

  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(BorderSide side) =>
        OutlineInputBorder(borderRadius: desktopRadius, borderSide: side);
    return SizedBox(
      width: 280,
      height: _height,
      child: TextField(
        style: _text,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: _text.copyWith(color: Maquette.grey),
          prefixIcon: const Icon(Icons.search, size: 20),
          filled: true,
          fillColor: Colors.white,
          contentPadding: EdgeInsets.zero,
          enabledBorder: border(desktopLine),
          focusedBorder: border(
            const BorderSide(color: Maquette.blue, width: 1.5),
          ),
        ),
      ),
    );
  }
}

/// Liste déroulante de la rangée d'outils.
class FilterMenu<T> extends StatelessWidget {
  const FilterMenu({
    super.key,
    required this.icon,
    required this.value,
    required this.items,
    required this.onChanged,
    this.width = 230,
  });

  final IconData icon;
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  final double width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: _height,
    padding: const EdgeInsets.only(left: 12, right: 6),
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: desktopRadius,
      border: Border.fromBorderSide(desktopLine),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: Maquette.blue),
        const SizedBox(width: 10),
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              isExpanded: true,
              isDense: true,
              borderRadius: desktopRadius,
              icon: const Icon(Icons.expand_more, color: Maquette.grey),
              style: DefaultTextStyle.of(context).style.merge(_text),
              items: [
                for (final (v, label) in items)
                  DropdownMenuItem(
                    value: v,
                    child: Text(label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => onChanged(v as T),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Vues d'une même liste, avec leur nombre : « Publiés 8 ».
class FilterTabs<T> extends StatelessWidget {
  const FilterTabs({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final List<(T, String, int)> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final (v, label, n) in items)
        Semantics(
          button: true,
          selected: v == value,
          child: Material(
            color: v == value ? maquetteTint : Colors.transparent,
            borderRadius: desktopRadius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onChanged(v),
              child: Container(
                height: _height,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: _text.copyWith(
                        color: v == value ? maquetteTintText : Maquette.grey,
                        fontWeight: v == value
                            ? FontWeight.bold
                            : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$n',
                      style: TextStyle(
                        fontSize: 13,
                        color: v == value ? maquetteTintText : Maquette.grey,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class ToolbarButton extends StatelessWidget {
  const ToolbarButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, _height),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      backgroundColor: Colors.white,
      foregroundColor: maquetteTintText,
      side: desktopLine,
      shape: const RoundedRectangleBorder(borderRadius: desktopRadius),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: Icon(icon, size: 18, color: Maquette.blue),
    label: Text(label),
    onPressed: onPressed,
  );
}

/// Cadre blanc d'une partie de page.
class DesktopPanel extends StatelessWidget {
  const DesktopPanel({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: const RoundedRectangleBorder(
      side: desktopLine,
      borderRadius: BorderRadius.all(Radius.circular(14)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// Rond avec les initiales, ou une icône, en tête de ligne.
class RowBadge extends StatelessWidget {
  const RowBadge({super.key, this.text, this.icon, this.round = true});

  final String? text;
  final IconData? icon;
  final bool round;

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: maquetteTint,
      borderRadius: BorderRadius.circular(round ? 18 : 9),
    ),
    child: icon != null
        ? Icon(icon, size: 20, color: maquetteTintText)
        : Text(
            text ?? '',
            textScaler: TextScaler.noScaling,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: maquetteTintText,
            ),
          ),
  );
}

/// Titre d'un [DesktopPanel], avec un texte discret à droite.
class PanelTitle extends StatelessWidget {
  const PanelTitle(this.title, {super.key, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(width: 12),
        if (trailing != null)
          Expanded(
            child: Text(
              trailing!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: const TextStyle(color: Maquette.grey),
            ),
          ),
      ],
    ),
  );
}

/// Note sur 20 dans sa couleur (moins de 10, 10 à 14, plus de 14).
class NotePill extends StatelessWidget {
  const NotePill(this.note, {super.key});

  final double note;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      width: 62,
      padding: const EdgeInsets.symmetric(vertical: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: noteBackground(note),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        note2(note),
        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
      ),
    ),
  );
}

/// Boutons d'un éditeur dans la barre de titre.
class EditorActions extends StatelessWidget {
  const EditorActions({
    super.key,
    required this.busy,
    this.saveLabel,
    required this.publishLabel,
    this.onSave,
    required this.onPublish,
  });

  final bool busy;
  final String? saveLabel;
  final String publishLabel;
  final VoidCallback? onSave;
  final VoidCallback? onPublish;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (saveLabel != null) ...[
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
          onPressed: busy ? null : onSave,
          child: Text(saveLabel!),
        ),
        const SizedBox(width: 12),
      ],
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(110, 42)),
        onPressed: busy ? null : onPublish,
        child: busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(publishLabel),
      ),
      const SizedBox(width: 8),
    ],
  );
}

/// Champ de formulaire avec son nom au-dessus, toujours lisible.
class Labeled extends StatelessWidget {
  const Labeled(this.label, {super.key, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF3D4660),
        ),
      ),
      const SizedBox(height: 6),
      child,
    ],
  );
}

/// Réglage sur une ligne : explication à gauche, commande à droite.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.title,
    required this.help,
    required this.control,
  });

  final String title;
  final String help;
  final Widget control;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                help,
                style: const TextStyle(fontSize: 13, color: Maquette.grey),
              ),
            ],
          ),
        ),
        const SizedBox(width: 20),
        control,
      ],
    ),
  );
}
