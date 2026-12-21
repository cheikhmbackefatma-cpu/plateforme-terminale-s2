import 'attempt.dart';

enum GuardAction { none, warn, suspend, resume, submit }

/// Règles appliquées pendant une évaluation notée (cahier des charges, « Internet
/// coupé pendant l'évaluation »). Chaque incident est enregistré dans la copie et
/// visible par le prof.
///
/// Règle choisie par le prof pour l'évaluation :
///  * soumettre : la copie est rendue dès que l'élève réactive internet ou quitte l'app ;
///  * suspendre : l'épreuve est masquée tant qu'internet est actif (le chrono continue) ;
///  * signaler  : l'incident est seulement enregistré.
class ExamGuard {
  ExamGuard({required this.rule, required this.attempt});

  final String rule;
  final LocalAttempt attempt;

  DateTime? _onlineSince;
  DateTime? _leftAt;
  bool suspended = false;
  bool _lockIncident = false;

  void _add(String type, DateTime at, {int seconds = 0}) =>
      attempt.incidents.add(Incident(type, at, seconds: seconds));

  /// Changement d'état du réseau (Wi-Fi ou données mobiles).
  GuardAction networkChanged({required bool online, required DateTime now}) {
    if (online && _onlineSince == null) {
      if (rule == 'soumettre') {
        _add('reseau', now);
        return GuardAction.submit;
      }
      _onlineSince = now;
      switch (rule) {
        case 'suspendre':
          suspended = true;
          return GuardAction.suspend;
        default:
          return GuardAction.warn;
      }
    }
    if (!online && _onlineSince != null) {
      _add(
        'reseau',
        _onlineSince!,
        seconds: now.difference(_onlineSince!).inSeconds,
      );
      _onlineSince = null;
      if (suspended) {
        suspended = false;
        return GuardAction.resume;
      }
    }
    return GuardAction.none;
  }

  /// L'élève quitte l'application (bouton d'accueil, appel, autre fenêtre…).
  void left(DateTime now) => _leftAt ??= now;

  /// Retour dans l'application.
  GuardAction returned(DateTime now) {
    final at = _leftAt;
    if (at == null) return GuardAction.none;
    _leftAt = null;
    _add('sortie', at, seconds: now.difference(at).inSeconds);
    return rule == 'soumettre' ? GuardAction.submit : GuardAction.warn;
  }

  /// Épinglage d'écran ou Accès guidé désactivé pendant l'épreuve.
  GuardAction lockLost(DateTime now) {
    if (_lockIncident) return GuardAction.none;
    _lockIncident = true;
    _add('verrouillage', now);
    return GuardAction.warn;
  }

  void lockRestored() => _lockIncident = false;

  /// Clôt un incident réseau encore ouvert au moment de rendre la copie.
  void close(DateTime now) {
    if (_onlineSince != null) {
      _add(
        'reseau',
        _onlineSince!,
        seconds: now.difference(_onlineSince!).inSeconds,
      );
      _onlineSince = null;
    }
  }
}

/// Libellé d'un incident pour le prof.
String incidentLabel(Incident i) => switch (i.type) {
  'reseau' =>
    'Internet réactivé${i.seconds > 0 ? ' pendant ${i.seconds} s' : ''}',
  'sortie' => 'Sortie de l\'application pendant ${i.seconds} s',
  'verrouillage' => 'Verrouillage de l\'écran désactivé',
  'reprise' => 'Épreuve fermée puis rouverte',
  'rouverte' =>
    'Copie renvoyée par le professeur (${i.seconds ~/ 60} min accordées)',
  'web' => webAttemptLabel,
  _ => i.type,
};

/// Marque d'une copie passée sur la version web (Safari sur iPhone) : ce n'est
/// pas un incident, mais le prof doit savoir que les protections sont plus faibles.
const webAttemptLabel =
    'Passée dans Safari (version web, protections réduites)';

bool isWebAttempt(List<Incident> incidents) =>
    incidents.any((i) => i.type == 'web');

/// Incidents réels, sans la marque « version web ».
List<Incident> realIncidents(List<Incident> incidents) =>
    incidents.where((i) => i.type != 'web').toList();
