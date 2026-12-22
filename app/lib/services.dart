import 'data/bac_repository.dart';
import 'data/class_repository.dart';
import 'data/evaluation_repository.dart';
import 'data/exercise_repository.dart';
import 'data/dev_repository.dart';
import 'data/session.dart';
import 'data/sync_service.dart';
import 'data/tracking_repository.dart';
import 'platform/push.dart';

/// Services partagés par les écrans.
class AppServices {
  const AppServices({
    required this.session,
    required this.classes,
    required this.exercises,
    required this.evaluations,
    required this.sync,
    required this.tracking,
    required this.bac,
    required this.dev,
    this.push,
  });

  final AppSession session;
  final ClassRepository classes;
  final ExerciseRepository exercises;
  final EvaluationRepository evaluations;
  final SyncService sync;
  final TrackingRepository tracking;
  final BacRepository bac;
  final DevRepository dev;
  final PushService? push;
}
