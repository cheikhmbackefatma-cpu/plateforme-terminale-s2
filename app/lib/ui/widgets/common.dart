import 'package:material_ui/material_ui.dart';

import '../../core/erreurs.dart';

/// Centre un formulaire et limite sa largeur (web et Windows).
class NarrowPage extends StatelessWidget {
  const NarrowPage({super.key, required this.child, this.maxWidth = 440});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: child,
          ),
        ),
      ),
    );
  }
}

void showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(messageErreur(error)),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
}

void showInfo(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Bouton qui affiche un indicateur pendant une action asynchrone.
class BusyButton extends StatelessWidget {
  const BusyButton({
    super.key,
    required this.busy,
    required this.label,
    required this.onPressed,
  });

  final bool busy;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      child: busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    );
  }
}

String? validatePassword(String? v) =>
    (v == null || v.length < 8) ? 'Au moins 8 caractères' : null;

/// Style d'un bouton texte placé dans la barre de titre : il prend la couleur
/// du texte de la barre, pour rester lisible quand celle-ci est colorée.
ButtonStyle appBarButtonStyle(BuildContext context) {
  final color = Theme.of(context).appBarTheme.foregroundColor;
  return TextButton.styleFrom(
    foregroundColor: color,
    disabledForegroundColor: color?.withValues(alpha: 0.6),
  );
}

/// Demande avant une action importante. Rend vrai si elle est confirmée.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
