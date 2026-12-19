import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/identifiant.dart';
import '../widgets/common.dart';

/// Identifiants à transmettre à un élève dont le prof vient de créer le compte.
class Credentials {
  const Credentials({
    required this.fullName,
    required this.identifier,
    required this.password,
  });

  final String fullName;

  /// Ce que l'élève tape pour se connecter (numéro ou e-mail).
  final String identifier;
  final String password;

  Identifiant? get parsed => Identifiant.parse(identifier);

  String get displayIdentifier {
    final id = parsed;
    if (id == null) return identifier;
    return id.isPhone ? Identifiant.formatPhone(id.phone!) : id.email;
  }

  String get message =>
      'Bonjour ${fullName.split(' ').first}, ton compte sur l\'application '
      'Maths Terminale S2 est prêt.\n'
      'Identifiant : $displayIdentifier\n'
      'Mot de passe provisoire : $password\n'
      'Tu choisiras ton propre mot de passe à la première connexion.';

  Uri? get whatsappUri => parsed?.isPhone ?? false
      ? Uri.parse(
          'https://wa.me/${parsed!.phone}?text=${Uri.encodeComponent(message)}',
        )
      : null;

  Uri? get smsUri => parsed?.isPhone ?? false
      ? Uri.parse('sms:+${parsed!.phone}?body=${Uri.encodeComponent(message)}')
      : null;

  Uri? get emailUri => parsed != null && !parsed!.isPhone
      ? Uri.parse(
          'mailto:${parsed!.email}'
          '?subject=${Uri.encodeComponent('Ton compte Maths Terminale S2')}'
          '&body=${Uri.encodeComponent(message)}',
        )
      : null;
}

Future<void> _open(BuildContext context, Uri uri) async {
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    showInfo(
      context,
      'Impossible d\'ouvrir l\'application. Copiez le message.',
    );
  }
}

/// Boutons d'envoi : WhatsApp et SMS pour un numéro, e-mail (Gmail…) sinon.
/// Les messages partent du téléphone ou de la messagerie du prof : aucun coût
/// pour la plateforme.
class SendCredentialsButtons extends StatelessWidget {
  const SendCredentialsButtons({super.key, required this.credentials});

  final Credentials credentials;

  @override
  Widget build(BuildContext context) {
    final c = credentials;
    return Wrap(
      spacing: 4,
      children: [
        if (c.whatsappUri != null)
          IconButton(
            tooltip: 'Envoyer par WhatsApp',
            icon: const Icon(Icons.chat),
            onPressed: () => _open(context, c.whatsappUri!),
          ),
        if (c.smsUri != null)
          IconButton(
            tooltip: 'Envoyer par SMS',
            icon: const Icon(Icons.sms),
            onPressed: () => _open(context, c.smsUri!),
          ),
        if (c.emailUri != null)
          IconButton(
            tooltip: 'Envoyer par e-mail',
            icon: const Icon(Icons.email),
            onPressed: () => _open(context, c.emailUri!),
          ),
        IconButton(
          tooltip: 'Copier le message',
          icon: const Icon(Icons.copy),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: c.message));
            showInfo(context, 'Message copié');
          },
        ),
      ],
    );
  }
}

/// Liste lisible de tous les identifiants (une ligne par élève), à coller dans
/// WhatsApp, un SMS ou un tableur.
String credentialsListText(List<Credentials> list) => [
  'Identifiants Maths Terminale S2 (mot de passe provisoire, à changer à la '
      'première connexion) :',
  for (final c in list)
    '${c.fullName} : ${c.displayIdentifier} / ${c.password}',
].join('\n');

/// Affiche les identifiants créés, avec les boutons d'envoi pour chaque élève.
Future<void> showCredentialsSheet(
  BuildContext context,
  List<Credentials> list, {
  List<String> errors = const [],
  String? title,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            title ??
                (list.length == 1
                    ? 'Compte prêt : envoyez ses identifiants à l\'élève'
                    : '${list.length} comptes prêts : envoyez les identifiants'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          const Text(
            'Le mot de passe est provisoire : l\'élève en choisira un nouveau '
            'à sa première connexion.',
          ),
          if (list.length > 1)
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.copy_all),
                  label: const Text('Copier toute la liste'),
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: credentialsListText(list)),
                    );
                    showInfo(
                      context,
                      'Liste copiée : collez-la dans WhatsApp, un SMS ou un tableur',
                    );
                  },
                ),
                TextButton.icon(
                  icon: const Icon(Icons.chat),
                  label: const Text('Envoyer la liste par WhatsApp'),
                  onPressed: () => _open(
                    context,
                    Uri.parse(
                      'https://wa.me/?text='
                      '${Uri.encodeComponent(credentialsListText(list))}',
                    ),
                  ),
                ),
              ],
            ),
          for (final e in errors)
            ListTile(
              leading: Icon(
                Icons.error_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(e),
            ),
          for (final c in list)
            Card(
              child: ListTile(
                title: Text(c.fullName),
                subtitle: SelectableText(
                  '${c.displayIdentifier}\nMot de passe : ${c.password}',
                ),
                isThreeLine: true,
                trailing: SendCredentialsButtons(credentials: c),
              ),
            ),
        ],
      ),
    ),
  );
}
