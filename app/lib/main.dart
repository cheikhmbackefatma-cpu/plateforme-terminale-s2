import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config.dart';
import 'data/auth_repository.dart';
import 'data/class_repository.dart';
import 'data/exercise_repository.dart';
import 'data/session.dart';
import 'router.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!AppConfig.isConfigured) {
    runApp(const _MissingConfigApp());
    return;
  }
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseKey,
  );
  final client = Supabase.instance.client;
  final session = AppSession(AuthRepository(client));
  await session.refresh();
  runApp(
    PlateformeApp(
      session: session,
      classes: ClassRepository(client),
      exercises: ExerciseRepository(client),
    ),
  );
}

class PlateformeApp extends StatefulWidget {
  const PlateformeApp({
    super.key,
    required this.session,
    required this.classes,
    required this.exercises,
  });

  final AppSession session;
  final ClassRepository classes;
  final ExerciseRepository exercises;

  @override
  State<PlateformeApp> createState() => _PlateformeAppState();
}

class _PlateformeAppState extends State<PlateformeApp> {
  late final _router = buildRouter(
    widget.session,
    widget.classes,
    widget.exercises,
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Maths Terminale S2',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: _router,
    );
  }
}

class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: buildTheme(),
      home: const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Configuration manquante.\n\nLancez l\'application avec :\n'
              'flutter run --dart-define-from-file=config.json\n\n'
              '(voir config.example.json et le README)',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
