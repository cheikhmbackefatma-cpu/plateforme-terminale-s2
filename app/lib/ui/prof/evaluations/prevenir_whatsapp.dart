import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/evaluation_repository.dart';

const _jours = [
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche',
];

const _mois = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

String _date(DateTime d) =>
    '${_jours[d.weekday - 1]} ${d.day == 1 ? '1er' : d.day} '
    '${_mois[d.month - 1]} à ${d.hour}h${d.minute.toString().padLeft(2, '0')}';

String _duree(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h ${m.toString().padLeft(2, '0')}';
}

/// Message pour le groupe de la classe. Il ne contient jamais la clé d'accès,
/// donnée en classe au début de l'épreuve.
String messageEvaluation(EvaluationInfo e) => [
  'Bonjour à tous, une '
      '${e.kind == 'epreuve_blanche' ? 'épreuve blanche' : 'évaluation'} '
      'de maths est prévue sur BacEnPoche.',
  '',
  e.title,
  'Ouverture : ${_date(e.opensAt)}',
  'Fermeture : ${_date(e.closesAt)}',
  'Durée : ${_duree(e.durationMinutes)}',
  '',
  'Avant l\'épreuve, ouvrez l\'application avec internet et téléchargez le '
      'sujet.',
  'La clé d\'accès sera donnée au début de l\'épreuve.',
].join('\n');

/// Ouvre WhatsApp avec le message prêt : le prof choisit le groupe et envoie.
/// Si WhatsApp ne s'ouvre pas, le message est copié.
Future<void> prevenirSurWhatsApp(BuildContext context, EvaluationInfo e) async {
  final message = messageEvaluation(e);
  var ok = false;
  try {
    ok = await launchUrl(
      Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}'),
      mode: LaunchMode.externalApplication,
    );
  } on PlatformException {
    // Aucune application pour ouvrir le lien.
  }
  if (ok) return;
  await Clipboard.setData(ClipboardData(text: message));
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('WhatsApp ne s\'est pas ouvert'),
      content: const Text(
        'Le message est copié : ouvrez le groupe de la classe et collez-le.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Compris'),
        ),
      ],
    ),
  );
}
