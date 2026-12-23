import 'package:material_ui/material_ui.dart';

import '../desktop.dart';

/// Choix d'une date et d'une heure sans horloge ni AM/PM : le jour dans un
/// calendrier en français, puis l'heure (0 h à 23 h) et les minutes dans des
/// grilles où tout est visible sans défiler.
class DateHeureField extends StatelessWidget {
  const DateHeureField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  static String _two(int n) => n.toString().padLeft(2, '0');

  void _set({DateTime? day, int? hour, int? minute}) {
    final d = day ?? value;
    onChanged(
      DateTime(
        d.year,
        d.month,
        d.day,
        hour ?? value.hour,
        minute ?? value.minute,
      ),
    );
  }

  Future<void> _pickDay(BuildContext context) async {
    final now = DateTime.now();
    var first = now.subtract(const Duration(days: 1));
    var last = now.add(const Duration(days: 365));
    // Une évaluation déjà enregistrée peut sortir de ces limites.
    if (value.isBefore(first)) first = value;
    if (value.isAfter(last)) last = value;
    final d = await showDatePicker(
      context: context,
      initialDate: value,
      firstDate: first,
      lastDate: last,
      helpText: 'Choisissez le jour',
      cancelText: 'Annuler',
      confirmText: 'OK',
      builder: (context, child) => Localizations.override(
        context: context,
        locale: const Locale('fr'),
        delegates: GlobalMaterialLocalizations.delegates,
        child: child,
      ),
    );
    if (d != null) _set(day: d);
  }

  Widget _box({
    required String name,
    required String text,
    required IconData icon,
    required VoidCallback onTap,
  }) => Semantics(
    button: true,
    label: name,
    child: InkWell(
      key: Key(name),
      borderRadius: desktopRadius,
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          suffixIcon: Icon(icon, size: 18),
          suffixIconConstraints: const BoxConstraints(
            minWidth: 36,
            minHeight: 28,
          ),
        ),
        child: Text(text, maxLines: 1),
      ),
    ),
  );

  Widget _grid(
    BuildContext context,
    String name,
    String title,
    int selected,
    List<int> values,
    String Function(int) label,
    ValueChanged<int> set,
  ) => _box(
    name: name,
    text: label(selected),
    icon: Icons.expand_more,
    onTap: () async {
      final v = await showDialog<int>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          insetPadding: const EdgeInsets.all(16),
          contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          scrollable: true,
          content: SizedBox(
            // 6 par ligne sur ordinateur, 4 sur téléphone.
            width: isDesktop(context) ? 424 : 256,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in values)
                  _Choice(
                    label: label(v),
                    selected: v == selected,
                    onTap: () => Navigator.pop(context, v),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
          ],
        ),
      );
      if (v != null) set(v);
    },
  );

  @override
  Widget build(BuildContext context) {
    final day = _box(
      name: 'Jour',
      text: '${_two(value.day)}/${_two(value.month)}/${value.year}',
      icon: Icons.calendar_today,
      onTap: () => _pickDay(context),
    );
    final hour = _grid(
      context,
      'Heure',
      'Choisissez l\'heure',
      value.hour,
      List.generate(24, (h) => h),
      (h) => '$h h',
      (h) => _set(hour: h),
    );
    final minute = _grid(
      context,
      'Minutes',
      'Choisissez les minutes',
      value.minute,
      // De 5 en 5, plus la minute déjà enregistrée si elle est différente.
      {for (var m = 0; m < 60; m += 5) m, value.minute}.toList()..sort(),
      (m) => '${_two(m)} min',
      (m) => _set(minute: m),
    );
    const space = SizedBox(width: 8);
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth < 400
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                day,
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: hour),
                    space,
                    Expanded(child: minute),
                  ],
                ),
              ],
            )
          : Row(
              children: [
                Expanded(flex: 4, child: day),
                space,
                Expanded(flex: 3, child: hour),
                space,
                Expanded(flex: 3, child: minute),
              ],
            ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.primary : Colors.white,
        shape: const RoundedRectangleBorder(
          side: desktopLine,
          borderRadius: desktopRadius,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: isDesktop(context) ? 64 : 58,
            height: 44,
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: selected ? colors.onPrimary : colors.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
