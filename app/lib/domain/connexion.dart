import '../data/models.dart';

/// État de connexion d'un élève, tel que le prof le voit.
enum EtatConnexion { enLigne, recent, ancien, jamais }

/// Filtres de la liste des élèves côté prof.
enum FiltreConnexion { tous, enLigne, aujourdhui, jamais, motDePasse, copies }

/// L'app de l'élève envoie un signal toutes les 5 minutes quand elle est
/// ouverte : sans signal depuis 7 minutes, l'élève n'est plus « en ligne ».
const seuilEnLigne = Duration(minutes: 7);

EtatConnexion etatConnexion(StudentRow s, DateTime now) {
  final vu = s.lastSeenAt;
  if (vu == null) return EtatConnexion.jamais;
  final ecart = now.difference(vu);
  if (ecart < seuilEnLigne) return EtatConnexion.enLigne;
  if (ecart < const Duration(days: 7)) return EtatConnexion.recent;
  return EtatConnexion.ancien;
}

bool memeJour(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _deux(int n) => n.toString().padLeft(2, '0');

/// « il y a 5 min », « aujourd'hui à 14:05 », « hier à 08:30 », « le 12/12/2026 ».
String quand(DateTime t, DateTime now) {
  final ecart = now.difference(t);
  final heure = '${_deux(t.hour)}:${_deux(t.minute)}';
  if (ecart < const Duration(minutes: 1)) return 'à l\'instant';
  if (ecart < const Duration(hours: 1)) return 'il y a ${ecart.inMinutes} min';
  if (memeJour(t, now)) return 'aujourd\'hui à $heure';
  if (memeJour(t, now.subtract(const Duration(days: 1)))) {
    return 'hier à $heure';
  }
  if (ecart < const Duration(days: 7)) {
    final jours = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(t.year, t.month, t.day)).inDays;
    return 'il y a $jours jours';
  }
  return 'le ${_deux(t.day)}/${_deux(t.month)}/${t.year}';
}

String libelleAppareil(String? p) => switch (p) {
  'android' => 'Android',
  'iphone' => 'iPhone',
  'iphone-web' => 'iPhone (Safari)',
  'windows' => 'Windows',
  'mac' => 'Mac',
  'linux' => 'Linux',
  'web' => 'site web',
  null || '' => '',
  _ => p,
};

/// Texte principal : « En ligne », « Vu hier à 14:05 », « Jamais connecté ».
String libelleConnexion(StudentRow s, DateTime now) {
  final appareil = libelleAppareil(s.lastPlatform);
  final suffixe = appareil.isEmpty ? '' : ' · $appareil';
  return switch (etatConnexion(s, now)) {
    EtatConnexion.jamais => 'Jamais connecté',
    EtatConnexion.enLigne => 'En ligne$suffixe',
    _ => 'Vu ${quand(s.lastSeenAt!, now)}$suffixe',
  };
}

bool correspond(StudentRow s, FiltreConnexion f, DateTime now) => switch (f) {
  FiltreConnexion.tous => true,
  FiltreConnexion.enLigne => etatConnexion(s, now) == EtatConnexion.enLigne,
  FiltreConnexion.aujourdhui =>
    s.lastSeenAt != null && memeJour(s.lastSeenAt!, now),
  FiltreConnexion.jamais => s.lastSeenAt == null,
  FiltreConnexion.motDePasse => s.mustChangePassword,
  FiltreConnexion.copies => s.pendingCopies > 0,
};

String libelleFiltre(FiltreConnexion f) => switch (f) {
  FiltreConnexion.tous => 'Tous',
  FiltreConnexion.enLigne => 'En ligne',
  FiltreConnexion.aujourdhui => 'Venus aujourd\'hui',
  FiltreConnexion.jamais => 'Jamais connectés',
  FiltreConnexion.motDePasse => 'Mot de passe pas changé',
  FiltreConnexion.copies => 'Copies pas envoyées',
};
