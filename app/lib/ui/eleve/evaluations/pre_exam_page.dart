import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../../platform/lockdown.dart';

/// Étapes pour installer le site sur l'écran d'accueil d'un iPhone.
const installInstructions =
    'Dans Safari, touchez le bouton Partager (carré avec une flèche), puis '
    '« Sur l\'écran d\'accueil », puis « Ajouter ». Fermez Safari et ouvrez '
    'l\'icône « Plateforme S2 » qui vient d\'apparaître.';

/// Vérifications avant une évaluation notée : internet coupé, consignes de
/// verrouillage de l'écran, règle en cas d'incident.
class PreExamPage extends StatefulWidget {
  const PreExamPage({
    super.key,
    required this.evaluation,
    this.lockdown = const Lockdown(),
    this.offlineChanges,
  });

  final EvaluationInfo evaluation;
  final Lockdown lockdown;
  final Stream<bool>? offlineChanges;

  @override
  State<PreExamPage> createState() => _PreExamPageState();
}

class _PreExamPageState extends State<PreExamPage> {
  bool? _offline;
  StreamSubscription<bool>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = (widget.offlineChanges ?? widget.lockdown.offlineChanges()).listen(
      (v) => setState(() => _offline = v),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  String get _ruleText => switch (widget.evaluation.networkRule) {
    'soumettre' =>
      'Si vous réactivez internet ou quittez l\'application, votre copie sera '
          'rendue aussitôt.',
    'suspendre' =>
      'Si vous réactivez internet, l\'épreuve sera suspendue (le chrono continue). '
          'Chaque incident est signalé au professeur.',
    _ =>
      'Chaque incident (internet réactivé, sortie) est signalé au professeur.',
  };

  @override
  Widget build(BuildContext context) {
    final lock = widget.lockdown;
    final e = widget.evaluation;
    final ok = Colors.green.shade700;
    final ko = Theme.of(context).colorScheme.error;
    return Scaffold(
      appBar: AppBar(title: Text(e.title)),
      body: !lock.supported
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Les évaluations notées se passent dans l\'application '
                  'Android ou Windows. Sur iPhone, ouvrez ce site dans Safari.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Avant de commencer',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                if (lock.isWeb) ...[
                  Card(
                    child: ListTile(
                      leading: Icon(
                        lock.mustInstallWebApp
                            ? Icons.add_to_home_screen
                            : Icons.check_circle,
                        color: lock.mustInstallWebApp ? ko : ok,
                      ),
                      title: Text(
                        lock.mustInstallWebApp
                            ? 'Ouvrez le site depuis l\'écran d\'accueil'
                            : 'Site ouvert depuis l\'écran d\'accueil',
                      ),
                      subtitle: Text(
                        lock.mustInstallWebApp
                            ? installInstructions
                            : 'L\'épreuve peut se passer sans internet.',
                      ),
                    ),
                  ),
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.visibility),
                      title: Text('Version web : surveillance renforcée'),
                      subtitle: Text(
                        'Votre professeur verra que la copie a été passée dans '
                        'Safari. Chaque sortie de la page est signalée.',
                      ),
                    ),
                  ),
                ],
                Card(
                  child: ListTile(
                    leading: Icon(
                      _offline == true ? Icons.airplanemode_active : Icons.wifi,
                      color: _offline == true ? ok : ko,
                    ),
                    title: Text(
                      _offline == true
                          ? 'Internet est coupé'
                          : 'Internet est encore actif',
                    ),
                    subtitle: Text(lock.offlineInstructions),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.lock),
                    title: const Text('Écran verrouillé pendant l\'épreuve'),
                    subtitle: Text(lock.lockInstructions),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.timer),
                    title: Text('Durée : ${e.durationMinutes} min'),
                    subtitle: const Text(
                      'Le chrono continue même si l\'application est fermée. '
                      'La copie est rendue automatiquement à la fin.',
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.report),
                    title: const Text('Incidents'),
                    subtitle: Text(_ruleText),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _offline == true && !lock.mustInstallWebApp
                      ? () => Navigator.of(context).pop(true)
                      : null,
                  child: Text(
                    lock.mustInstallWebApp
                        ? 'Ouvrez d\'abord le site depuis l\'écran d\'accueil'
                        : _offline == true
                        ? 'Je suis prêt : saisir la clé d\'accès'
                        : 'Coupez internet pour continuer',
                  ),
                ),
              ],
            ),
    );
  }
}
