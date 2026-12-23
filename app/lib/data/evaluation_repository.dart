import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/erreurs.dart';
import '../domain/attempt.dart';
import '../domain/evaluation_package.dart';
import '../domain/exercise.dart';
import '../domain/paper.dart';
import 'exercise_repository.dart';
import 'local/local_store.dart';

class EvaluationInfo {
  const EvaluationInfo({
    required this.id,
    required this.classId,
    required this.title,
    required this.kind,
    required this.durationMinutes,
    required this.opensAt,
    required this.closesAt,
    required this.shuffle,
    required this.maxAttempts,
    required this.networkRule,
    this.packageSize,
    this.publishedAt,
    this.withdrawnAt,
    this.paperPoints = 0,
    this.rubric = const [],
  });

  final String id;
  final String classId;
  final String title;
  final String kind;
  final int durationMinutes;
  final DateTime opensAt;
  final DateTime closesAt;
  final bool shuffle;
  final int maxAttempts;
  final String networkRule;
  final int? packageSize;
  final DateTime? publishedAt;

  /// Retirée de la publication par le prof (copies et notes gardées).
  final DateTime? withdrawnAt;
  final double paperPoints;
  final List<RubricCriterion> rubric;

  bool get hasPaper => paperPoints > 0;
  bool get published => publishedAt != null;
  bool get withdrawn => withdrawnAt != null;
  bool isOpen(DateTime now) => now.isAfter(opensAt) && now.isBefore(closesAt);
  bool isClosed(DateTime now) => now.isAfter(closesAt);

  static const columns =
      'id, class_id, title, kind, duration_minutes, opens_at, closes_at, '
      'shuffle, max_attempts, network_rule, package_size, published_at, '
      'paper_points, rubric';

  factory EvaluationInfo.fromJson(Map<String, dynamic> j) => EvaluationInfo(
    id: j['id'] as String,
    classId: j['class_id'] as String,
    title: j['title'] as String,
    kind: j['kind'] as String? ?? 'evaluation',
    durationMinutes: j['duration_minutes'] as int,
    opensAt: DateTime.parse(j['opens_at'] as String).toLocal(),
    closesAt: DateTime.parse(j['closes_at'] as String).toLocal(),
    shuffle: j['shuffle'] as bool? ?? true,
    maxAttempts: j['max_attempts'] as int? ?? 1,
    networkRule: j['network_rule'] as String? ?? 'soumettre',
    packageSize: j['package_size'] as int?,
    publishedAt: j['published_at'] == null
        ? null
        : DateTime.parse(j['published_at'] as String).toLocal(),
    withdrawnAt: j['withdrawn_at'] == null
        ? null
        : DateTime.parse(j['withdrawn_at'] as String).toLocal(),
    paperPoints: (j['paper_points'] as num?)?.toDouble() ?? 0,
    rubric: [
      for (final r in j['rubric'] as List? ?? [])
        RubricCriterion.fromJson(r as Map<String, dynamic>),
    ],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'class_id': classId,
    'title': title,
    'kind': kind,
    'duration_minutes': durationMinutes,
    'opens_at': opensAt.toUtc().toIso8601String(),
    'closes_at': closesAt.toUtc().toIso8601String(),
    'shuffle': shuffle,
    'max_attempts': maxAttempts,
    'network_rule': networkRule,
    'package_size': packageSize,
    'published_at': publishedAt?.toUtc().toIso8601String(),
    'paper_points': paperPoints,
  };
}

/// Copie reçue par le serveur, vue par le prof ou l'élève.
class AttemptRow {
  const AttemptRow({
    required this.id,
    required this.evaluationId,
    required this.studentId,
    required this.studentName,
    required this.submittedAt,
    required this.note20,
    required this.late,
    required this.submitReason,
    required this.incidents,
    required this.elapsedSeconds,
    this.startedAt,
    this.autoScore,
    this.autoTotal,
    this.paperStatus = 'aucune',
    this.paperPath,
    this.paperPages,
    this.paperDelaySeconds,
    this.paperScore,
    this.paperRubric = const {},
    this.paperAnnotations = const [],
    this.paperComment,
  });

  final String id;
  final String evaluationId;
  final String studentId;
  final String studentName;
  final DateTime submittedAt;
  final double? note20;
  final bool late;
  final String submitReason;
  final List<Incident> incidents;
  final int elapsedSeconds;
  final DateTime? startedAt;

  /// Temps passé sur l'épreuve. Le chronomètre de l'app ([elapsedSeconds])
  /// n'avance pas quand le téléphone est en veille ou l'app fermée : comme
  /// pendant l'épreuve, on retient l'horloge si elle compte davantage, sans
  /// dépasser la durée prévue. Après un renvoi, l'horloge ne compte que
  /// depuis la reprise.
  int workedSeconds(int durationMinutes) {
    final from =
        incidents.where((i) => i.type == 'rouverte').lastOrNull?.at ??
        startedAt;
    if (from == null) return elapsedSeconds;
    final wall = min(
      submittedAt.difference(from).inSeconds,
      durationMinutes * 60,
    );
    return max(wall, elapsedSeconds);
  }

  final double? autoScore;
  final double? autoTotal;

  /// aucune, attendue, recue, corrigee
  final String paperStatus;
  final String? paperPath;
  final int? paperPages;
  final int? paperDelaySeconds;
  final double? paperScore;
  final Map<String, double> paperRubric;
  final List<({int page, String text})> paperAnnotations;
  final String? paperComment;

  static const columns =
      'id, evaluation_id, student_id, started_at, submitted_at, note20, late, submit_reason, '
      'incidents, elapsed_seconds, auto_score, auto_total, paper_status, paper_path, '
      'paper_pages, paper_delay_seconds, paper_score, paper_rubric, '
      'paper_annotations, paper_comment, profiles(full_name)';

  factory AttemptRow.fromJson(Map<String, dynamic> j) => AttemptRow(
    id: j['id'] as String,
    evaluationId: j['evaluation_id'] as String,
    studentId: j['student_id'] as String,
    studentName: (j['profiles'] as Map?)?['full_name'] as String? ?? '',
    submittedAt: DateTime.parse(j['submitted_at'] as String).toLocal(),
    note20: (j['note20'] as num?)?.toDouble(),
    late: j['late'] as bool? ?? false,
    submitReason: j['submit_reason'] as String? ?? 'eleve',
    incidents: [
      for (final i in j['incidents'] as List? ?? [])
        Incident.fromJson(i as Map<String, dynamic>),
    ],
    elapsedSeconds: j['elapsed_seconds'] as int? ?? 0,
    startedAt: j['started_at'] == null
        ? null
        : DateTime.parse(j['started_at'] as String).toLocal(),
    autoScore: (j['auto_score'] as num?)?.toDouble(),
    autoTotal: (j['auto_total'] as num?)?.toDouble(),
    paperStatus: j['paper_status'] as String? ?? 'aucune',
    paperPath: j['paper_path'] as String?,
    paperPages: j['paper_pages'] as int?,
    paperDelaySeconds: j['paper_delay_seconds'] as int?,
    paperScore: (j['paper_score'] as num?)?.toDouble(),
    paperRubric: {
      for (final e in (j['paper_rubric'] as Map? ?? {}).entries)
        e.key as String: (e.value as num).toDouble(),
    },
    paperAnnotations: [
      for (final a in j['paper_annotations'] as List? ?? [])
        (page: (a as Map)['page'] as int, text: a['text'] as String),
    ],
    paperComment: j['paper_comment'] as String?,
  );
}

/// Copie renvoyée par le prof pour que l'élève continue son devoir.
class ReopenInfo {
  const ReopenInfo({
    required this.attemptId,
    required this.count,
    required this.open,
    this.minutes,
    this.reopenedAt,
  });

  final String attemptId;

  /// Nombre de renvois (le numéro du dernier).
  final int count;

  /// Renvoyée et pas encore rendue à nouveau.
  final bool open;
  final int? minutes;
  final DateTime? reopenedAt;

  /// L'appareil n'a pas encore repris ce renvoi.
  bool pendingFor(LocalAttempt? local) =>
      open && (local == null || local.reopenRound < count);

  static const columns =
      'id, reopen_count, reopen_open, reopen_minutes, reopened_at';

  factory ReopenInfo.fromJson(Map<String, dynamic> j) => ReopenInfo(
    attemptId: j['id'] as String,
    count: j['reopen_count'] as int? ?? 0,
    open: j['reopen_open'] as bool? ?? false,
    minutes: j['reopen_minutes'] as int?,
    reopenedAt: j['reopened_at'] == null
        ? null
        : DateTime.parse(j['reopened_at'] as String).toLocal(),
  );
}

/// Temps proposé au prof pour une copie renvoyée : ce qui restait à l'élève
/// quand il a rendu, au moins 5 minutes.
int suggestedReopenMinutes(int durationMinutes, int elapsedSeconds) {
  final left = (durationMinutes * 60 - elapsedSeconds) / 60;
  return left.ceil().clamp(5, 600);
}

/// Ligne du corrigé d'une copie.
class CorrectionRow {
  CorrectionRow(this.question, this.response, this.correct);

  final Question question;
  final Object? response;
  final bool correct;
}

class EvaluationRepository {
  EvaluationRepository(this._client, this._store, this._exercises);

  final SupabaseClient _client;
  final LocalStore _store;
  final ExerciseRepository _exercises;

  LocalStore get store => _store;

  // ------------------------------------------------------------------ prof
  Future<List<EvaluationInfo>> listAll() async {
    final rows = await _withWithdrawal(
      (columns) => _client
          .from('evaluations')
          .select(columns)
          .order('opens_at', ascending: false),
    );
    return rows.map(EvaluationInfo.fromJson).toList();
  }

  Future<EvaluationInfo> get(String id) async => EvaluationInfo.fromJson(
    await _withWithdrawal(
      (columns) =>
          _client.from('evaluations').select(columns).eq('id', id).single(),
    ),
  );

  /// Lit aussi la date de retrait, sauf si la base n'a pas encore la colonne :
  /// l'app reste utilisable avant la mise à jour SQL.
  Future<T> _withWithdrawal<T>(
    PostgrestBuilder<T, dynamic, dynamic> Function(String columns) query,
  ) async {
    try {
      return await query('${EvaluationInfo.columns}, withdrawn_at');
    } on PostgrestException catch (e) {
      if (e.code != '42703') rethrow; // colonne inconnue
      return await query(EvaluationInfo.columns);
    }
  }

  Future<String?> accessCode(String id) async => await _client.rpc(
    'evaluation_access_code',
    params: {'p_evaluation_id': id},
  ) as String?;

  /// Questions déjà choisies pour une évaluation (identifiants d'exercices).
  Future<List<String>> exerciseIds(String evaluationId) async {
    final rows = await _client
        .from('evaluation_questions')
        .select('exercise_id, position')
        .eq('evaluation_id', evaluationId)
        .order('position');
    final ids = <String>[];
    for (final r in rows) {
      final id = r['exercise_id'] as String;
      if (!ids.contains(id)) ids.add(id);
    }
    return ids;
  }

  Future<String> save({
    String? id,
    required String classId,
    required String title,
    required String kind,
    required int durationMinutes,
    required DateTime opensAt,
    required DateTime closesAt,
    required bool shuffle,
    required String networkRule,
    required String accessCode,
    double paperPoints = 0,
    List<RubricCriterion> rubric = const [],
  }) async {
    final data = {
      'paper_points': paperPoints,
      'rubric': rubric.map((r) => r.toJson()).toList(),
      'class_id': classId,
      'title': title.trim(),
      'kind': kind,
      'duration_minutes': durationMinutes,
      'opens_at': opensAt.toUtc().toIso8601String(),
      'closes_at': closesAt.toUtc().toIso8601String(),
      'shuffle': shuffle,
      'network_rule': networkRule,
      'access_code': normalizeAccessCode(accessCode),
    };
    if (id == null) {
      final row = await _client
          .from('evaluations')
          .insert(data)
          .select('id')
          .single();
      return row['id'] as String;
    }
    await _client.from('evaluations').update(data).eq('id', id);
    return id;
  }

  /// Construit le paquet (énoncés + images, sans corrigés), le chiffre avec la
  /// clé d'accès et le publie avec la liste des questions.
  Future<int> publish(
    EvaluationInfo e,
    List<String> exerciseIds,
    String accessCode,
  ) async {
    final exercises = [for (final id in exerciseIds) await _exercises.load(id)];
    final images = <String, String>{};
    for (final ex in exercises) {
      for (final path in [
        ...ex.images,
        for (final q in ex.questions)
          for (final c in q.choices) ?c.image,
      ]) {
        images[path] = base64Encode(await _exercises.image(path));
      }
    }
    final package = EvaluationPackage(
      evaluationId: e.id,
      title: e.title,
      durationMinutes: e.durationMinutes,
      closesAt: e.closesAt,
      shuffle: e.shuffle,
      networkRule: e.networkRule,
      exercises: exercises,
      images: images,
      paperPoints: e.paperPoints,
      rubric: e.rubric,
    );
    final envelope = await encryptPackage(package, accessCode);
    await _client.rpc(
      'publish_evaluation',
      params: {
        'p_evaluation_id': e.id,
        'p_questions': [
          for (final ex in exercises)
            for (final q in ex.questions)
              {'question_id': q.id, 'exercise_id': ex.id, 'points': q.points},
        ],
        'p_package': envelope,
      },
    );
    return envelope.length;
  }

  /// Prévient les élèves de la classe (notification « Nouveau devoir »).
  /// Renvoie false si les notifications ne sont pas installées sur le serveur.
  /// Demande à notify-class une notification d'essai pour ce compte.
  /// Renvoie la réponse du serveur ; lève FunctionException en cas d'échec.
  Future<Object?> requestTestNotification() async {
    final res = await _client.functions.invoke(
      'notify-class',
      body: {'test': true},
    );
    return res.data;
  }

  /// Envoie la notification « Nouveau devoir » à la classe. Renvoie `null` si
  /// elle est partie, sinon la raison de l'échec (affichée au prof).
  Future<String?> notifyStudents(String evaluationId) async {
    try {
      final res = await _client.functions.invoke(
        'notify-class',
        body: {'evaluation_id': evaluationId},
      );
      if (res.status != 200) return 'réponse ${res.status} du serveur.';
      return wrongFirebaseProject(res.data);
    } catch (e) {
      return notifyErrorMessage(e);
    }
  }


  /// Retire une évaluation publiée : elle n'est plus proposée aux élèves qui
  /// ne l'ont pas faite. Les copies et les notes sont gardées.
  Future<void> withdraw(String id) =>
      _client.rpc('withdraw_evaluation', params: {'p_evaluation_id': id});

  /// Remet une évaluation retirée en publication. Sans copie reçue, le sujet
  /// est refait avec les réglages actuels ; sinon il reste celui des copies.
  Future<void> restore(EvaluationInfo e) async {
    if (await hasAttempts(e.id)) {
      await _client.rpc(
        'restore_evaluation',
        params: {'p_evaluation_id': e.id},
      );
      return;
    }
    final code = await accessCode(e.id);
    if (code == null) throw Exception('Clé d\'accès introuvable');
    await publish(e, await exerciseIds(e.id), code);
  }

  Future<bool> hasAttempts(String evaluationId) async =>
      (await _client
              .from('attempts')
              .select('id')
              .eq('evaluation_id', evaluationId)
              .limit(1))
          .isNotEmpty;

  Future<void> delete(String id) =>
      _client.from('evaluations').delete().eq('id', id);

  Future<AttemptRow> attempt(String id) async => AttemptRow.fromJson(
    await _client
        .from('attempts')
        .select(AttemptRow.columns)
        .eq('id', id)
        .single(),
  );

  Future<Uint8List> paperPdf(String path) =>
      _client.storage.from('copies').download(path);

  /// Copie annotée par le prof (null si aucune, ou si la base n'a pas
  /// encore la colonne : l'app reste utilisable avant la mise à jour SQL).
  Future<String?> correctedCopyPath(String attemptId) async {
    try {
      final row = await _client
          .from('attempts')
          .select('paper_corrected_path')
          .eq('id', attemptId)
          .single();
      return row['paper_corrected_path'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Range la copie annotée dans le dossier de l'élève et la lui rend.
  Future<void> saveCorrectedCopy(AttemptRow a, Uint8List pdf) async {
    final path = '${a.studentId}/${a.id}-corrigee.pdf';
    await _client.storage
        .from('copies')
        .uploadBinary(
          path,
          pdf,
          fileOptions: const FileOptions(
            contentType: 'application/pdf',
            upsert: true,
            cacheControl: '0',
          ),
        );
    await _client.rpc(
      'set_corrected_copy',
      params: {'p_attempt_id': a.id, 'p_path': path},
    );
  }

  Future<double?> gradePaper(
    String attemptId, {
    required Map<String, double> rubric,
    required List<({int page, String text})> annotations,
    required String comment,
  }) async {
    final note = await _client.rpc(
      'grade_paper',
      params: {
        'p_attempt_id': attemptId,
        'p_rubric': rubric,
        'p_annotations': [
          for (final a in annotations) {'page': a.page, 'text': a.text},
        ],
        'p_comment': comment,
      },
    );
    return (note as num?)?.toDouble();
  }

  Future<List<AttemptRow>> attempts({String? evaluationId}) async {
    // Le serveur donne 1000 lignes au plus par demande : on lit par pages
    // pour ne perdre aucune copie en cours d'année.
    const page = 1000;
    final all = <AttemptRow>[];
    while (true) {
      var q = _client.from('attempts').select(AttemptRow.columns);
      if (evaluationId != null) q = q.eq('evaluation_id', evaluationId);
      final rows = await q
          .order('submitted_at')
          .order('id')
          .range(all.length, all.length + page - 1);
      all.addAll(rows.map(AttemptRow.fromJson));
      if (rows.length < page) return all;
    }
  }

  /// Copies renvoyées par le prof et pas encore rendues à nouveau.
  /// Vide si la base n'a pas encore la mise à jour SQL.
  Future<Set<String>> openReopens() async {
    try {
      final rows = await _client
          .from('attempts')
          .select('id')
          .eq('reopen_open', true);
      return {for (final r in rows) r['id'] as String};
    } on PostgrestException {
      return {};
    }
  }

  /// Renvois de copies (vide si la base n'a pas encore la mise à jour SQL).
  /// Côté élève, la dernière liste est gardée pour l'ouvrir hors ligne.
  Future<Map<String, ReopenInfo>> reopenInfos({String? evaluationId}) async {
    try {
      var q = _client.from('attempts').select(ReopenInfo.columns);
      if (evaluationId != null) q = q.eq('evaluation_id', evaluationId);
      final rows = await q;
      if (evaluationId == null) {
        await _store.write(_reopenKey, jsonEncode(rows));
      }
      return {for (final r in rows.map(ReopenInfo.fromJson)) r.attemptId: r};
    } catch (_) {
      if (evaluationId != null) return {};
      final cached = await _store.read(_reopenKey);
      if (cached == null) return {};
      return {
        for (final r in (jsonDecode(cached) as List).map(
          (r) => ReopenInfo.fromJson(r as Map<String, dynamic>),
        ))
          r.attemptId: r,
      };
    }
  }

  static const _reopenKey = 'reopens';

  /// Le prof renvoie la copie à l'élève avec [minutes] minutes.
  Future<void> reopen(String attemptId, int minutes) => _client.rpc(
    'reopen_attempt',
    params: {'p_attempt_id': attemptId, 'p_minutes': minutes},
  );

  Future<void> cancelReopen(String attemptId) =>
      _client.rpc('cancel_reopen', params: {'p_attempt_id': attemptId});

  /// Copie renvoyée absente de l'appareil (autre téléphone, réinstallation) :
  /// on la reconstruit depuis le serveur, avant de couper internet.
  Future<LocalAttempt> fetchServerCopy(
    String attemptId,
    int durationMinutes,
  ) async {
    final r = await _client
        .from('attempts')
        .select(
          'id, evaluation_id, started_at, submitted_at, elapsed_seconds, '
          'responses, incidents, submit_reason, paper_path, paper_pages',
        )
        .eq('id', attemptId)
        .single();
    return LocalAttempt(
      id: r['id'] as String,
      evaluationId: r['evaluation_id'] as String,
      startedAt: DateTime.parse(r['started_at'] as String).toLocal(),
      durationMinutes: durationMinutes,
      // L'ordre est rebâti au premier passage, avec le paquet ouvert.
      questionOrder: <String>[],
      responses: decodeResponses(r['responses'] as Map<String, dynamic>? ?? {}),
      incidents: [
        for (final i in r['incidents'] as List? ?? [])
          Incident.fromJson(i as Map<String, dynamic>),
      ],
      elapsedSeconds: r['elapsed_seconds'] as int? ?? 0,
      submittedAt: DateTime.parse(r['submitted_at'] as String).toLocal(),
      submitReason: r['submit_reason'] as String? ?? 'eleve',
      status: AttemptStatus.envoyee,
      paperPages: r['paper_path'] == null ? null : r['paper_pages'] as int?,
      paperUploaded: r['paper_path'] != null,
    );
  }

  Future<List<CorrectionRow>> correction(String attemptId) async {
    final rows = await _client.rpc(
      'attempt_correction',
      params: {'p_attempt_id': attemptId},
    ) as List;
    return [
      for (final r in rows.cast<Map<String, dynamic>>())
        CorrectionRow(
          Question.fromJson({
            'id': r['question_id'],
            'type': r['type'],
            'prompt': r['prompt'],
            'choices': r['choices'],
            'points': r['points'],
            'question_keys': {
              'answer': r['answer'],
              'explanation': r['explanation'],
            },
          }),
          decodeResponses({'r': r['response']})['r'],
          r['correct'] as bool,
        ),
    ];
  }

  // ----------------------------------------------------------------- élève
  static const _listKey = 'evals_list';
  static String _pkgKey(String id) => 'pkg_$id';
  static String attemptKey(String id) => 'attempt_$id';

  /// Liste des évaluations : depuis le serveur si possible, sinon la dernière
  /// liste enregistrée sur l'appareil.
  Future<(List<EvaluationInfo>, bool fromCache)> studentList() async {
    try {
      final rows = await _client
          .from('student_evaluations')
          .select()
          .order('opens_at');
      rows.addAll(await _unfinished({for (final r in rows) r['id']}));
      await _store.write(_listKey, jsonEncode(rows));
      return (rows.map(EvaluationInfo.fromJson).toList(), false);
    } catch (_) {
      final cached = await _store.read(_listKey);
      if (cached == null) rethrow;
      return (
        (jsonDecode(cached) as List)
            .map((r) => EvaluationInfo.fromJson(r as Map<String, dynamic>))
            .toList(),
        true,
      );
    }
  }

  /// Évaluations retirées par le prof alors que cet appareil a une copie pas
  /// encore envoyée : elles restent dans la liste pour que l'élève la finisse.
  Future<List<Map<String, dynamic>>> _unfinished(Set<Object?> listed) async {
    final cached = await _store.read(_listKey);
    if (cached == null) return const [];
    final waiting = {
      for (final a in await localAttempts())
        if (a.status != AttemptStatus.envoyee || a.paperPending) a.evaluationId,
    };
    return [
      for (final r in (jsonDecode(cached) as List).cast<Map<String, dynamic>>())
        if (!listed.contains(r['id']) && waiting.contains(r['id'])) r,
    ];
  }

  Future<bool> isDownloaded(String id) async =>
      await _store.read(_pkgKey(id)) != null;

  Future<void> download(String id) async {
    final row = await _client
        .from('evaluations')
        .select('package')
        .eq('id', id)
        .single();
    final pkg = row['package'] as String?;
    if (pkg == null) throw Exception('Évaluation pas encore publiée');
    await _store.write(_pkgKey(id), pkg);
  }

  Future<void> removeDownload(String id) => _store.delete(_pkgKey(id));

  Future<int> downloadsSize() => _store.size('pkg_');

  /// Ouvre le paquet avec la clé d'accès, sur l'appareil.
  Future<EvaluationPackage> open(String id, String accessCode) async {
    final env = await _store.read(_pkgKey(id));
    if (env == null) throw Exception('Évaluation non téléchargée');
    return decryptPackage(env, accessCode);
  }

  Future<List<LocalAttempt>> localAttempts() async => [
    for (final k in await _store.keys('attempt_'))
      LocalAttempt.fromJson(
        jsonDecode((await _store.read(k))!) as Map<String, dynamic>,
      ),
  ];

  Future<void> saveLocal(LocalAttempt a) =>
      _store.write(attemptKey(a.id), jsonEncode(a.toJson()));

  /// Notes déjà reçues par le serveur pour l'élève connecté.
  Future<List<AttemptRow>> myServerAttempts() => attempts();

  static String paperKey(String attemptId) => 'paper_$attemptId';

  Future<void> savePaper(LocalAttempt a, Uint8List pdf, int pages) async {
    await _store.write(paperKey(a.id), base64Encode(pdf));
    a
      ..paperPages = pages
      ..paperCapturedAt = DateTime.now()
      ..paperUploaded = false;
    await saveLocal(a);
  }

  /// Envoie le PDF de la copie papier (après la copie elle-même).
  Future<void> uploadPaper(LocalAttempt a) async {
    final data = await _store.read(paperKey(a.id));
    if (data == null) return;
    final uid = _client.auth.currentUser!.id;
    final path = '$uid/${a.id}.pdf';
    await _client.storage
        .from('copies')
        .uploadBinary(
          path,
          base64Decode(data),
          fileOptions: const FileOptions(
            contentType: 'application/pdf',
            upsert: true,
          ),
        );
    await _client.rpc(
      'register_paper_copy',
      params: {
        'p_attempt_id': a.id,
        'p_path': path,
        'p_pages': a.paperPages,
        'p_captured_at': a.paperCapturedAt?.toUtc().toIso8601String(),
        'p_delay_seconds': a.paperDelaySeconds,
      },
    );
    a.paperUploaded = true;
    await saveLocal(a);
    await _store.delete(paperKey(a.id));
  }

  Future<void> submit(LocalAttempt a) async {
    final rows = await _client.rpc(
      'submit_attempt',
      params: {'p': a.toSubmission()},
    ) as List;
    final r = rows.first as Map<String, dynamic>;
    a
      ..status = AttemptStatus.envoyee
      ..note20 = (r['note20'] as num?)?.toDouble()
      ..autoScore = (r['auto_score'] as num?)?.toDouble()
      ..autoTotal = (r['auto_total'] as num?)?.toDouble()
      ..syncError = null;
    await saveLocal(a);
  }
}
