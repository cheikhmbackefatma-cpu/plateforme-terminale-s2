import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../../core/import_eleves.dart';
import '../../data/class_repository.dart';
import '../../data/models.dart';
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
            helperText: 'L\'élève le changera à sa prochaine connexion.',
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

Future<NewStudentData?> askNewStudent(BuildContext context) {
  final name = TextEditingController();
  final id = TextEditingController();
  final pwd = TextEditingController(text: generateTemporaryPassword());
  final form = GlobalKey<FormState>();
  return showDialog<NewStudentData>(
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
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Prénom et nom'),
              validator: (v) =>
                  (v ?? '').trim().length < 2 ? 'Nom requis' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: id,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Gmail ou numéro de portable',
                helperText: 'Les identifiants lui seront envoyés ici.',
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

/// Ajout de plusieurs élèves en collant une liste (une ligne par élève).
Future<List<NewStudentData>?> askStudentList(BuildContext context) {
  final ctrl = TextEditingController();
  return showDialog<List<NewStudentData>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final lines = parseStudentLines(ctrl.text);
        final bad = lines.where((l) => !l.ok).toList();
        final good = lines.where((l) => l.ok).toList();
        return AlertDialog(
          title: const Text('Ajouter une liste d\'élèves'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Une ligne par élève : nom, puis numéro ou Gmail, séparés '
                  'par un point-virgule. Vous pouvez aussi coller deux '
                  'colonnes copiées depuis un tableur.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  minLines: 6,
                  maxLines: 12,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Awa Ndiaye ; 77 123 45 67\nMoussa Fall ; moussa.fall@gmail.com',
                  ),
                ),
                const SizedBox(height: 8),
                Text('${good.length} élève(s) prêt(s)'),
                for (final l in bad.take(5))
                  Text(
                    'Ligne ${l.lineNumber} : ${l.error}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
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
              onPressed: good.isEmpty || bad.isNotEmpty
                  ? null
                  : () => Navigator.pop(context, [
                      for (final l in good)
                        (
                          fullName: l.fullName,
                          identifier: l.identifier,
                          password: generateTemporaryPassword(),
                        ),
                    ]),
              child: Text('Créer ${good.length} compte(s)'),
            ),
          ],
        );
      },
    ),
  );
}

/// Confirmation avant de remplacer les mots de passe de plusieurs élèves.
Future<bool> confirmResetPasswords(BuildContext context, int count) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Nouveaux mots de passe pour $count élève(s) ?'),
      content: const Text(
        'Chaque élève reçoit un nouveau mot de passe provisoire. L\'ancien ne '
        'marchera plus. Les comptes et les résultats ne sont pas touchés. '
        'Vous pourrez ensuite copier ou envoyer toute la liste.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Créer les mots de passe'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Choix des élèves sans classe à remettre dans la classe (tous cochés au départ).
Future<List<StudentRow>?> askStudentsToAdd(
  BuildContext context,
  List<StudentRow> candidates,
) {
  final selected = {for (final s in candidates) s.id};
  return showDialog<List<StudentRow>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Élèves sans classe'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CheckboxListTile(
                value: selected.length == candidates.length,
                title: const Text('Tout sélectionner'),
                onChanged: (v) => setState(() {
                  selected.clear();
                  if (v ?? false) selected.addAll(candidates.map((s) => s.id));
                }),
              ),
              const Divider(),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in candidates)
                      CheckboxListTile(
                        value: selected.contains(s.id),
                        title: Text(s.fullName),
                        subtitle: Text(
                          s.phone != null
                              ? Identifiant.formatPhone(s.phone!)
                              : (s.email ?? ''),
                        ),
                        onChanged: (v) => setState(() {
                          if (v ?? false) {
                            selected.add(s.id);
                          } else {
                            selected.remove(s.id);
                          }
                        }),
                      ),
                  ],
                ),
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
            onPressed: selected.isEmpty
                ? null
                : () => Navigator.pop(context, [
                    for (final s in candidates)
                      if (selected.contains(s.id)) s,
                  ]),
            child: Text('Remettre ${selected.length} élève(s)'),
          ),
        ],
      ),
    ),
  );
}
