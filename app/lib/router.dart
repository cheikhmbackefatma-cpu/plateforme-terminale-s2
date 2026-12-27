import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'data/session.dart';
import 'domain/attempt.dart';
import 'domain/evaluation_package.dart';
import 'domain/exercise.dart';
import 'data/paper_repository.dart';
import 'domain/bac_paper.dart';
import 'domain/pdf_paper.dart';
import 'domain/dev_paper.dart';
import 'services.dart';
import 'ui/app_shell.dart';
import 'ui/desktop.dart';
import 'ui/auth/login_page.dart';
import 'ui/auth/password_pages.dart';
import 'data/evaluation_repository.dart';
import 'ui/eleve/sign_out.dart';
import 'ui/chargement_pages.dart';
import 'ui/pages.dart' deferred as pages;

/// Pages des deux espaces, chargées après le premier écran sur le site.
final chargementPages = ChargementPages(() => pages.loadLibrary());

const _publicRoutes = {'/connexion', '/mot-de-passe-oublie'};

/// Calcule la redirection selon la connexion et le rôle (testé à part).
String? redirectFor({
  required String location,
  required bool signedIn,
  required bool loading,
  required bool recovering,
  required bool? isProf,
  bool pagesReady = true,
}) {
  if (!signedIn) return _publicRoutes.contains(location) ? null : '/connexion';
  // Un simple rafraîchissement (jeton renouvelé, mot de passe changé) ne fait
  // pas quitter l'écran en cours : on n'attend que si le profil est inconnu.
  if (isProf == null) {
    return location == '/chargement' ? null : '/chargement';
  }
  if (recovering) {
    return location == '/nouveau-mot-de-passe' ? null : '/nouveau-mot-de-passe';
  }
  if (!pagesReady) return location == '/chargement' ? null : '/chargement';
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
  unawaited(chargementPages.load());
  // Épreuve, corrections, éditeurs : par-dessus le menu du bas, en plein écran.
  final root = GlobalKey<NavigatorState>();

  // Onglet du menu : on passe de l'un à l'autre sans animation.
  GoRouterPageBuilder tab(Widget Function(BuildContext) build) =>
      (context, state) =>
          NoTransitionPage(key: state.pageKey, child: build(context));

  final menuOpen = MenuOpen(s.evaluations.store);
  final profMenu = AppMenu(
    open: menuOpen,
    tabs: profTabs,
    shortcuts: profShortcuts,
    role: 'Professeur',
    userName: () => session.profile?.fullName ?? '',
    onSignOut: (_) => session.auth.signOut(),
  );
  final eleveMenu = AppMenu(
    open: menuOpen,
    tabs: eleveTabs,
    role: 'Élève',
    userName: () => session.profile?.fullName ?? '',
    onSignOut: (context) => signOutEleve(context, s),
  );

  // Écran de consultation : plein écran sur téléphone, à côté du menu sur
  // ordinateur. L'épreuve, sa préparation et les éditeurs restent en plein
  // écran partout : un clic dans le menu y ferait perdre le travail en cours.
  GoRouterWidgetBuilder framed(
    AppMenu menu,
    Widget Function(GoRouterState) build, {
    String? tab,
  }) =>
      (_, state) => Material(
        child: DesktopFrame(
          menu: menu,
          location: tab ?? state.uri.path,
          child: build(state),
        ),
      );

  // BacSen et DevSen : liste, lecture, et pour le prof
  // ([editor]) publication et modification.
  GoRoute papers<T extends PdfPaper>(
    PaperRepository<T> repo,
    PaperArea<T> area, {
    Widget Function(String? id)? editor,
  }) => GoRoute(
    path: '${editor == null ? '/eleve' : '/prof'}/${area.path}',
    pageBuilder: tab(
      (_) => pages.PaperListPage<T>(
        repo: repo,
        area: area,
        isProf: editor != null,
      ),
    ),
    routes: [
      if (editor != null)
        GoRoute(path: 'nouveau', builder: (_, _) => editor(null)),
      GoRoute(
        path: ':id',
        builder: (_, state) => pages.PaperPage(
          repo: repo,
          area: area,
          id: state.pathParameters['id']!,
          correctionFirst: state.uri.queryParameters['partie'] == 'correction',
        ),
        routes: [
          if (editor != null)
            GoRoute(
              path: 'modifier',
              builder: (_, state) => editor(state.pathParameters['id']),
            ),
        ],
      ),
    ],
  );

  return GoRouter(
    navigatorKey: root,
    initialLocation: '/chargement',
    refreshListenable: Listenable.merge([session, chargementPages]),
    redirect: (context, state) => redirectFor(
      location: state.matchedLocation,
      signedIn: session.signedIn,
      loading: session.loading,
      recovering: session.mustChoosePassword,
      isProf: session.profile?.isProf,
      pagesReady: chargementPages.ready,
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
      ShellRoute(
        builder: (_, state, child) =>
            AppShell(menu: eleveMenu, location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: '/eleve',
            pageBuilder: tab((_) => pages.EleveHomePage(services: s)),
            routes: [
              GoRoute(
                path: 'exercice/:id',
                parentNavigatorKey: root,
                builder: framed(
                  eleveMenu,
                  (state) => pages.PracticeExercisePage(
                    repo: s.exercises,
                    exerciseId: state.pathParameters['id']!,
                  ),
                  tab: '/eleve/entrainement',
                ),
              ),
              GoRoute(
                path: 'preparation',
                parentNavigatorKey: root,
                builder: (_, state) => pages.PreExamPage(
                  evaluation: state.extra as EvaluationInfo,
                ),
              ),
              GoRoute(
                path: 'epreuve',
                parentNavigatorKey: root,
                builder: (_, state) {
                  final args = state.extra as ExamArgs;
                  return pages.ExamPage(
                    repo: s.evaluations,
                    package: args.package,
                    attempt: args.attempt,
                    studentName: s.session.profile?.fullName ?? '',
                  );
                },
              ),
              GoRoute(
                path: 'corrige/:id',
                parentNavigatorKey: root,
                builder: framed(
                  eleveMenu,
                  (state) => pages.CorrectionPage(
                    repo: s.evaluations,
                    attemptId: state.pathParameters['id']!,
                  ),
                ),
              ),
              GoRoute(
                path: 'mot-de-passe',
                parentNavigatorKey: root,
                builder: framed(
                  eleveMenu,
                  (_) => pages.ChangePasswordPage(auth: session.auth),
                  tab: '/eleve/profil',
                ),
              ),
            ],
          ),
          papers(s.bac, bacsenArea),
          papers(s.dev, devsenArea),
          GoRoute(
            path: '/eleve/entrainement',
            pageBuilder: tab((_) => pages.PracticeHomePage(repo: s.exercises)),
          ),
          GoRoute(
            path: '/eleve/suivi',
            pageBuilder: tab(
              (_) => pages.MyProgressPage(
                repo: s.tracking,
                studentId: session.profile!.id,
                studentName: session.profile!.fullName,
              ),
            ),
          ),
          GoRoute(
            path: '/eleve/profil',
            pageBuilder: tab((_) => pages.ProfilPage(services: s)),
          ),
        ],
      ),
      ShellRoute(
        builder: (_, state, child) =>
            AppShell(menu: profMenu, location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: '/prof',
            pageBuilder: tab((_) => pages.ProfHomePage(services: s)),
            routes: [
              GoRoute(
                path: 'copie/:id',
                parentNavigatorKey: root,
                builder: framed(
                  profMenu,
                  (state) => pages.CorrectionPage(
                    repo: s.evaluations,
                    attemptId: state.pathParameters['id']!,
                    title: 'Copie',
                  ),
                ),
                routes: [
                  GoRoute(
                    path: 'papier',
                    parentNavigatorKey: root,
                    builder: (_, state) => pages.PaperGradingPage(
                      repo: s.evaluations,
                      attemptId: state.pathParameters['id']!,
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'eleves',
                parentNavigatorKey: root,
                builder: framed(
                  profMenu,
                  (_) => pages.StudentsPage(classes: s.classes),
                ),
              ),
              GoRoute(
                path: 'connectivite',
                parentNavigatorKey: root,
                builder: framed(
                  profMenu,
                  (_) => pages.ConnectivityPage(classes: s.classes),
                ),
              ),
              GoRoute(
                path: 'classe/:id',
                parentNavigatorKey: root,
                builder: framed(
                  profMenu,
                  (state) => pages.ClassDetailPage(
                    classId: state.pathParameters['id']!,
                    classes: s.classes,
                  ),
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/prof/evaluations',
            pageBuilder: tab((_) => pages.EvaluationsPage(repo: s.evaluations)),
            routes: [
              GoRoute(
                path: ':id',
                parentNavigatorKey: root,
                builder: (_, state) {
                  final id = state.pathParameters['id']!;
                  return EditorFrame(
                    child: pages.EvaluationEditorPage(
                      repo: s.evaluations,
                      exercises: s.exercises,
                      classes: s.classes,
                      evaluationId: id == 'nouveau' ? null : id,
                    ),
                  );
                },
                routes: [
                  GoRoute(
                    path: 'copies',
                    parentNavigatorKey: root,
                    builder: framed(
                      profMenu,
                      (state) => pages.AttemptsPage(
                        repo: s.evaluations,
                        classes: s.classes,
                        profName: session.profile?.fullName ?? '',
                        evaluationId: state.pathParameters['id']!,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/prof/exercices',
            pageBuilder: tab((_) => pages.ExerciseBankPage(repo: s.exercises)),
            routes: [
              GoRoute(
                path: 'import',
                parentNavigatorKey: root,
                builder: (_, _) =>
                    EditorFrame(child: pages.AiImportPage(repo: s.exercises)),
              ),
              GoRoute(
                path: 'pdf',
                parentNavigatorKey: root,
                builder: (_, _) => EditorFrame(
                  child: pages.PdfExercisePage(repo: s.exercises),
                ),
              ),
              GoRoute(
                path: ':id',
                parentNavigatorKey: root,
                builder: (_, state) {
                  final id = state.pathParameters['id']!;
                  final extra = state.extra as DraftArgs?;
                  return EditorFrame(
                    child: pages.ExerciseEditorPage(
                      repo: s.exercises,
                      exerciseId: id == 'nouveau' ? null : id,
                      draft: extra?.exercise,
                      warnings: extra?.warnings ?? const [],
                    ),
                  );
                },
              ),
            ],
          ),
          papers(
            s.bac,
            bacsenArea,
            editor: (id) => pages.BacEditorPage(repo: s.bac, paperId: id),
          ),
          papers(
            s.dev,
            devsenArea,
            editor: (id) => pages.DevEditorPage(repo: s.dev, paperId: id),
          ),
          GoRoute(
            path: '/prof/suivi',
            pageBuilder: tab((_) => pages.TrackingPage(repo: s.tracking)),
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
        child: ListenableBuilder(
          listenable: Listenable.merge([session, chargementPages]),
          builder: (context, _) {
            final noProfile = session.error != null && !session.loading;
            if (!noProfile && !chargementPages.failed) {
              return const CircularProgressIndicator();
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  noProfile
                      ? 'Impossible de charger votre profil.'
                      : 'Connexion interrompue. Vérifiez internet.',
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () {
                    chargementPages.load();
                    if (noProfile) session.refresh();
                  },
                  child: const Text('Réessayer'),
                ),
                TextButton(
                  onPressed: session.auth.signOut,
                  child: const Text('Se déconnecter'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
