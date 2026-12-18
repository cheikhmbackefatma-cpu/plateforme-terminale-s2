import 'exercise.dart';

/// Correction automatique d'une réponse d'élève.
///
/// La même logique sera reproduite côté serveur (SQL) pour les évaluations notées.
/// Réponse attendue selon le type :
///   qcm / choix_image : `Set<String>` des propositions cochées
///   vrai_faux         : `bool`
///   numerique, courte : `String` saisie
double gradeQuestion(Question q, Object? response) {
  return isCorrect(q, response) ? q.points : 0;
}

bool isCorrect(Question q, Object? response) {
  final key = q.answer;
  switch (q.type) {
    case QuestionType.qcm:
    case QuestionType.choixImage:
      return response is Set<String> &&
          response.length == key.choices.length &&
          response.containsAll(key.choices);
    case QuestionType.vraiFaux:
      return response is bool && response == key.boolValue;
    case QuestionType.numerique:
      if (response is! String || key.number == null) return false;
      final value = parseNumber(response);
      if (value == null) return false;
      // Petite marge pour les erreurs d'arrondi des nombres à virgule.
      return (value - key.number!).abs() <= key.tolerance + 1e-9;
    case QuestionType.courte:
      if (response is! String) return false;
      final given = normalizeShortAnswer(response);
      return given.isNotEmpty &&
          key.accepted.any((a) => normalizeShortAnswer(a) == given);
  }
}

/// Lit « 2,5 », « 2.5 », « -3 », « 5/2 », « 1,2e3 ». Null si illisible.
double? parseNumber(String raw) {
  var s = raw.trim().replaceAll(RegExp(r'\s'), '').replaceAll(',', '.');
  s = s.replaceAll('−', '-');
  if (s.isEmpty) return null;
  final frac = RegExp(r'^(-?\d+(?:\.\d+)?)/(-?\d+(?:\.\d+)?)$').firstMatch(s);
  if (frac != null) {
    final den = double.parse(frac.group(2)!);
    return den == 0 ? null : double.parse(frac.group(1)!) / den;
  }
  return double.tryParse(s);
}

/// Normalise une réponse courte : casse, espaces, signes de multiplication,
/// délimiteurs LaTeX, point final.
String normalizeShortAnswer(String raw) {
  var s = raw.toLowerCase().trim();
  s = s.replaceAll(r'$', '');
  s = s.replaceAll(r'\left', '').replaceAll(r'\right', '');
  s = s
      .replaceAll(r'\times', '*')
      .replaceAll('×', '*')
      .replaceAll(r'\cdot', '*');
  // \frac{a}{b} → (a)/(b), \dfrac et \tfrac aussi
  final frac = RegExp(r'\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}');
  while (frac.hasMatch(s)) {
    s = s.replaceAllMapped(frac, (m) => '(${m[1]})/(${m[2]})');
  }
  // \ln, \sqrt, \pi… → ln, sqrt, pi ; accolades supprimées
  s = s.replaceAll(r'\infty', '∞');
  s = s.replaceAllMapped(RegExp(r'\\([a-z]+)'), (m) => m[1]!);
  s = s.replaceAll(RegExp(r'[{}]'), '');
  s = s.replaceAll('−', '-').replaceAll(',', '.');
  s = s.replaceAll(RegExp(r'\s+'), '');
  // ln(2) = ln2, sqrt(3) = sqrt3 ; (1)/(2) = 1/2
  s = s.replaceAllMapped(
    RegExp(r'(ln|log|exp|sin|cos|tan|sqrt)\(([a-z0-9.]+)\)'),
    (m) => '${m[1]}${m[2]}',
  );
  s = s.replaceAllMapped(RegExp(r'\(([a-z0-9.]+)\)'), (m) => m[1]!);
  s = s.replaceAll(RegExp(r'\.$'), '');
  return s;
}

/// Note sur 20 arrondie au quart de point.
double noteSur20(double obtenu, double total) {
  if (total <= 0) return 0;
  return ((obtenu / total * 20) * 4).round() / 4;
}
