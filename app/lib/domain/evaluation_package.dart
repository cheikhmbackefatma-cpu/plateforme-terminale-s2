import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import 'exercise.dart';
import 'paper.dart';

/// Paquet d'une évaluation téléchargé par l'élève avant l'épreuve.
///
/// Il contient les énoncés et les images, mais AUCUNE bonne réponse ni corrigé.
/// Il est chiffré (AES-256-GCM) avec une clé dérivée de la clé d'accès
/// (PBKDF2-HMAC-SHA256) : sans la clé d'accès, impossible de lire les sujets.
class EvaluationPackage {
  EvaluationPackage({
    required this.evaluationId,
    required this.title,
    required this.durationMinutes,
    required this.closesAt,
    required this.shuffle,
    required this.networkRule,
    required this.exercises,
    Map<String, String>? images,
    this.paperPoints = 0,
    List<RubricCriterion>? rubric,
  }) : images = images ?? {},
       rubric = rubric ?? [];

  final String evaluationId;
  final String title;
  final int durationMinutes;
  final DateTime closesAt;
  final bool shuffle;
  final String networkRule;
  final List<Exercise> exercises;

  /// Images des énoncés, en base64, par chemin : disponibles hors ligne.
  final Map<String, String> images;

  /// Partie rédigée sur papier (étude de fonction), photographiée à la fin.
  final double paperPoints;
  final List<RubricCriterion> rubric;

  bool get hasPaper => paperPoints > 0;

  List<Question> get questions => [for (final e in exercises) ...e.questions];

  Map<String, dynamic> toJson() => {
    'evaluation_id': evaluationId,
    'title': title,
    'duration_minutes': durationMinutes,
    'closes_at': closesAt.toUtc().toIso8601String(),
    'shuffle': shuffle,
    'network_rule': networkRule,
    'images': images,
    'paper_points': paperPoints,
    'rubric': rubric.map((r) => r.toJson()).toList(),
    'exercises': [
      for (final e in exercises)
        {
          'id': e.id,
          'chapter_id': e.chapterId,
          'title': e.title,
          'statement': e.statement,
          'images': e.images,
          'questions': [
            for (final q in e.questions)
              {
                'id': q.id,
                'type': q.type.db,
                'prompt': q.prompt,
                'choices': q.choices.map((c) => c.toJson()).toList(),
                'unit': q.unit,
                'points': q.points,
                // volontairement : ni 'answer' ni 'explanation'
              },
          ],
        },
    ],
  };

  factory EvaluationPackage.fromJson(Map<String, dynamic> j) =>
      EvaluationPackage(
        evaluationId: j['evaluation_id'] as String,
        title: j['title'] as String,
        durationMinutes: j['duration_minutes'] as int,
        closesAt: DateTime.parse(j['closes_at'] as String),
        shuffle: j['shuffle'] as bool? ?? false,
        networkRule: j['network_rule'] as String? ?? 'soumettre',
        images: (j['images'] as Map? ?? {}).cast<String, String>(),
        paperPoints: (j['paper_points'] as num?)?.toDouble() ?? 0,
        rubric: [
          for (final r in j['rubric'] as List? ?? [])
            RubricCriterion.fromJson(r as Map<String, dynamic>),
        ],
        exercises: [
          for (final e in j['exercises'] as List)
            Exercise.fromJson({
              ...(e as Map<String, dynamic>),
              'questions': [
                for (final (i, q) in (e['questions'] as List).indexed)
                  {...(q as Map<String, dynamic>), 'position': i},
              ],
            }),
        ],
      );
}

class WrongAccessCode implements Exception {
  const WrongAccessCode();

  @override
  String toString() => 'Clé d\'accès incorrecte';
}

/// Clé d'accès : majuscules, sans espaces (l'élève peut taper « k7m3 px9a »).
String normalizeAccessCode(String code) =>
    code.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');

/// Clé d'accès de 8 caractères sans caractères ambigus.
String generateAccessCode([Random? random]) {
  const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final r = random ?? Random.secure();
  return List.generate(8, (_) => alphabet[r.nextInt(alphabet.length)]).join();
}

const _iterations = 20000;
final _cipher = AesGcm.with256bits();

Future<SecretKey> _deriveKey(String code, List<int> salt) => Pbkdf2(
  macAlgorithm: Hmac.sha256(),
  iterations: _iterations,
  bits: 256,
).deriveKeyFromPassword(password: normalizeAccessCode(code), nonce: salt);

List<int> _randomBytes(int n) {
  final r = Random.secure();
  return List.generate(n, (_) => r.nextInt(256));
}

/// Chiffre le paquet (fait par l'app du prof à la publication).
Future<String> encryptPackage(EvaluationPackage p, String accessCode) async {
  final salt = _randomBytes(16);
  final key = await _deriveKey(accessCode, salt);
  final clear = utf8.encode(jsonEncode(p.toJson()));
  final box = await _cipher.encrypt(clear, secretKey: key);
  return jsonEncode({
    'v': 1,
    'kdf': 'pbkdf2-sha256',
    'iter': _iterations,
    'salt': base64Encode(salt),
    'nonce': base64Encode(box.nonce),
    'ct': base64Encode(box.cipherText),
    'mac': base64Encode(box.mac.bytes),
  });
}

/// Déchiffre le paquet sur l'appareil de l'élève, sans réseau.
/// Lève [WrongAccessCode] si la clé est fausse.
Future<EvaluationPackage> decryptPackage(
  String envelope,
  String accessCode,
) async {
  final env = jsonDecode(envelope) as Map<String, dynamic>;
  final key = await _deriveKey(accessCode, base64Decode(env['salt'] as String));
  final box = SecretBox(
    base64Decode(env['ct'] as String),
    nonce: base64Decode(env['nonce'] as String),
    mac: Mac(base64Decode(env['mac'] as String)),
  );
  try {
    final clear = await _cipher.decrypt(box, secretKey: key);
    return EvaluationPackage.fromJson(
      jsonDecode(utf8.decode(clear)) as Map<String, dynamic>,
    );
  } on SecretBoxAuthenticationError {
    throw const WrongAccessCode();
  }
}
