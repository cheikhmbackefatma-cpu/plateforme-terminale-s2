import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/config.dart';
import '../data/class_repository.dart';
import '../data/local/local_store.dart';
import '../data/session.dart';

/// Sujet FCM d'une classe : chaque élève y est abonné, le serveur y publie
/// « Nouveau devoir » quand le prof publie une évaluation pour la classe.
String classTopic(String classId) => 'classe_$classId';

/// Abonnements à ajouter et à retirer pour passer de [current] à [wanted].
({Set<String> add, Set<String> remove}) topicChanges(
  Set<String> current,
  Set<String> wanted,
) => (add: wanted.difference(current), remove: current.difference(wanted));

/// Notifications « nouveau devoir » (Android et iPhone uniquement).
class PushService {
  PushService(this._session, this._classes, this._store);

  final AppSession _session;
  final ClassRepository _classes;
  final LocalStore _store;

  static const _topicsKey = 'push_topics';

  /// Appelé quand une notification arrive app ouverte (rafraîchir la liste).
  final _incoming = StreamController<String>.broadcast();
  Stream<String> get incoming => _incoming.stream;

  bool _ready = false;
  bool _syncing = false;

  static bool get supported =>
      !kIsWeb &&
      AppConfig.firebaseConfigured &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> start() async {
    if (!supported) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: AppConfig.firebaseApiKey,
          appId: AppConfig.firebaseAppId,
          messagingSenderId: AppConfig.firebaseSenderId,
          projectId: AppConfig.firebaseProjectId,
        ),
      );
      FirebaseMessaging.onMessage.listen((m) {
        _incoming.add(m.notification?.title ?? 'Nouveau devoir');
      });
      _ready = true;
      _session.addListener(_sync);
      await _sync();
    } catch (e) {
      debugPrint('Notifications indisponibles : $e');
    }
  }

  Future<void> _sync() async {
    if (!_ready || _syncing || _session.loading) return;
    _syncing = true;
    try {
      final profile = _session.profile;
      final wanted = <String>{};
      if (profile != null && !profile.isProf) {
        final messaging = FirebaseMessaging.instance;
        await messaging.requestPermission();
        for (final c in await _classes.myClasses()) {
          wanted.add(classTopic(c.id));
        }
      }
      final raw = await _store.read(_topicsKey);
      final current = raw == null
          ? <String>{}
          : (jsonDecode(raw) as List).cast<String>().toSet();
      final changes = topicChanges(current, wanted);
      for (final t in changes.add) {
        await FirebaseMessaging.instance.subscribeToTopic(t);
      }
      for (final t in changes.remove) {
        await FirebaseMessaging.instance.unsubscribeFromTopic(t);
      }
      await _store.write(_topicsKey, jsonEncode(wanted.toList()));
    } catch (e) {
      // Hors ligne ou service Google absent : on réessaiera au prochain changement.
      debugPrint('Abonnement aux notifications impossible : $e');
    } finally {
      _syncing = false;
    }
  }
}
