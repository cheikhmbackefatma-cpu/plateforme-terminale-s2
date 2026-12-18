import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'data/class_repository.dart';
import 'data/session.dart';
import 'ui/auth/login_page.dart';
import 'ui/auth/password_pages.dart';
import 'ui/auth/register_page.dart';
import 'ui/eleve/eleve_home_page.dart';
import 'ui/prof/class_detail_page.dart';
import 'ui/prof/prof_home_page.dart';
import 'ui/prof/students_page.dart';

const _publicRoutes = {'/connexion', '/inscription', '/mot-de-passe-oublie'};

/// Calcule la redirection selon la connexion et le rôle (testé à part).
String? redirectFor({
  required String location,
  required bool signedIn,
  required bool loading,
  required bool recovering,
  required bool? isProf,
}) {
  if (!signedIn) return _publicRoutes.contains(location) ? null : '/connexion';
  if (recovering) {
    return location == '/nouveau-mot-de-passe' ? null : '/nouveau-mot-de-passe';
  }
  if (loading || isProf == null) {
    return location == '/chargement' ? null : '/chargement';
  }
  final home = isProf ? '/prof' : '/eleve';
  final allowed = isProf
      ? location.startsWith('/prof')
      : location.startsWith('/eleve');
  return allowed ? null : home;
}

GoRouter buildRouter(AppSession session, ClassRepository classes) {
  return GoRouter(
    initialLocation: '/chargement',
    refreshListenable: session,
    redirect: (context, state) => redirectFor(
      location: state.matchedLocation,
      signedIn: session.signedIn,
      loading: session.loading,
      recovering: session.recoveringPassword,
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
        path: '/inscription',
        builder: (_, _) => RegisterPage(auth: session.auth),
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
      ),
      GoRoute(
        path: '/prof',
        builder: (_, _) => ProfHomePage(session: session, classes: classes),
        routes: [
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
