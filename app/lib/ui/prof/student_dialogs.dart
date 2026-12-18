import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../widgets/common.dart';

/// Mot de passe provisoire facile à dicter (sans caractères ambigus).
String generateTemporaryPassword([Random? random]) {
  const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
  final r = random ?? Random.secure();
  return List.generate(8, (_) => chars[r.nextInt(chars.length)]).join();
}

Future<String?> askNewPassword(BuildContext context, String studentName) {
  final ctrl = TextEditingController(text: generateTemporaryPassword());
  final form = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Nouveau mot de passe pour $studentName'),
      content: Form(
        key: form,
        child: TextFormField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Mot de passe provisoire',
            helperText: 'Communiquez-le à l\'élève.',
          ),
          validator: validatePassword,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, ctrl.text);
            }
          },
          child: const Text('Valider'),
        ),
      ],
    ),
  );
}

typedef NewStudent = ({String fullName, String identifier, String password});

Future<NewStudent?> askNewStudent(BuildContext context) {
  final name = TextEditingController();
  final id = TextEditingController();
  final pwd = TextEditingController(text: generateTemporaryPassword());
  final form = GlobalKey<FormState>();
  return showDialog<NewStudent>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Ajouter un élève'),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Prénom et nom'),
              validator: (v) =>
                  (v ?? '').trim().length < 2 ? 'Nom requis' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: id,
              decoration: const InputDecoration(
                labelText: 'E-mail ou numéro de téléphone',
              ),
              validator: (v) => Identifiant.parse(v ?? '') == null
                  ? 'E-mail ou numéro invalide'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: pwd,
              decoration: const InputDecoration(
                labelText: 'Mot de passe provisoire',
              ),
              validator: validatePassword,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, (
                fullName: name.text.trim(),
                identifier: id.text.trim(),
                password: pwd.text,
              ));
            }
          },
          child: const Text('Créer le compte'),
        ),
      ],
    ),
  );
}
