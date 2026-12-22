import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../../data/auth_repository.dart';
import '../../data/session.dart';
import '../widgets/common.dart';

/// Demande d'un lien de réinitialisation (comptes par e-mail).
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _id = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final id = Identifiant.parse(_id.text);
    if (id == null) {
      setState(() => _message = 'E-mail ou numéro invalide.');
      return;
    }
    if (id.isPhone) {
      setState(
        () => _message =
            'Pour un compte créé avec un numéro de téléphone, demandez à votre '
            'professeur de vous donner un nouveau mot de passe.',
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.auth.sendPasswordReset(id.email);
      setState(
        () => _message = 'Si un compte existe, un e-mail de réinitialisation vient d\'être envoyé.',
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mot de passe oublié')),
      body: NarrowPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _id,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'E-mail ou numéro de téléphone',
              ),
            ),
            const SizedBox(height: 16),
            BusyButton(busy: _busy, label: 'Réinitialiser', onPressed: _submit),
            if (_message != null) ...[
              const SizedBox(height: 16),
              Text(_message!),
            ],
          ],
        ),
      ),
    );
  }
}

/// Saisie du nouveau mot de passe après le lien reçu par e-mail.
class NewPasswordPage extends StatefulWidget {
  const NewPasswordPage({super.key, required this.session});

  final AppSession session;

  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.session.auth.updatePassword(_password.text);
      await widget.session.passwordRecovered();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Choisir mon mot de passe'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: widget.session.auth.signOut,
            child: const Text('Se déconnecter'),
          ),
        ],
      ),
      body: NarrowPage(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.session.profile?.mustChangePassword ?? false) ...[
                const Text(
                  'Bienvenue ! Votre professeur vous a donné un mot de passe '
                  'provisoire. Choisissez maintenant votre propre mot de passe.',
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Nouveau mot de passe',
                ),
                validator: validatePassword,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _confirm,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirmer le mot de passe',
                ),
                validator: (v) => v != _password.text
                    ? 'Les mots de passe ne correspondent pas'
                    : null,
              ),
              const SizedBox(height: 16),
              BusyButton(busy: _busy, label: 'Enregistrer', onPressed: _submit),
            ],
          ),
        ),
      ),
    );
  }
}
