import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:window_manager/window_manager.dart';

import 'core/config.dart';
import 'data/auth_repository.dart';
import 'data/bac_repository.dart';
import 'data/class_repository.dart';
import 'data/evaluation_repository.dart';
import 'data/exercise_repository.dart';
import 'data/local/local_store.dart';
import 'data/presence_service.dart';
import 'data/dev_repository.dart';
import 'data/session.dart';
import 'data/sync_service.dart';
import 'data/tracking_repository.dart';
import 'platform/push.dart';
import 'router.dart';
import 'services.dart';
import 'ui/theme.dart';
import 'ui/widgets/marque.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
    await windowManager.ensureInitialized();
  }
  if (!AppConfig.isConfigured) {
    runApp(const _MissingConfigApp());
    return;
  }
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseKey,
  );
  final client = Supabase.instance.client;
  final store = await LocalStore.open();
  final exercises = ExerciseRepository(client);
  final evaluations = EvaluationRepository(client, store, exercises);
  final session = AppSession(AuthRepository(client));
  final sync = SyncService(evaluations);
  final classes = ClassRepository(client);
  final push = PushService(session, classes, store);
  await session.refresh();
  sync.start();
  PresenceService(session, sync).start();
  unawaited(push.start());
  runApp(
    PlateformeApp(
      services: AppServices(
        session: session,
        classes: classes,
        exercises: exercises,
        evaluations: evaluations,
        sync: sync,
        tracking: TrackingRepository(client, evaluations, classes, exercises),
        bac: BacRepository(client, store),
        dev: DevRepository(client, store),
        push: push,
      ),
    ),
  );
}

class PlateformeApp extends StatefulWidget {
  const PlateformeApp({super.key, required this.services});

  final AppServices services;

  @override
  State<PlateformeApp> createState() => _PlateformeAppState();
}

class _PlateformeAppState extends State<PlateformeApp> {
  late final _router = buildRouter(widget.services);

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: appName,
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
