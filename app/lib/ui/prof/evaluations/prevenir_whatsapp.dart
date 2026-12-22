import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/evaluation_repository.dart';
import '../../../domain/evaluation_package.dart';
import '../../widgets/common.dart';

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

/// Annonce pour le groupe de la classe, sans la clé d'accès : elle part au
/// début de l'épreuve avec [messageCle].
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

/// Message du début d'épreuve : la clé, puis quoi faire. Internet doit être
/// coupé avant de la saisir.
String messageCle(EvaluationInfo e, String cle) => [
  'BacEnPoche, ${e.title}',
  'Clé d\'accès : ${normalizeAccessCode(cle)}',
  '',
  '1. Vérifiez que le sujet est téléchargé.',
  '2. Notez la clé, puis coupez internet (mode avion).',
  '3. Dans l\'application, touchez « Commencer » et saisissez la clé.',
  '',
  'Durée : ${_duree(e.durationMinutes)}. '
      'Fermeture : ${_date(e.closesAt)}.',
].join('\n');

Future<void> prevenirSurWhatsApp(BuildContext context, EvaluationInfo e) =>
    _ouvrirWhatsApp(context, messageEvaluation(e));

/// Envoie la clé à la classe. Avant l'ouverture, le prof confirme : l'heure
/// n'est vérifiée que par l'horloge de l'appareil de l'élève, qui peut la
/// changer et ouvrir le sujet avec la clé.
Future<void> envoyerCleSurWhatsApp(
  BuildContext context,
  EvaluationRepository repo,
  EvaluationInfo e,
) async {
  if (DateTime.now().isBefore(e.opensAt)) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('L\'épreuve n\'est pas encore ouverte'),
        content: Text(
          'Elle ouvre ${_date(e.opensAt)}. Avec la clé, un élève qui change '
          'l\'heure de son téléphone peut voir le sujet en avance. Attendez '
          'plutôt le début de l\'épreuve.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Envoyer quand même'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Attendre'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
  }
  final String? cle;
  try {
    cle = await repo.accessCode(e.id);
  } catch (err) {
    if (context.mounted) showError(context, err);
    return;
  }
  if (!context.mounted) return;
  if (cle == null) {
    showInfo(context, 'Clé d\'accès introuvable.');
    return;
  }
  await _ouvrirWhatsApp(context, messageCle(e, cle));
}

/// Ouvre WhatsApp avec le message prêt : le prof choisit le groupe et envoie.
/// Si WhatsApp ne s'ouvre pas, le message est copié.
Future<void> _ouvrirWhatsApp(BuildContext context, String message) async {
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
