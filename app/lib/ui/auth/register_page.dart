import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../../data/auth_repository.dart';
import '../widgets/common.dart';

/// Inscription d'un élève avec le code d'invitation de sa classe.
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _id = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_code, _name, _id, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final className = await widget.auth.checkInviteCode(_code.text);
      if (className == null) {
        if (mounted) showInfo(context, 'Code d\'invitation invalide ou fermé.');
        return;
      }
      await widget.auth.signUpStudent(
        fullName: _name.text,
        id: Identifiant.parse(_id.text)!,
        password: _password.text,
        inviteCode: _code.text,
      );
      if (mounted) showInfo(context, 'Bienvenue dans la classe $className !');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 16);
    return Scaffold(
      appBar: AppBar(title: const Text('Créer mon compte élève')),
      body: NarrowPage(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Demandez le code d\'invitation de votre classe à votre professeur.',
              ),
              gap,
              TextFormField(
                key: const Key('register-code'),
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Code d\'invitation',
                  hintText: 'ex. K7M3PX',
                ),
                validator: (v) => (v ?? '').trim().length != 6
                    ? 'Le code contient 6 caractères'
                    : null,
              ),
              gap,
              TextFormField(
                key: const Key('register-name'),
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Prénom et nom'),
                validator: (v) =>
                    (v ?? '').trim().length < 2 ? 'Nom requis' : null,
              ),
              gap,
              TextFormField(
                key: const Key('register-id'),
                controller: _id,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'E-mail ou numéro de téléphone',
                  helperText: 'Avec un numéro, seul le prof peut réinitialiser le mot de passe.',
                  helperMaxLines: 2,
                ),
                validator: (v) => Identifiant.parse(v ?? '') == null
                    ? 'E-mail ou numéro invalide'
                    : null,
              ),
              gap,
              TextFormField(
                key: const Key('register-password'),
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Mot de passe'),
                validator: validatePassword,
              ),
              gap,
              TextFormField(
                key: const Key('register-confirm'),
                controller: _confirm,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirmer le mot de passe',
                ),
                validator: (v) => v != _password.text
                    ? 'Les mots de passe ne correspondent pas'
                    : null,
              ),
              const SizedBox(height: 24),
              BusyButton(
                busy: _busy,
                label: 'Créer mon compte',
                onPressed: _submit,
              ),
              TextButton(
                onPressed: () => context.pop(),
                child: const Text('J\'ai déjà un compte'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
