import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'data/class_repository.dart';
import 'data/exercise_repository.dart';
import 'domain/exercise.dart';
import 'data/session.dart';
import 'ui/auth/login_page.dart';
import 'ui/auth/password_pages.dart';
import 'ui/eleve/eleve_home_page.dart';
import 'ui/eleve/entrainement/practice_pages.dart';
import 'ui/prof/exercices/ai_import_page.dart';
import 'ui/prof/exercices/exercise_bank_page.dart';
import 'ui/prof/exercices/exercise_editor_page.dart';
import 'ui/prof/class_detail_page.dart';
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

GoRouter buildRouter(
  AppSession session,
  ClassRepository classes,
  ExerciseRepository exercises,
) {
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
        builder: (_, _) => EleveHomePage(session: session, classes: classes),
        routes: [
          GoRoute(
            path: 'entrainement',
            builder: (_, _) => PracticeHomePage(repo: exercises),
          ),
          GoRoute(
            path: 'exercice/:id',
            builder: (_, state) => PracticeExercisePage(
              repo: exercises,
              exerciseId: state.pathParameters['id']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/prof',
        builder: (_, _) => ProfHomePage(session: session, classes: classes),
        routes: [
          GoRoute(
            path: 'exercices',
            builder: (_, _) => ExerciseBankPage(repo: exercises),
            routes: [
              GoRoute(
                path: 'import',
                builder: (_, _) => AiImportPage(repo: exercises),
              ),
              GoRoute(
                path: ':id',
                builder: (_, state) {
                  final id = state.pathParameters['id']!;
                  final extra =
                      state.extra
                          as ({Exercise exercise, List<String> warnings})?;
                  return ExerciseEditorPage(
                    repo: exercises,
                    exerciseId: id == 'nouveau' ? null : id,
                    draft: extra?.exercise,
                    warnings: extra?.warnings ?? const [],
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: 'eleves',
            builder: (_, _) => StudentsPage(classes: classes),
          ),
          GoRoute(
            path: 'classe/:id',
            builder: (_, state) => ClassDetailPage(
              classId: state.pathParameters['id']!,
              classes: classes,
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
