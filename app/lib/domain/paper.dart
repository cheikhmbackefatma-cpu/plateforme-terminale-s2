/// Critère de la grille de correction d'une partie rédigée.
class RubricCriterion {
  RubricCriterion({
    required this.id,
    required this.label,
    required this.points,
  });

  String id;
  String label;
  double points;

  factory RubricCriterion.fromJson(Map<String, dynamic> j) => RubricCriterion(
    id: j['id'] as String,
    label: j['label'] as String,
    points: (j['points'] as num).toDouble(),
  );

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'points': points};
}

/// Grille par défaut d'une étude de fonction (cahier des charges).
List<RubricCriterion> defaultStudyRubric() => [
  RubricCriterion(id: 'limites', label: 'Justification des limites', points: 2),
  RubricCriterion(id: 'derivee', label: 'Calcul de la dérivée', points: 2),
  RubricCriterion(id: 'signe', label: 'Étude du signe', points: 2),
  RubricCriterion(
    id: 'tableau',
    label: 'Cohérence du tableau de variations',
    points: 2,
  ),
  RubricCriterion(id: 'redaction', label: 'Rédaction', points: 2),
];

/// 2 → "2", 1.5 → "1,5", 0.25 → "0,25".
String formatPoints(double v) {
  final s = v == v.roundToDouble()
      ? v.toInt().toString()
      : v.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  return s.replaceAll('.', ',');
}

/// Note sur 20, même formule que le serveur (arrondie au quart de point).
double note20(double auto, double autoTotal, double paper, double paperTotal) {
  final total = autoTotal + paperTotal;
  if (total <= 0) return 0;
  return ((auto + paper) / total * 80).round() / 4;
}

/// « 45 min », « 1 h », « 2 h 30 ».
String dureeEpreuve(int minutes) => minutes < 60
    ? '$minutes min'
    : minutes % 60 == 0
    ? '${minutes ~/ 60} h'
    : '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
