import 'dart:convert';
import 'dart:typed_data';

import 'exercise.dart';

/// Création de QCM avec une IA externe gratuite (mode sans API).
///
/// 1. [buildAiPrompt] produit une consigne que le prof copie dans l'IA de son choix
///    (ChatGPT, Gemini, Claude…), avec son exercice en texte ou en photo.
/// 2. Le prof colle la réponse ; [parseAiResponse] la transforme en exercice brouillon.
/// 3. Le prof relit et vérifie chaque bonne réponse avant de publier.
///
/// Mode avec API : la même consigne est envoyée à la fonction serveur
/// generate-qcm (IA gratuite Gemini, clé gardée sur le serveur), avec la photo
/// ou le PDF de l'énoncé. La réponse est lue par [parseAiResponse] de la même façon.

/// Photo ou PDF joint à la demande faite à l'IA.
class AiFile {
  const AiFile({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  final String name;
  final String mimeType;
  final Uint8List bytes;

  bool get isPdf => mimeType == 'application/pdf';
}

/// La fonction serveur de l'IA n'est pas installée (clé absente) :
/// le prof utilise le copier-coller.
class AiNotConfiguredException implements Exception {
  const AiNotConfiguredException();

  @override
  String toString() =>
      'L\'IA n\'est pas encore installée sur le serveur. '
      'Utilisez le copier-coller ci-dessous.';
}

/// Nombre de fichiers et taille totale acceptés par la fonction serveur.
const maxAiFiles = 4;
const maxAiBytes = 12 * 1024 * 1024;

/// Type du fichier d'après son nom, ou null s'il n'est pas accepté par l'IA.
String? aiMimeType(String fileName) =>
    switch (fileName.split('.').last.toLowerCase()) {
      'pdf' => 'application/pdf',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      'heif' => 'image/heif',
      _ => null,
    };

/// Vérifie qu'un fichier de plus peut être joint. Renvoie un message d'erreur
/// compréhensible, ou null si c'est possible.
String? checkAiFile(List<AiFile> current, String name, int size) {
  if (aiMimeType(name) == null) {
    return 'Fichier non pris en charge : choisissez une photo ou un PDF.';
  }
  if (current.length >= maxAiFiles) {
    return 'Joignez au plus $maxAiFiles fichiers.';
  }
  final total = current.fold<int>(0, (t, f) => t + f.bytes.length) + size;
  if (total > maxAiBytes) {
    return 'Fichiers trop lourds (12 Mo au plus en tout).';
  }
  return null;
}

/// Consigne donnée à l'IA.
///
/// Le nombre de questions est libre ; `null` laisse l'IA en décider.
String buildAiPrompt({
  required String exercise,
  String? chapter,
  int? questionCount = 5,
}) {
  final count = switch (questionCount) {
    null => 'autant de questions que l\'exercice le permet, corrigées',
    1 => '1 question corrigée',
    final n => '$n questions corrigées',
  };
  final countRule = questionCount == null || questionCount == 1
      ? ''
      : '\n- Donne bien les $questionCount questions, toutes différentes.';
  final chapterLine = chapter == null
      ? 'Indique le chapitre le plus proche du programme de Terminale S2 du Sénégal.'
      : 'Chapitre : $chapter.';
  return '''
Tu es professeur de mathématiques en Terminale S2 (baccalauréat sénégalais).
Transforme l'exercice ci-dessous (ou celui du fichier joint, photo ou PDF) en $count automatiquement.
$chapterLine

Règles :
- Varie les types : "qcm" (4 propositions, distracteurs plausibles issus d'erreurs fréquentes), "vrai_faux", "numerique" (valeur exacte ou décimale avec tolérance), "courte" (expression courte).
- Écris les formules en LaTeX entre \$...\$. Dans le JSON, double chaque barre oblique inverse : \\\\frac, \\\\ln, \\\\infty.
- Donne pour chaque question un corrigé détaillé et un barème en points.
- Vérifie chaque bonne réponse par un calcul.$countRule
- Réponds UNIQUEMENT avec un objet JSON valide, sans texte autour, au format suivant :

{
  "titre": "Titre court de l'exercice",
  "chapitre": "Fonctions logarithmes",
  "difficulte": 2,
  "enonce": "Énoncé commun aux questions, avec \$f(x) = \\\\ln(x)\$",
  "questions": [
    {"type": "qcm", "enonce": "...", "choix": ["...", "...", "...", "..."], "bonnes_reponses": [0], "points": 2, "corrige": "..."},
    {"type": "vrai_faux", "enonce": "...", "reponse": true, "points": 1, "corrige": "..."},
    {"type": "numerique", "enonce": "...", "valeur": 2.5, "tolerance": 0.01, "unite": "", "points": 1, "corrige": "..."},
    {"type": "courte", "enonce": "...", "reponses_acceptees": ["\\\\ln 2", "ln(2)"], "points": 1, "corrige": "..."}
  ]
}

"difficulte" vaut 1 (facile), 2 (moyen) ou 3 (difficile). "bonnes_reponses" contient les numéros des bonnes propositions, en commençant à 0.

Exercice :
$exercise
''';
}

/// Demande à coller dans la même conversation quand l'IA s'est arrêtée avant
/// la fin : elle donne les questions à partir de la [from]-ième.
String buildAiFollowUp({required int from, int? total}) {
  final which = total == null
      ? 'les questions suivantes, à partir de la question $from'
      : from >= total
      ? 'la question $total'
      : 'les questions $from à $total';
  return 'Ta réponse s\'est arrêtée trop tôt. Donne maintenant $which, sans '
      'répéter les précédentes. Réponds UNIQUEMENT avec un objet JSON valide, '
      'au même format : {"questions": [...]}.';
}

/// Même demande pour l'IA du serveur, qui ne se souvient pas de sa première
/// réponse : consigne complète et rappel des questions déjà reçues.
String buildAiNextRequest(
  String prompt, {
  required List<String> done,
  required int from,
  int? total,
}) {
  String short(String q) => q.length > 150 ? '${q.substring(0, 150)}…' : q;
  return '$prompt\nQuestions déjà données, à ne pas répéter :\n'
      '${done.map((q) => '- ${short(q)}').join('\n')}\n\n'
      '${buildAiFollowUp(from: from, total: total)}';
}

class AiImportResult {
  AiImportResult(
    this.exercise,
    this.warnings,
    this.suggestedChapter, {
    required this.received,
    required this.truncated,
  });

  final Exercise exercise;
  final List<String> warnings;

  /// Chapitre proposé par l'IA, rapproché de la liste officielle (null si inconnu).
  final Chapter? suggestedChapter;

  /// Nombre de questions données par l'IA, y compris celles ignorées.
  final int received;

  /// La réponse s'arrête en route : seules les questions complètes sont lues.
  final bool truncated;
}

/// Lit la réponse collée. [firstNumber] est le numéro de sa première question
/// (plus de 1 quand on colle une suite). Lève une [FormatException] au message compréhensible.
AiImportResult parseAiResponse(
  String raw, {
  required List<Chapter> chapters,
  required int defaultChapterId,
  int firstNumber = 1,
}) {
  final (data, truncated) = _decodeLenient(raw);
  final warnings = <String>[];

  final chapter = _matchChapter(data['chapitre']?.toString(), chapters);
  if (data['chapitre'] != null && chapter == null) {
    warnings.add(
      'Chapitre « ${data['chapitre']} » non reconnu : choisissez-le vous-même.',
    );
  }

  final rawQuestions = data['questions'];
  if (rawQuestions is! List || rawQuestions.isEmpty) {
    throw const FormatException('La réponse ne contient aucune question.');
  }

  final questions = <Question>[];
  for (final (i, rq) in rawQuestions.indexed) {
    if (rq is! Map) {
      warnings.add('Question ${firstNumber + i} ignorée : format inattendu.');
      continue;
    }
    try {
      questions.add(_parseQuestion(rq.cast<String, dynamic>()));
    } on FormatException catch (e) {
      warnings.add('Question ${firstNumber + i} ignorée : ${e.message}');
    }
  }
  if (questions.isEmpty) {
    throw const FormatException('Aucune question n\'a pu être lue.');
  }

  final difficulty = (data['difficulte'] as num?)?.toInt().clamp(1, 3) ?? 2;
  return AiImportResult(
    Exercise(
      chapterId: chapter?.id ?? defaultChapterId,
      title: (data['titre'] ?? '').toString().trim(),
      statement: (data['enonce'] ?? '').toString().trim(),
      difficulty: difficulty,
      source: 'ia',
      questions: questions,
    ),
    warnings,
    chapter,
    received: rawQuestions.length,
    truncated: truncated,
  );
}

Question _parseQuestion(Map<String, dynamic> q) {
  final type = switch (q['type']?.toString().toLowerCase()) {
    'qcm' => QuestionType.qcm,
    'vrai_faux' || 'vrai-faux' || 'vraifaux' => QuestionType.vraiFaux,
    'numerique' || 'numérique' => QuestionType.numerique,
    'courte' || 'reponse_courte' => QuestionType.courte,
    final t => throw FormatException('type « $t » inconnu'),
  };
  final prompt = (q['enonce'] ?? q['question'] ?? '').toString().trim();
  if (prompt.isEmpty) throw const FormatException('énoncé vide');

  final question = Question(
    type: type,
    prompt: prompt,
    points: (q['points'] as num?)?.toDouble() ?? 1,
    explanation: (q['corrige'] ?? '').toString().trim(),
  );
  if (question.points <= 0) question.points = 1;

  switch (type) {
    case QuestionType.qcm:
    case QuestionType.choixImage:
      final choix = (q['choix'] as List? ?? [])
          .map((c) => c.toString())
          .toList();
      if (choix.length < 2) {
        throw const FormatException('moins de 2 propositions');
      }
      question.choices = [
        for (final (i, c) in choix.indexed)
          Choice(id: String.fromCharCode(97 + i), text: c),
      ];
      final good = (q['bonnes_reponses'] as List? ?? [q['bonne_reponse']])
          .whereType<num>()
          .map((n) => n.toInt())
          .where((n) => n >= 0 && n < choix.length)
          .map((n) => String.fromCharCode(97 + n))
          .toSet();
      if (good.isEmpty) throw const FormatException('bonne réponse absente');
      question.answer = AnswerKey(choices: good);
    case QuestionType.vraiFaux:
      final r = q['reponse'];
      final value = r is bool
          ? r
          : switch (r?.toString().toLowerCase()) {
              'vrai' || 'true' => true,
              'faux' || 'false' => false,
              _ => throw const FormatException('réponse vrai/faux absente'),
            };
      question.answer = AnswerKey(boolValue: value);
    case QuestionType.numerique:
      final v = q['valeur'];
      final value = v is num
          ? v.toDouble()
          : double.tryParse('$v'.replaceAll(',', '.'));
      if (value == null) {
        throw const FormatException('valeur numérique absente');
      }
      question.answer = AnswerKey(
        number: value,
        tolerance: (q['tolerance'] as num?)?.toDouble().abs() ?? 0,
      );
      final unit = (q['unite'] ?? '').toString().trim();
      question.unit = unit.isEmpty ? null : unit;
    case QuestionType.courte:
      final accepted = (q['reponses_acceptees'] as List? ?? [q['reponse']])
          .where((a) => a != null && a.toString().trim().isNotEmpty)
          .map((a) => a.toString())
          .toList();
      if (accepted.isEmpty) {
        throw const FormatException('réponse attendue absente');
      }
      question.answer = AnswerKey(accepted: accepted);
  }
  return question;
}

/// Décode le JSON en tolérant les défauts fréquents des IA : bloc ```json,
/// texte autour de l'objet, barres obliques inverses LaTeX non doublées.
/// Le second résultat est vrai si la réponse était coupée avant la fin.
(Map<String, dynamic>, bool) _decodeLenient(String raw) {
  var text = raw.trim();
  final start = text.indexOf('{');
  final end = text.lastIndexOf('}');
  if (start < 0 || end <= start) {
    throw const FormatException(
      'Aucun objet JSON trouvé. Collez toute la réponse de l\'IA.',
    );
  }
  final whole = _tryDecode(repairLatexEscapes(text.substring(start, end + 1)));
  if (whole != null) return (whole, false);
  final closed = _closeTruncated(repairLatexEscapes(text.substring(start)));
  final partial = closed == null ? null : _tryDecode(closed);
  if (partial != null) return (partial, true);
  throw const FormatException(
    'La réponse n\'est pas un JSON valide. Demandez à l\'IA de répondre '
    'uniquement avec le JSON, puis recollez-le.',
  );
}

Map<String, dynamic>? _tryDecode(String text) {
  try {
    final decoded = jsonDecode(text);
    return decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// Une longue réponse peut s'arrêter en plein milieu : garde tout jusqu'à la
/// dernière question complète et referme le JSON. Rend null si le texte n'est
/// pas coupé ou si aucune question n'est complète.
String? _closeTruncated(String text) {
  final open = <String>[];
  var inString = false;
  int? cut;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (inString) {
      if (c == r'\') {
        i++;
      } else if (c == '"') {
        inString = false;
      }
      continue;
    }
    switch (c) {
      case '"':
        inString = true;
      case '{' || '[':
        open.add(c);
      case '}' || ']':
        if (open.isEmpty) return null;
        open.removeLast();
        if (open.isEmpty) return null; // objet refermé : pas une coupure
        // Fin d'un objet de la liste « questions ».
        if (c == '}' && open.length == 2 && open.last == '[') cut = i + 1;
    }
  }
  return cut == null ? null : '${text.substring(0, cut)}]}';
}

/// Commandes LaTeX qui commencent comme un échappement JSON (\b, \f, \n, \r, \t).
const _latexCommands = {
  'bar',
  'beta',
  'big',
  'bigl',
  'bigr',
  'binom',
  'bmod',
  'boxed',
  'frac',
  'forall',
  'flat',
  'nu',
  'ne',
  'neq',
  'nabla',
  'not',
  'notin',
  'ni',
  'newline',
  'neg',
  'nmid',
  'right',
  'rho',
  'rangle',
  'rbrace',
  'rceil',
  'rfloor',
  'rightarrow',
  'Rightarrow',
  'times',
  'tau',
  'theta',
  'to',
  'tan',
  'tanh',
  'text',
  'textbf',
  'top',
  'triangle',
  'tfrac',
  'therefore',
};

/// Double les barres obliques inverses qui ne forment pas un échappement JSON
/// voulu (ex. `\ln`, `\frac`), sans toucher à celles déjà doublées.
String repairLatexEscapes(String s) {
  final out = StringBuffer();
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (c != r'\' || i + 1 >= s.length) {
      out.write(c);
      i++;
      continue;
    }
    final next = s[i + 1];
    if (next == r'\' || next == '"' || next == '/') {
      out.write(c + next);
      i += 2;
      continue;
    }
    if (next == 'u' &&
        RegExp(r'^[0-9a-fA-F]{4}').hasMatch(s.substring(i + 2))) {
      out.write(c);
      i++;
      continue;
    }
    if ('bfnrt'.contains(next)) {
      final word = RegExp(r'^[a-zA-Z]+')
          .firstMatch(s.substring(i + 1))!
          .group(0)!;
      if (!_latexCommands.contains(word)) {
        out.write(c + next); // vrai échappement JSON (\n…)
        i += 2;
        continue;
      }
    }
    out.write(r'\\');
    i++;
  }
  return out.toString();
}

Chapter? _matchChapter(String? name, List<Chapter> chapters) {
  if (name == null || name.trim().isEmpty) return null;
  String norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[àâ]'), 'a')
      .replaceAll(RegExp('[îï]'), 'i')
      .replaceAll(RegExp('[ôö]'), 'o')
      .replaceAll(RegExp('[ûü]'), 'u')
      .replaceAll(RegExp(r'[^a-z ]'), ' ');
  final n = norm(name);
  for (final c in chapters) {
    if (norm(c.title) == n) return c;
  }
  // Mots significatifs en commun (logarithme, exponentielle, complexes…).
  final words = n.split(' ').where((w) => w.length > 4).toSet();
  Chapter? best;
  var bestScore = 0;
  for (final c in chapters.where((c) => !c.isNone)) {
    final cw = norm(c.title).split(' ').where((w) => w.length > 4);
    final score = cw
        .where((w) => words.any((x) => x.startsWith(w.substring(0, 5))))
        .length;
    if (score > bestScore) {
      best = c;
      bestScore = score;
    }
  }
  return best;
}
