import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../../data/auth_repository.dart';
import '../desktop.dart';
import '../widgets/common.dart';
import '../widgets/maquette.dart';
import '../widgets/marque.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hidden = true;

  @override
  void dispose() {
    _id.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.auth.signIn(Identifiant.parse(_id.text)!, _password.text);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final desktop = isDesktop(context);
    return Scaffold(
      body: Row(
        children: [
          if (desktop) const Expanded(child: _Welcome()),
          Expanded(
            key: const ValueKey('formulaire'),
            child: NarrowPage(
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (desktop)
                      Text(
                        'Connexion',
                        style: text.headlineMedium?.copyWith(
                          color: Maquette.blue,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    else ...[
                      const MarqueBacEnPoche(),
                      const SizedBox(height: 16),
                      Text(
                        'Maths Terminale S2',
                        textAlign: TextAlign.center,
                        style: text.headlineSmall,
                      ),
                      Text(
                        'Évaluations et entraînement',
                        textAlign: TextAlign.center,
                        style: text.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: 32),
                    TextFormField(
                      key: const Key('login-id'),
                      controller: _id,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.username],
                      decoration: const InputDecoration(
                        labelText: 'E-mail ou numéro de téléphone',
                        hintText: 'ex. 77 123 45 67',
                      ),
                      validator: (v) => Identifiant.parse(v ?? '') == null
                          ? 'E-mail ou numéro invalide'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('login-password'),
                      controller: _password,
                      obscureText: _hidden,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Mot de passe',
                        suffixIcon: IconButton(
                          tooltip: _hidden ? 'Afficher' : 'Masquer',
                          icon: Icon(
                            _hidden ? Icons.visibility : Icons.visibility_off,
                          ),
                          onPressed: () => setState(() => _hidden = !_hidden),
                        ),
                      ),
                      validator: (v) => (v == null || v.isEmpty)
                          ? 'Mot de passe requis'
                          : null,
                    ),
                    const SizedBox(height: 24),
                    BusyButton(
                      busy: _busy,
                      label: 'Se connecter',
                      onPressed: _submit,
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => context.push('/mot-de-passe-oublie'),
                      child: const Text('Mot de passe oublié ?'),
                    ),
                    const Divider(height: 32),
                    Text(
                      'Votre compte est créé par votre professeur. Il vous envoie '
                      'votre identifiant et un mot de passe provisoire.',
                      textAlign: TextAlign.center,
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Moitié gauche de la connexion sur ordinateur : la marque, en grand.
class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Maquette.blue,
    child: Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(32),
        child: Column(
          children: [
            MarqueBacEnPoche(onBlue: true),
            SizedBox(height: 28),
            Text(
              'Maths Terminale S2',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Évaluations et entraînement',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 17),
            ),
          ],
        ),
      ),
    ),
  );
}
