import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../data/evaluation_repository.dart';
import '../../../platform/lockdown.dart';
import '../../widgets/maquette.dart';
import '../eleve_widgets.dart';

/// Étapes pour installer le site sur l'écran d'accueil d'un iPhone.
const installInstructions =
    'Dans Safari, touchez le bouton Partager (carré avec une flèche), puis '
    '« Sur l\'écran d\'accueil », puis « Ajouter ». Fermez Safari et ouvrez '
    'l\'icône « BacEnPoche » qui vient d\'apparaître.';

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
    final offline = _offline == true;
    return Scaffold(
      appBar: AppBar(title: Text(e.title)),
      body: !lock.supported
          ? const Center(
              child: EmptyState(
                icon: Icons.phonelink_off,
                title: 'Épreuve impossible sur cet appareil',
                detail:
                    'Les évaluations notées se passent dans l\'application '
                    'Android ou Windows. Sur iPhone, ouvrez ce site dans Safari.',
              ),
            )
          : MaquettePage(
              children: [
                const SectionTitle('Avant de commencer'),
                _panel([
                  if (lock.isWeb)
                    _step(
                      icon: Icons.add_to_home_screen,
                      ok: !lock.mustInstallWebApp,
                      title: lock.mustInstallWebApp
                          ? 'Ouvrez le site depuis l\'écran d\'accueil'
                          : 'Site ouvert depuis l\'écran d\'accueil',
                      text: lock.mustInstallWebApp
                          ? installInstructions
                          : 'L\'épreuve peut se passer sans internet.',
                    ),
                  _step(
                    icon: offline ? Icons.airplanemode_active : Icons.wifi,
                    ok: offline,
                    title: offline
                        ? 'Internet est coupé'
                        : 'Internet est encore actif',
                    text: offline
                        ? 'Laissez-le coupé jusqu\'à la fin de l\'épreuve.'
                        : lock.offlineInstructions,
                  ),
                ]),
                const SectionTitle('Pendant l\'épreuve'),
                _panel([
                  _step(
                    icon: Icons.timer_outlined,
                    title: 'Durée : ${e.durationMinutes} min',
                    text:
                        'Le chrono continue même si l\'application est fermée. '
                        'La copie est rendue automatiquement à la fin.',
                  ),
                  _step(
                    icon: Icons.lock_outline,
                    title: 'Écran verrouillé pendant l\'épreuve',
                    text: lock.lockInstructions,
                  ),
                  _step(
                    icon: Icons.report_outlined,
                    title: 'Incidents',
                    text: _ruleText,
                  ),
                  if (lock.isWeb)
                    _step(
                      icon: Icons.visibility_outlined,
                      title: 'Version web : surveillance renforcée',
                      text:
                          'Votre professeur verra que la copie a été passée '
                          'dans Safari. Chaque sortie de la page est signalée.',
                    ),
                ]),
                const SizedBox(height: 10),
                FilledButton(
                  style: maquetteButton(Maquette.blue),
                  onPressed: offline && !lock.mustInstallWebApp
                      ? () => Navigator.of(context).pop(true)
                      : null,
                  child: Text(
                    lock.mustInstallWebApp
                        ? 'Ouvrez d\'abord le site depuis l\'écran d\'accueil'
                        : offline
                        ? 'Je suis prêt : saisir la clé d\'accès'
                        : 'Coupez internet pour continuer',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _panel(List<Widget> steps) => StudentCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, s) in steps.indexed) ...[if (i > 0) eleveRowLine, s],
      ],
    ),
  );

  /// Une consigne ; [ok] : condition déjà remplie (vert) ou non (orange).
  Widget _step({
    required IconData icon,
    required String title,
    required String text,
    bool? ok,
  }) => Padding(
    padding: const EdgeInsets.all(14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        switch (ok) {
          true => IconTile.ok(icon),
          false => IconTile.warning(icon),
          null => IconTile(icon),
        },
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(text, style: eleveSecondary),
            ],
          ),
        ),
        if (ok == true)
          const Padding(
            padding: EdgeInsets.only(left: 8),
            child: Icon(
              Icons.check_circle,
              color: eleveGreen,
              semanticLabel: 'Fait',
            ),
          ),
      ],
    ),
  );
}
