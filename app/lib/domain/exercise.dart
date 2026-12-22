/// Modèle d'un exercice de la banque, commun au prof et aux élèves.
library;

enum QuestionType {
  qcm('qcm', 'QCM'),
  vraiFaux('vrai_faux', 'Vrai / faux'),
  numerique('numerique', 'Réponse numérique'),
  courte('courte', 'Réponse courte'),
  choixImage('choix_image', 'Choisir une image (tableau, courbe)');

  const QuestionType(this.db, this.label);

  final String db;
  final String label;

  static QuestionType fromDb(String v) =>
      values.firstWhere((t) => t.db == v, orElse: () => qcm);

  bool get hasChoices => this == qcm || this == choixImage;
}

class Chapter {
  const Chapter(this.id, this.title);

  final int id;
  final String title;

  factory Chapter.fromJson(Map<String, dynamic> j) =>
      Chapter(j['id'] as int, j['title'] as String);

  /// Rubrique « Sans chapitre précis » (migration 13), pour un devoir qui
  /// couvre plusieurs chapitres.
  static const noneId = 99;

  bool get isNone => id == noneId;

  /// Chapitre retenu quand le prof n'en précise pas ; null si la rubrique
  /// n'existe pas encore dans la base.
  static int? defaultId(List<Chapter> chapters) =>
      chapters.any((c) => c.isNone) ? noneId : null;
}

class Choice {
  Choice({required this.id, this.text = '', this.image});

  String id;
  String text;

  /// Chemin de l'image dans le stockage (questions « choix_image »).
  String? image;

  factory Choice.fromJson(Map<String, dynamic> j) => Choice(
    id: j['id'] as String,
    text: j['text'] as String? ?? '',
    image: j['image'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    if (image != null) 'image': image,
  };
}

/// Bonne réponse d'une question. Seuls les champs utiles au type sont remplis.
class AnswerKey {
  AnswerKey({
    Set<String>? choices,
    this.boolValue,
    this.number,
    this.tolerance = 0,
    List<String>? accepted,
  }) : choices = choices ?? {},
       accepted = accepted ?? [];

  Set<String> choices;
  bool? boolValue;
  double? number;
  double tolerance;
  List<String> accepted;

  factory AnswerKey.fromJson(QuestionType type, Map<String, dynamic> j) =>
      switch (type) {
        QuestionType.qcm || QuestionType.choixImage => AnswerKey(
          choices: {...(j['choices'] as List? ?? []).cast<String>()},
        ),
        QuestionType.vraiFaux => AnswerKey(boolValue: j['value'] as bool?),
        QuestionType.numerique => AnswerKey(
          number: (j['value'] as num?)?.toDouble(),
          tolerance: (j['tolerance'] as num?)?.toDouble() ?? 0,
        ),
        QuestionType.courte => AnswerKey(
          accepted: (j['accepted'] as List? ?? []).cast<String>(),
        ),
      };

  Map<String, dynamic> toJson(QuestionType type) => switch (type) {
    QuestionType.qcm ||
    QuestionType.choixImage => {'choices': choices.toList()..sort()},
    QuestionType.vraiFaux => {'value': boolValue},
    QuestionType.numerique => {'value': number, 'tolerance': tolerance},
    QuestionType.courte => {'accepted': accepted},
  };

  /// Message d'erreur si la bonne réponse est incomplète, sinon null.
  String? problem(QuestionType type, List<Choice> options) => switch (type) {
    QuestionType.qcm || QuestionType.choixImage =>
      choices.isEmpty
          ? 'Cochez au moins une bonne réponse'
          : choices.any((c) => !options.any((o) => o.id == c))
          ? 'Bonne réponse inexistante'
          : null,
    QuestionType.vraiFaux =>
      boolValue == null ? 'Choisissez vrai ou faux' : null,
    QuestionType.numerique =>
      number == null
          ? 'Indiquez la valeur attendue'
          : tolerance < 0
          ? 'La tolérance doit être positive'
          : null,
    QuestionType.courte =>
      accepted.where((a) => a.trim().isNotEmpty).isEmpty
          ? 'Indiquez au moins une réponse acceptée'
          : null,
  };
}

class Question {
  Question({
    this.id,
    required this.type,
    this.prompt = '',
    List<Choice>? choices,
    this.unit,
    this.points = 1,
    AnswerKey? answer,
    this.explanation = '',
    this.verified = false,
  }) : choices = choices ?? [],
       answer = answer ?? AnswerKey();

  String? id;
  QuestionType type;
  String prompt;
  List<Choice> choices;
  String? unit;
  double points;
  AnswerKey answer;
  String explanation;

  /// Case « bonne réponse vérifiée » cochée par le prof (relecture, non stockée).
  bool verified;

  factory Question.fromJson(Map<String, dynamic> j) {
    final type = QuestionType.fromDb(j['type'] as String);
    final key = j['question_keys'];
    final keyMap = key is List ? (key.isEmpty ? null : key.first) : key;
    return Question(
      id: j['id'] as String?,
      type: type,
      prompt: j['prompt'] as String? ?? '',
      choices: (j['choices'] as List? ?? [])
          .map((c) => Choice.fromJson(c as Map<String, dynamic>))
          .toList(),
      unit: j['unit'] as String?,
      points: (j['points'] as num?)?.toDouble() ?? 1,
      answer: keyMap is Map<String, dynamic>
          ? AnswerKey.fromJson(type, keyMap['answer'] as Map<String, dynamic>)
          : AnswerKey(),
      explanation: keyMap is Map<String, dynamic>
          ? keyMap['explanation'] as String? ?? ''
          : '',
      verified: keyMap != null,
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type.db,
    'prompt': prompt,
    'choices': type.hasChoices ? choices.map((c) => c.toJson()).toList() : [],
    'unit': type == QuestionType.numerique ? unit : null,
    'points': points,
    'answer': answer.toJson(type),
    'explanation': explanation,
  };

  /// Problèmes empêchant la publication.
  List<String> problems() => [
    if (prompt.trim().isEmpty) 'Énoncé de la question vide',
    if (points <= 0) 'Le barème doit être positif',
    if (type.hasChoices && choices.length < 2) 'Au moins deux propositions',
    if (type == QuestionType.qcm && choices.any((c) => c.text.trim().isEmpty))
      'Une proposition est vide',
    if (type == QuestionType.choixImage && choices.any((c) => c.image == null))
      'Chaque proposition doit avoir une image',
    ?answer.problem(type, choices),
  ];
}

enum ExerciseStatus { brouillon, publie }

class Exercise {
  Exercise({
    this.id,
    required this.chapterId,
    this.title = '',
    this.statement = '',
    List<String>? images,
    this.difficulty = 2,
    this.status = ExerciseStatus.brouillon,
    this.source = 'manuel',
    this.practice = true,
    List<Question>? questions,
  }) : images = images ?? [],
       questions = questions ?? [];

  String? id;
  int chapterId;
  String title;
  String statement;
  List<String> images;
  int difficulty;
  ExerciseStatus status;
  String source;
  bool practice;
  List<Question> questions;

  double get totalPoints => questions.fold(0, (s, q) => s + q.points);

  /// Exercice déposé en PDF, sans question : l'élève le lit dans
  /// l'application et rédige sa réponse sur papier.
  bool get isPdfOnly => questions.isEmpty && images.isNotEmpty;

  factory Exercise.fromJson(Map<String, dynamic> j) => Exercise(
    id: j['id'] as String,
    chapterId: j['chapter_id'] as int,
    title: j['title'] as String,
    statement: j['statement'] as String? ?? '',
    images: (j['images'] as List? ?? []).cast<String>(),
    difficulty: j['difficulty'] as int? ?? 2,
    status: j['status'] == 'publie'
        ? ExerciseStatus.publie
        : ExerciseStatus.brouillon,
    source: j['source'] as String? ?? 'manuel',
    practice: j['practice'] as bool? ?? true,
    questions: _sortedByPosition(j['questions'] as List? ?? [])
        .map(Question.fromJson)
        .toList(),
  );

  Map<String, dynamic> toJson({required bool publish}) => {
    'id': ?id,
    'chapter_id': chapterId,
    'title': title.trim(),
    'statement': statement,
    'images': images,
    'difficulty': difficulty,
    'source': source,
    'practice': practice,
    'status': publish ? 'publie' : 'brouillon',
    'questions': questions.map((q) => q.toJson()).toList(),
  };

  /// Problèmes empêchant la publication, préfixés par le numéro de question.
  List<String> publishProblems() => [
    if (title.trim().isEmpty) 'Titre manquant',
    if (questions.isEmpty && images.isEmpty) 'Aucune question ni énoncé PDF',
    for (final (i, q) in questions.indexed) ...[
      for (final p in q.problems()) 'Question ${i + 1} : $p',
      if (!q.verified) 'Question ${i + 1} : bonne réponse non vérifiée',
    ],
  ];
}

List<Map<String, dynamic>> _sortedByPosition(List<dynamic> rows) =>
    rows.cast<Map<String, dynamic>>().toList()..sort(
      (a, b) =>
          (a['position'] as int? ?? 0).compareTo(b['position'] as int? ?? 0),
    );
