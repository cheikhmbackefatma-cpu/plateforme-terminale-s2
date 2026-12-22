import 'dart:io';

import 'package:flutter/services.dart';

import 'package:image/image.dart' as img;
import 'package:plateforme_s2/data/auth_repository.dart';
import 'package:plateforme_s2/data/bac_repository.dart';
import 'package:plateforme_s2/data/class_repository.dart';
import 'package:plateforme_s2/data/evaluation_repository.dart';
import 'package:plateforme_s2/data/exercise_repository.dart';
import 'package:plateforme_s2/data/local/local_store_memory.dart';
import 'package:plateforme_s2/data/models.dart';
import 'package:plateforme_s2/data/session.dart';
import 'package:plateforme_s2/data/sync_service.dart';
import 'package:plateforme_s2/data/tracking_repository.dart';
import 'package:plateforme_s2/domain/attempt.dart';
import 'package:plateforme_s2/data/dev_repository.dart';
import 'package:plateforme_s2/domain/bac_paper.dart';
import 'package:plateforme_s2/domain/dev_paper.dart';
import 'package:plateforme_s2/domain/exercise.dart';
import 'package:plateforme_s2/domain/tracking.dart';
import 'package:plateforme_s2/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Services de démonstration (mêmes données que la maquette), sans serveur.
/// À créer hors d'un testWidgets : le client Supabase démarre un minuteur.

final now = DateTime.now();

/// Vraies polices (celles du SDK Flutter) : sans elles, chaque lettre des
/// tests est un carré large et les largeurs d'écran ne veulent rien dire.
Future<void> loadRealFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  final dir = '$root/bin/cache/artifacts/material_fonts';
  for (final (family, files) in [
    ('Roboto', ['Roboto-Regular', 'Roboto-Medium', 'Roboto-Bold']),
    ('MaterialIcons', ['MaterialIcons-Regular']),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      final file = [
        File('$dir/$f.ttf'),
        File('$dir/$f.otf'),
      ].where((f) => f.existsSync()).first;
      loader.addFont(file.readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  }
  await (FontLoader(
    'BacEnPoche',
  )..addFont(rootBundle.load('assets/marque/BacEnPoche-Bold.ttf'))).load();
}

class FauxAuth extends AuthRepository {
  FauxAuth(super.client, this.profile);
  final Profile profile;
  String? newPassword;

  @override
  Session? get session => Session(
    accessToken: 'x',
    tokenType: 'bearer',
    user: User(
      id: profile.id,
      appMetadata: const {},
      userMetadata: const {},
      aud: '',
      createdAt: '',
    ),
  );
  @override
  Stream<AuthState> get changes => const Stream.empty();
  @override
  Future<Profile?> loadProfile() async => profile;
  @override
  Future<void> updatePassword(String password) async => newPassword = password;
}

class FauxClasses extends ClassRepository {
  FauxClasses(super.client);
  bool offline = false;

  @override
  Future<List<SchoolClass>> myClasses() async {
    if (offline) throw Exception('hors ligne');
    return const [
      SchoolClass(
        id: 'c1',
        name: 'Terminale S2 A',
        schoolYear: '2026-2027',
        studentCount: 50,
      ),
      SchoolClass(
        id: 'c2',
        name: 'Terminale S2 B',
        schoolYear: '2026-2027',
        studentCount: 48,
      ),
    ];
  }

  @override
  Future<List<StudentRow>> studentsWithoutClass() async => const [];

  final removed = <String>[];
  @override
  Future<void> removeStudent(String classId, String studentId) async =>
      removed.add(studentId);

  @override
  Future<List<StudentRow>> students({String? classId}) async => [
    for (final (i, n) in [
      'Awa Ndiaye',
      'Fatou Sarr',
      'Ibrahima Ba',
      'Moussa Fall',
    ].indexed)
      StudentRow(
        id: 's$i',
        fullName: n,
        classId: 'c1',
        className: 'Terminale S2 A',
        lastSeenAt: i < 2
            ? now.subtract(const Duration(minutes: 1))
            : i == 2
            ? now.subtract(const Duration(days: 9))
            : null,
      ),
  ];
}

const notes = [
  [12.0, 14.5, 13.0, 15.0],
  [10.0, 11.5, 12.0, 12.5],
  [7.0, 8.5, 9.0, 10.0],
  [8.5, 9.5, 11.0, 13.0],
];

EvaluationInfo eval(String id, String title, int days, {int length = 1}) =>
    EvaluationInfo(
      id: id,
      classId: 'c1',
      title: title,
      kind: 'evaluation',
      durationMinutes: 60,
      opensAt: now.add(Duration(days: days)),
      closesAt: now.add(Duration(days: days + length)),
      shuffle: false,
      maxAttempts: 1,
      networkRule: 'signaler',
      packageSize: 48 * 1024,
      publishedAt: now.subtract(const Duration(days: 60)),
    );

final evaluations = [
  eval('e1', 'Interro n°1 – Rappels', -50),
  eval('e2', 'Devoir n°1 – Complexes', -40),
  eval('e3', 'Interro n°2 – Fonctions', -30),
  eval('e4', 'Devoir n°2 – Limites', -20),
  eval('e5', 'Devoir n°3 – Suites', -1, length: 2),
];

AttemptRow attempt(
  String id,
  String evalId,
  int student, {
  double? note,
  String paper = 'aucune',
  List<Incident> incidents = const [],
  String reason = 'eleve',
}) => AttemptRow(
  id: id,
  evaluationId: evalId,
  studentId: 's$student',
  studentName: [
    'Awa Ndiaye',
    'Fatou Sarr',
    'Ibrahima Ba',
    'Moussa Fall',
  ][student],
  submittedAt: now.subtract(const Duration(hours: 5)),
  note20: note,
  late: false,
  submitReason: reason,
  incidents: incidents,
  elapsedSeconds: 300,
  paperStatus: paper,
);

final allAttempts = [
  for (var s = 0; s < 4; s++)
    for (var e = 0; e < 4; e++)
      attempt('a$s$e', 'e${e + 1}', s, note: notes[s][e]),
  attempt('p0', 'e5', 0, paper: 'recue'),
  attempt(
    'p1',
    'e5',
    1,
    paper: 'recue',
    reason: 'incident',
    incidents: [
      for (var i = 0; i < 12; i++)
        Incident(
          'sortie',
          now.subtract(Duration(hours: 6, minutes: -i)),
          seconds: 20,
        ),
      Incident('verrouillage', now.subtract(const Duration(hours: 6))),
      Incident('web', now.subtract(const Duration(hours: 7))),
    ],
  ),
  attempt('p3', 'e5', 3, paper: 'recue'),
];

class FauxEvals extends EvaluationRepository {
  FauxEvals(SupabaseClient c, MemoryStore store, {required this.prof})
    : super(c, store, ExerciseRepository(c));
  final bool prof;

  /// Évaluations retirées ou remises pendant le test.
  final withdrawnIds = <String>{};

  EvaluationInfo _current(EvaluationInfo e) => EvaluationInfo.fromJson({
    ...e.toJson(),
    if (withdrawnIds.contains(e.id)) 'withdrawn_at': now.toIso8601String(),
  });

  @override
  Future<List<EvaluationInfo>> listAll() async => [
    for (final e in evaluations) _current(e),
  ];
  @override
  Future<void> withdraw(String id) async => withdrawnIds.add(id);
  @override
  Future<void> restore(EvaluationInfo e) async => withdrawnIds.remove(e.id);
  @override
  Future<String?> accessCode(String id) async => 'K7M3PX9A';
  @override
  Future<List<String>> exerciseIds(String evaluationId) async => ['x0'];
  @override
  Future<bool> hasAttempts(String evaluationId) async =>
      allAttempts.any((a) => a.evaluationId == evaluationId);
  @override
  Future<List<AttemptRow>> attempts({String? evaluationId}) async =>
      allAttempts.where((a) => prof || a.studentId == 's3').toList();
  @override
  Future<EvaluationInfo> get(String id) async =>
      _current(evaluations.firstWhere((e) => e.id == id));
  @override
  Future<Set<String>> openReopens() async => {'p3'};
  @override
  Future<(List<EvaluationInfo>, bool)> studentList() async => (
    [
      evaluations[4],
      eval('e6', 'Interro n°3 – Dérivée', -1, length: 3),
      eval('e7', 'Devoir n°4 – Logarithme', -1, length: 3),
      evaluations[3],
    ],
    false,
  );
  @override
  Future<bool> isDownloaded(String evaluationId) async => evaluationId != 'e7';
  @override
  Future<Map<String, ReopenInfo>> reopenInfos({String? evaluationId}) async => {
    'p3': const ReopenInfo(attemptId: 'p3', count: 1, open: true, minutes: 54),
  };
}

class FauxExercices extends ExerciseRepository {
  FauxExercices(super.client);
  @override
  Future<List<Chapter>> chapters() async => [
    Chapter.fromJson({'id': 1, 'title': 'Suites numériques', 'position': 1}),
    Chapter.fromJson({
      'id': 2,
      'title': 'Limites et continuité',
      'position': 2,
    }),
  ];
  @override
  Future<List<ExerciseSummary>> list({
    int? chapterId,
    ExerciseStatus? status,
    bool? archived = false,
  }) async => [
    for (var i = 0; i < 3; i++)
      ExerciseSummary(
        id: 'x$i',
        chapterId: i == 0 ? 1 : 2,
        title: 'Exercice $i',
        difficulty: 1,
        status: status ?? ExerciseStatus.publie,
        source: 'manuel',
        practice: true,
        questionCount: 2,
      ),
  ];
}

class FauxSuivi extends TrackingRepository {
  FauxSuivi(super.client, super.evaluations, super.classes, super.exercises);
  @override
  Future<TrackingData> forClass(String classId) async => TrackingData(
    chapters: const [],
    evaluations: [
      for (final e in evaluations)
        TrackedEvaluation(id: e.id, title: e.title, date: e.opensAt),
    ],
    students: [
      for (final s in await classes.students())
        TrackedStudent(s.id, s.fullName),
    ],
    results: [
      for (final a in allAttempts)
        TrackedResult(
          studentId: a.studentId,
          evaluationId: a.evaluationId,
          submittedAt: a.submittedAt,
          note20: a.note20,
        ),
    ],
  );
  @override
  Future<List<QuestionStat>> questionStats(String evaluationId) async => [
    for (final (i, (prompt, ok)) in const [
      ('Limite de la suite en +∞', 4),
      ('Raison de la suite géométrique', 3),
      ('Sens de variation', 1),
    ].indexed)
      QuestionStat.fromJson({
        'question_id': 'q$i',
        'q_position': i + 1,
        'points': 1,
        'prompt': prompt,
        'attempts': 4,
        'answered': 4,
        'correct': ok,
      }),
  ];
  @override
  Future<TrackingData> mine(String studentId, String studentName) async =>
      TrackingData(
        chapters: const [],
        evaluations: [
          for (final (i, e) in evaluations.take(4).indexed)
            TrackedEvaluation(
              id: e.id,
              title: e.title,
              date: e.opensAt,
              classAverage: [9.8, 10.4, 10.9, 11.2][i],
            ),
        ],
        students: [TrackedStudent(studentId, studentName)],
        results: [
          for (var i = 0; i < 4; i++)
            TrackedResult(
              studentId: studentId,
              evaluationId: 'e${i + 1}',
              submittedAt: now,
              note20: notes[3][i],
            ),
        ],
      );
}

/// Page blanche avec quelques lignes, pour les épreuves de démonstration.
Uint8List fakePage() {
  final p = img.Image(width: 420, height: 594)
    ..clear(img.ColorRgb8(255, 255, 255));
  for (var y = 60; y < 540; y += 24) {
    img.fillRect(
      p,
      x1: 40,
      y1: y,
      x2: y % 96 == 60 ? 200 : 380,
      y2: y + 5,
      color: img.ColorRgb8(150, 150, 150),
    );
  }
  return img.encodeJpg(p);
}

class FauxBac extends BacRepository {
  FauxBac(super.client, super.store);

  List<BacPaper> papers = const [
    BacPaper(id: 'b24', year: 2024, pages: ['1'], correctionPages: ['2']),
    BacPaper(
      id: 'b25r',
      year: 2025,
      session: BacSession.remplacement,
      pages: ['1'],
      correctionPages: ['2'],
    ),
    BacPaper(id: 'b25', year: 2025, pages: ['1', '1b'], correctionPages: ['2']),
    BacPaper(id: 'b26', year: 2026, pages: ['1']),
  ];
  Object? error;
  int saves = 0;

  @override
  Future<(List<BacPaper>, bool)> list() async {
    if (error != null) throw error!;
    return (papers, false);
  }

  static final _page = fakePage();
  @override
  Future<Uint8List> page(String path) async => _page;

  @override
  Future<String> save({
    BacPaper? previous,
    required int year,
    required BacSession session,
    required String subject,
    List<Uint8List>? pages,
    List<Uint8List>? correction,
  }) async {
    if (papers.any(
      (p) =>
          p.id != previous?.id &&
          p.year == year &&
          p.session == session &&
          p.subject == subject,
    )) {
      throw BacPaperExists();
    }
    saves++;
    final id = previous?.id ?? 'nouveau$saves';
    papers = [
      for (final p in papers)
        if (p.id != id) p,
      BacPaper(
        id: id,
        year: year,
        session: session,
        subject: subject,
        pages: pages == null ? previous!.pages : ['n'],
        correctionPages: correction == null
            ? previous?.correctionPages ?? const []
            : ['nc'],
      ),
    ];
    return id;
  }

  @override
  Future<void> delete(BacPaper p) async =>
      papers = papers.where((x) => x.id != p.id).toList();
}

class FauxDev extends DevRepository {
  FauxDev(super.client, super.store);

  List<DevPaper> papers = [
    DevPaper(
      id: 'd1',
      description: 'Devoir n°1 – Lycée des Baobabs, 2025-2026',
      createdAt: now.subtract(const Duration(days: 9)),
      pages: const ['1', '1b'],
      correctionPages: const ['2'],
    ),
    DevPaper(
      id: 'd2',
      description: 'Composition du 1er semestre – Lycée de la Corniche, TS2 B',
      createdAt: now.subtract(const Duration(days: 2)),
      pages: const ['1'],
    ),
  ];

  @override
  Future<(List<DevPaper>, bool)> list() async => (papers, false);

  static final _page = fakePage();
  @override
  Future<Uint8List> page(String path) async => _page;

  @override
  Future<String> save({
    DevPaper? previous,
    required String description,
    required String subject,
    List<Uint8List>? pages,
    List<Uint8List>? correction,
  }) async {
    final id = previous?.id ?? 'nouveau${papers.length}';
    papers = [
      for (final p in papers)
        if (p.id != id) p,
      DevPaper(
        id: id,
        description: description,
        subject: subject,
        createdAt: previous?.createdAt ?? now,
        pages: pages == null ? previous!.pages : ['n'],
        correctionPages: correction == null
            ? previous?.correctionPages ?? const []
            : ['nc'],
      ),
    ];
    return id;
  }

  @override
  Future<void> delete(DevPaper p) async =>
      papers = papers.where((x) => x.id != p.id).toList();
}

class Faux {
  Faux({required bool prof}) {
    final client = SupabaseClient('http://localhost', 'test');
    final store = MemoryStore();
    auth = FauxAuth(
      client,
      prof
          ? const Profile(id: 'prof', role: Role.prof, fullName: 'M. Diop')
          : const Profile(
              id: 's3',
              role: Role.eleve,
              fullName: 'Moussa Fall',
              phone: '221770000000',
            ),
    );
    classes = FauxClasses(client);
    bac = FauxBac(client, store);
    dev = FauxDev(client, store);
    final evals = FauxEvals(client, store, prof: prof);
    final exercises = FauxExercices(client);
    services = AppServices(
      session: AppSession(auth),
      classes: classes,
      exercises: exercises,
      evaluations: evals,
      sync: SyncService(evals),
      tracking: FauxSuivi(client, evals, classes, exercises),
      bac: bac,
      dev: dev,
    );
  }

  late final FauxAuth auth;
  late final FauxClasses classes;
  late final FauxBac bac;
  late final FauxDev dev;
  late final AppServices services;
}
