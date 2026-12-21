import 'dart:math';

import 'exercise.dart';

enum AttemptStatus { enCours, aEnvoyer, envoyee }

/// Incident pendant une épreuve (réseau réactivé, sortie de l'app…), étape 4.
class Incident {
  const Incident(this.type, this.at, {this.seconds = 0});

  final String type;
  final DateTime at;
  final int seconds;

  Map<String, dynamic> toJson() => {
    'type': type,
    'at': at.toUtc().toIso8601String(),
    'seconds': seconds,
  };

  factory Incident.fromJson(Map<String, dynamic> j) => Incident(
    j['type'] as String,
    DateTime.parse(j['at'] as String),
    seconds: j['seconds'] as int? ?? 0,
  );
}

/// Copie d'un élève, enregistrée sur l'appareil à chaque réponse.
class LocalAttempt {
  LocalAttempt({
    required this.id,
    required this.evaluationId,
    required this.startedAt,
    required this.durationMinutes,
    required this.questionOrder,
    Map<String, Object?>? responses,
    List<Incident>? incidents,
    this.elapsedSeconds = 0,
    this.submittedAt,
    this.submitReason = 'eleve',
    this.status = AttemptStatus.enCours,
    this.note20,
    this.autoScore,
    this.autoTotal,
    this.syncError,
    this.paperPages,
    this.paperCapturedAt,
    this.paperUploaded = false,
    this.reopenRound = 0,
    this.bonusSeconds = 0,
    this.clockStart,
  }) : responses = responses ?? {},
       incidents = incidents ?? [];

  final String id;
  final String evaluationId;
  final DateTime startedAt;
  final int durationMinutes;

  /// Ordre des questions pour cet élève (mélangé si l'évaluation le demande).
  final List<String> questionOrder;

  /// Réponses par identifiant de question.
  final Map<String, Object?> responses;
  final List<Incident> incidents;

  /// Temps écoulé mesuré par l'app (protège contre un changement d'heure).
  int elapsedSeconds;
  DateTime? submittedAt;
  String submitReason;
  AttemptStatus status;
  double? note20;
  double? autoScore;
  double? autoTotal;
  String? syncError;

  /// Partie papier : nombre de pages photographiées (PDF gardé à part sur
  /// l'appareil), heure des photos, envoi effectué.
  int? paperPages;
  DateTime? paperCapturedAt;
  bool paperUploaded;

  bool get paperPending => paperPages != null && !paperUploaded;

  /// Copie renvoyée par le prof : numéro du renvoi repris (0 = jamais),
  /// temps ajouté (ou retiré) à la durée, et nouveau départ de l'horloge murale.
  int reopenRound;
  int bonusSeconds;
  DateTime? clockStart;

  /// Reprise d'une copie renvoyée par le prof : l'élève retrouve ses réponses
  /// et dispose exactement de [minutes] minutes à partir de maintenant.
  void reopen({
    required int round,
    required int minutes,
    required DateTime now,
  }) {
    status = AttemptStatus.enCours;
    submittedAt = null;
    note20 = null;
    autoScore = null;
    autoTotal = null;
    syncError = null;
    reopenRound = round;
    clockStart = now.subtract(Duration(seconds: elapsedSeconds));
    bonusSeconds = elapsedSeconds + minutes * 60 - durationMinutes * 60;
    incidents.add(Incident('rouverte', now, seconds: minutes * 60));
  }

  /// Délai entre la fin de l'épreuve et la prise des photos, montré au prof.
  int? get paperDelaySeconds => paperCapturedAt == null || submittedAt == null
      ? null
      : paperCapturedAt!.difference(submittedAt!).inSeconds;

  int get durationSeconds => durationMinutes * 60 + bonusSeconds;

  /// Secondes restantes : on garde le plus grand des deux temps écoulés
  /// (horloge murale et chronomètre de l'app).
  int remainingSeconds(DateTime now) {
    final wall = now.difference(clockStart ?? startedAt).inSeconds;
    final used = max(wall, elapsedSeconds);
    return max(0, durationSeconds - used);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'evaluation_id': evaluationId,
    'started_at': startedAt.toUtc().toIso8601String(),
    'duration_minutes': durationMinutes,
    'question_order': questionOrder,
    'responses': encodeResponses(responses),
    'incidents': incidents.map((i) => i.toJson()).toList(),
    'elapsed_seconds': elapsedSeconds,
    'submitted_at': submittedAt?.toUtc().toIso8601String(),
    'submit_reason': submitReason,
    'status': status.name,
    'note20': note20,
    'auto_score': autoScore,
    'auto_total': autoTotal,
    'sync_error': syncError,
    'paper_pages': paperPages,
    'paper_captured_at': paperCapturedAt?.toUtc().toIso8601String(),
    'paper_uploaded': paperUploaded,
    'reopen_round': reopenRound,
    'bonus_seconds': bonusSeconds,
    'clock_start': clockStart?.toUtc().toIso8601String(),
  };

  factory LocalAttempt.fromJson(Map<String, dynamic> j) => LocalAttempt(
    id: j['id'] as String,
    evaluationId: j['evaluation_id'] as String,
    startedAt: DateTime.parse(j['started_at'] as String),
    durationMinutes: j['duration_minutes'] as int,
    questionOrder: (j['question_order'] as List).cast<String>(),
    responses: decodeResponses(j['responses'] as Map<String, dynamic>? ?? {}),
    incidents: [
      for (final i in j['incidents'] as List? ?? [])
        Incident.fromJson(i as Map<String, dynamic>),
    ],
    elapsedSeconds: j['elapsed_seconds'] as int? ?? 0,
    submittedAt: j['submitted_at'] == null
        ? null
        : DateTime.parse(j['submitted_at'] as String),
    submitReason: j['submit_reason'] as String? ?? 'eleve',
    status: AttemptStatus.values.byName(j['status'] as String? ?? 'enCours'),
    note20: (j['note20'] as num?)?.toDouble(),
    autoScore: (j['auto_score'] as num?)?.toDouble(),
    autoTotal: (j['auto_total'] as num?)?.toDouble(),
    syncError: j['sync_error'] as String?,
    paperPages: j['paper_pages'] as int?,
    paperCapturedAt: j['paper_captured_at'] == null
        ? null
        : DateTime.parse(j['paper_captured_at'] as String),
    paperUploaded: j['paper_uploaded'] as bool? ?? false,
    reopenRound: j['reopen_round'] as int? ?? 0,
    bonusSeconds: j['bonus_seconds'] as int? ?? 0,
    clockStart: j['clock_start'] == null
        ? null
        : DateTime.parse(j['clock_start'] as String),
  );

  /// Données envoyées au serveur (fonction submit_attempt).
  Map<String, dynamic> toSubmission() => {
    'id': id,
    'evaluation_id': evaluationId,
    'started_at': startedAt.toUtc().toIso8601String(),
    'submitted_at': (submittedAt ?? DateTime.now()).toUtc().toIso8601String(),
    'elapsed_seconds': elapsedSeconds,
    'responses': encodeResponses(responses),
    'incidents': incidents.map((i) => i.toJson()).toList(),
    'submit_reason': submitReason,
    if (reopenRound > 0) 'reopen_round': reopenRound,
  };
}

/// Les ensembles (QCM) deviennent des listes triées pour le JSON.
Map<String, Object?> encodeResponses(Map<String, Object?> r) => {
  for (final e in r.entries)
    if (e.value != null)
      e.key: e.value is Set ? ((e.value as Set).toList()..sort()) : e.value,
};

Map<String, Object?> decodeResponses(Map<String, dynamic> r) => {
  for (final e in r.entries)
    e.key: e.value is List ? {...(e.value as List).cast<String>()} : e.value,
};

/// Ordre des questions propre à chaque élève, stable pour une même copie.
/// On mélange l'ordre des exercices, puis l'ordre des questions dans chacun
/// (les questions d'un même énoncé restent ensemble).
List<String> buildQuestionOrder(
  List<Exercise> exercises, {
  required bool shuffle,
  required String seed,
}) {
  if (!shuffle) {
    return [for (final e in exercises) ...e.questions.map((q) => q.id!)];
  }
  final rnd = Random(stableHash(seed));
  final ex = [...exercises]..shuffle(rnd);
  return [
    for (final e in ex) ...([...e.questions]..shuffle(rnd)).map((q) => q.id!),
  ];
}

/// Mélange des propositions d'un QCM, stable pour une même copie.
List<Choice> shuffledChoices(Question q, String seed) =>
    [...q.choices]..shuffle(Random(stableHash('$seed${q.id}')));

/// Empreinte FNV-1a sur 31 bits, identique sur toutes les plateformes et à
/// chaque lancement (String.hashCode ne le garantit pas).
int stableHash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    // h * 0x01000193 découpé pour rester exact en JavaScript (web).
    h = (((h << 24) & 0x7fffffff) + h * 0x193) & 0x7fffffff;
  }
  return h;
}
