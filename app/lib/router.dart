import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'data/session.dart';
import 'domain/attempt.dart';
import 'domain/evaluation_package.dart';
import 'domain/exercise.dart';
import 'services.dart';
import 'ui/auth/login_page.dart';
import 'ui/auth/password_pages.dart';
import 'ui/eleve/eleve_home_page.dart';
import 'ui/eleve/entrainement/practice_pages.dart';
import 'ui/eleve/evaluations/correction_page.dart';
import 'data/evaluation_repository.dart';
import 'ui/eleve/evaluations/exam_page.dart';
import 'ui/eleve/evaluations/pre_exam_page.dart';
import 'ui/prof/class_detail_page.dart';
import 'ui/prof/connectivity_page.dart';
import 'ui/prof/evaluations/attempts_page.dart';
import 'ui/prof/evaluations/evaluation_editor_page.dart';
import 'ui/prof/evaluations/evaluations_page.dart';
import 'ui/prof/evaluations/paper_grading_page.dart';
import 'ui/prof/suivi/tracking_page.dart';
import 'ui/eleve/suivi_page.dart';
import 'ui/prof/exercices/ai_import_page.dart';
import 'ui/prof/exercices/exercise_bank_page.dart';
import 'ui/prof/exercices/exercise_editor_page.dart';
import 'ui/prof/exercices/pdf_exercise_page.dart';
import 'ui/prof/prof_home_page.dart';
import 'ui/prof/students_page.dart';

const _publicRoutes = {'/connexion', '/mot-de-passe-oublie'};

/// Calcule la redirection selon la connexion et le rôle (testé à part).
String? redirectFor({
  required String location,
  required bool signedIn,
  required bool loading,
  required bool recovering,
  required bool? isProf,
}) {
  if (!signedIn) return _publicRoutes.contains(location) ? null : '/connexion';
  if (loading || isProf == null) {
    return location == '/chargement' ? null : '/chargement';
  }
  if (recovering) {
    return location == '/nouveau-mot-de-passe' ? null : '/nouveau-mot-de-passe';
  }
  final home = isProf ? '/prof' : '/eleve';
  final allowed = isProf
      ? location.startsWith('/prof')
      : location.startsWith('/eleve');
  return allowed ? null : home;
}

typedef ExamArgs = ({EvaluationPackage package, LocalAttempt attempt});
typedef DraftArgs = ({Exercise exercise, List<String> warnings});

GoRouter buildRouter(AppServices s) {
  final session = s.session;
  return GoRouter(
    initialLocation: '/chargement',
    refreshListenable: session,
    redirect: (context, state) => redirectFor(
      location: state.matchedLocation,
      signedIn: session.signedIn,
      loading: session.loading,
      recovering: session.mustChoosePassword,
      isProf: session.profile?.isProf,
    ),
    routes: [
      GoRoute(
        path: '/chargement',
        builder: (_, _) => _LoadingPage(session: session),
      ),
      GoRoute(
        path: '/connexion',
        builder: (_, _) => LoginPage(auth: session.auth),
      ),
      GoRoute(
        path: '/mot-de-passe-oublie',
        builder: (_, _) => ForgotPasswordPage(auth: session.auth),
      ),
      GoRoute(
        path: '/nouveau-mot-de-passe',
        builder: (_, _) => NewPasswordPage(session: session),
      ),
      GoRoute(
        path: '/eleve',
        builder: (_, _) => EleveHomePage(services: s),
        routes: [
          GoRoute(
            path: 'entrainement',
            builder: (_, _) => PracticeHomePage(repo: s.exercises),
          ),
          GoRoute(
            path: 'suivi',
            builder: (_, _) => MyProgressPage(
              repo: s.tracking,
              studentId: session.profile!.id,
              studentName: session.profile!.fullName,
            ),
          ),
          GoRoute(
            path: 'exercice/:id',
            builder: (_, state) => PracticeExercisePage(
              repo: s.exercises,
              exerciseId: state.pathParameters['id']!,
            ),
          ),
          GoRoute(
            path: 'preparation',
            builder: (_, state) =>
                PreExamPage(evaluation: state.extra as EvaluationInfo),
          ),
          GoRoute(
            path: 'epreuve',
            builder: (_, state) {
              final args = state.extra as ExamArgs;
              return ExamPage(
                repo: s.evaluations,
                package: args.package,
                attempt: args.attempt,
                studentName: s.session.profile?.fullName ?? '',
              );
            },
          ),
          GoRoute(
            path: 'corrige/:id',
            builder: (_, state) => CorrectionPage(
              repo: s.evaluations,
              attemptId: state.pathParameters['id']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/prof',
        builder: (_, _) => ProfHomePage(session: session, classes: s.classes),
        routes: [
          GoRoute(
            path: 'exercices',
            builder: (_, _) => ExerciseBankPage(repo: s.exercises),
            routes: [
              GoRoute(
                path: 'import',
                builder: (_, _) => AiImportPage(repo: s.exercises),
              ),
              GoRoute(
                path: 'pdf',
                builder: (_, _) => PdfExercisePage(repo: s.exercises),
              ),
              GoRoute(
                path: ':id',
                builder: (_, state) {
                  final id = state.pathParameters['id']!;
                  final extra = state.extra as DraftArgs?;
                  return ExerciseEditorPage(
                    repo: s.exercises,
                    exerciseId: id == 'nouveau' ? null : id,
                    draft: extra?.exercise,
                    warnings: extra?.warnings ?? const [],
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: 'evaluations',
            builder: (_, _) => EvaluationsPage(repo: s.evaluations),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, state) {
                  final id = state.pathParameters['id']!;
                  return EvaluationEditorPage(
                    repo: s.evaluations,
                    exercises: s.exercises,
                    classes: s.classes,
                    evaluationId: id == 'nouveau' ? null : id,
                  );
                },
                routes: [
                  GoRoute(
                    path: 'copies',
                    builder: (_, state) => AttemptsPage(
                      repo: s.evaluations,
                      evaluationId: state.pathParameters['id']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: 'copie/:id',
            builder: (_, state) => CorrectionPage(
              repo: s.evaluations,
              attemptId: state.pathParameters['id']!,
              title: 'Copie',
            ),
            routes: [
              GoRoute(
                path: 'papier',
                builder: (_, state) => PaperGradingPage(
                  repo: s.evaluations,
                  attemptId: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'eleves',
            builder: (_, _) => StudentsPage(classes: s.classes),
          ),
          GoRoute(
            path: 'connectivite',
            builder: (_, _) => ConnectivityPage(classes: s.classes),
          ),
          GoRoute(
            path: 'suivi',
            builder: (_, _) => TrackingPage(repo: s.tracking),
          ),
          GoRoute(
            path: 'classe/:id',
            builder: (_, state) => ClassDetailPage(
              classId: state.pathParameters['id']!,
              classes: s.classes,
            ),
          ),
        ],
      ),
    ],
  );
}

class _LoadingPage extends StatelessWidget {
  const _LoadingPage({required this.session});

  final AppSession session;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: session.error == null || session.loading
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Impossible de charger votre profil.'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: session.refresh,
                    child: const Text('Réessayer'),
                  ),
                  TextButton(
                    onPressed: session.auth.signOut,
                    child: const Text('Se déconnecter'),
                  ),
                ],
              ),
      ),
    );
  }
}
