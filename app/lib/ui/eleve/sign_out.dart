import 'package:material_ui/material_ui.dart';

import '../../services.dart';

/// Déconnexion de l'élève. S'il reste des copies à envoyer, on le prévient :
/// elles ne partent que lorsqu'il est connecté.
Future<void> signOutEleve(BuildContext context, AppServices s) async {
  final n = s.sync.pending;
  if (n > 0) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Copies pas encore envoyées'),
        content: Text(
          'Il reste $n copie(s) à envoyer. Activez internet et attendez leur '
          'envoi avant de vous déconnecter.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Se déconnecter quand même'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Rester connecté'),
          ),
        ],
      ),
    );
    if (ok != true) return;
  }
  await s.session.auth.signOut();
}
