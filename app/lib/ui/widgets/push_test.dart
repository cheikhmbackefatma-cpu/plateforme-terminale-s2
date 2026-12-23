import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/erreurs.dart';
import '../../services.dart';

/// Raison lisible d'un échec de l'appel d'essai à notify-class.
String testCallErrorMessage(Object error) {
  if (error is FunctionException) {
    final details = error.details;
    final text = details is Map ? details['error'] : null;
    // Ancienne version de la fonction : elle ne connaît pas l'essai.
    if (text == 'Réservé au prof' ||
        (text is String && text.startsWith('Évaluation introuvable'))) {
      return 'la fonction notify-class de Supabase n\'est pas à jour : '
          'redéployez-la avec le dernier fichier notify-class.txt.';
    }
  }
  return notifyErrorMessage(error);
}

/// Bouton « M'envoyer une notification d'essai » : tranche en une étape si les
/// notifications arrivent sur ce téléphone (élève comme prof).
Future<void> showPushTest(BuildContext context, AppServices services) async {
  final push = services.push;
  final result = ValueNotifier<String>('Préparation de l\'essai…');
  final ok = ValueNotifier<bool?>(null);
  StreamSubscription<void>? sub;
  sub = push?.testReceived.listen((_) {
    ok.value = true;
    result.value =
        '✅ Notification d\'essai reçue (application ouverte) : '
        'les notifications fonctionnent sur ce téléphone.';
  });
  unawaited(() async {
    if (push == null) {
      ok.value = false;
      result.value = 'Les notifications ne sont pas disponibles ici.';
      return;
    }
    String? problem;
    try {
      problem = await push.sendTest(
        services.evaluations.requestTestNotification,
      );
    } catch (e) {
      problem = testCallErrorMessage(e);
    }
    if (ok.value == true) return;
    if (problem != null) {
      ok.value = false;
      result.value = '⚠️ Essai impossible : $problem';
    } else {
      result.value =
          'Essai envoyé. La notification « Essai BacEnPoche » '
          'arrive maintenant. Si vous ne la voyez pas, ouvrez le volet des '
          'notifications du téléphone (glisser du haut de l\'écran).';
    }
  }());
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Notification d\'essai'),
      content: ListenableBuilder(
        listenable: result,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(result.value),
            if (ok.value == null) ...[
              const SizedBox(height: 12),
              const Text(
                'Vous pouvez quitter l\'application (bouton Accueil) : la '
                'notification part dans une dizaine de secondes.',
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    ),
  );
  await sub?.cancel();
}
