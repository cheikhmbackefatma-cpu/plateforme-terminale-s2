import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/config.dart';
import '../core/erreurs.dart';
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

/// Sujet FCM de la notification d'essai d'un compte.
String testTopic(String userId) => 'essai_$userId';

/// Lit la réponse de notify-class à un essai : null si tout va bien.
String? testResponseProblem(Object? response) {
  if (response is! Map || response['test'] != true) {
    return 'la fonction notify-class de Supabase n\'est pas à jour : '
        'redéployez-la avec le dernier fichier notify-class.txt.';
  }
  return wrongFirebaseProject(response);
}

/// Texte d'état des notifications montré à l'élève.
String pushStatusText({required bool denied, required int classes}) {
  if (denied) {
    return 'Refusées sur ce téléphone : autorisez-les dans les réglages '
        'Android (Applications > BacEnPoche > Notifications)';
  }
  if (classes == 0) {
    return 'Aucune classe : demandez à votre professeur de vous ajouter';
  }
  return classes == 1
      ? 'Activées pour votre classe'
      : 'Activées pour $classes classes';
}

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

  /// Notification d'essai reçue application ouverte.
  final _testReceived = StreamController<void>.broadcast();
  Stream<void> get testReceived => _testReceived.stream;

  /// État affiché à l'élève (page Mon profil) ; null = pas encore connu.
  final status = ValueNotifier<String?>(null);

  bool _ready = false;
  bool _syncing = false;
  bool _again = false;

  static bool get supported =>
      !kIsWeb &&
      AppConfig.firebaseConfigured &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> start() async {
    if (!supported) {
      status.value = kIsWeb || !AppConfig.firebaseConfigured
          ? 'Non disponibles sur cet appareil'
          : 'Non disponibles sur ordinateur';
      return;
    }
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
        if (m.data['essai'] == '1') {
          _testReceived.add(null);
          return;
        }
        _incoming.add(m.notification?.title ?? 'Nouveau devoir');
      });
      _ready = true;
      _session.addListener(_sync);
      await _sync();
    } catch (e) {
      status.value = 'Indisponibles : $e';
      debugPrint('Notifications indisponibles : $e');
    }
  }

  /// Prépare une notification d'essai pour ce téléphone (tout compte, prof
  /// compris) puis la fait envoyer par [send] (appel de notify-class avec
  /// `{test: true}`, qui répond `{project_id}`). Renvoie null si l'essai est
  /// parti, sinon la raison lisible de l'échec.
  Future<String?> sendTest(Future<Object?> Function() send) async {
    if (!supported) return 'les notifications ne sont pas disponibles ici.';
    if (!_ready) {
      return 'Firebase n\'a pas pu démarrer sur ce téléphone '
          '(${status.value ?? 'raison inconnue'}).';
    }
    final me = _session.profile;
    if (me == null) return 'connectez-vous d\'abord.';
    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      return 'les notifications sont refusées sur ce téléphone. Autorisez-les '
          'dans les réglages Android (Applications > BacEnPoche > Notifications).';
    }
    try {
      await messaging.subscribeToTopic(testTopic(me.id));
    } catch (e) {
      return 'inscription auprès de Firebase impossible (internet ? services '
          'Google ?) : $e';
    }
    return testResponseProblem(await send());
  }

  /// Relance l'abonnement (ouverture de l'accueil, bouton Actualiser).
  Future<void> resync() => _sync();

  Future<void> _sync() async {
    if (!_ready || _session.loading) return;
    if (_syncing) {
      // Un changement arrivé pendant l'abonnement : on refera un tour après.
      _again = true;
      return;
    }
    _syncing = true;
    try {
      final profile = _session.profile;
      final wanted = <String>{};
      if (profile != null && !profile.isProf) {
        final messaging = FirebaseMessaging.instance;
        final settings = await messaging.requestPermission();
        for (final c in await _classes.myClasses()) {
          wanted.add(classTopic(c.id));
        }
        // Tous les abonnements à chaque fois (sans effet s'ils existent déjà) :
        // un abonnement perdu côté Firebase est ainsi réparé.
        for (final t in wanted) {
          await messaging.subscribeToTopic(t);
        }
        status.value = pushStatusText(
          denied: settings.authorizationStatus == AuthorizationStatus.denied,
          classes: wanted.length,
        );
      } else {
        status.value = null;
      }
      final raw = await _store.read(_topicsKey);
      final current = raw == null
          ? <String>{}
          : (jsonDecode(raw) as List).cast<String>().toSet();
      for (final t in topicChanges(current, wanted).remove) {
        await FirebaseMessaging.instance.unsubscribeFromTopic(t);
      }
      await _store.write(_topicsKey, jsonEncode(wanted.toList()));
    } catch (e) {
      // Hors ligne ou service Google absent : on réessaiera au prochain changement.
      status.value =
          'Inscription impossible pour l\'instant (réessayez avec '
          'internet) : $e';
      debugPrint('Abonnement aux notifications impossible : $e');
    } finally {
      _syncing = false;
    }
    if (_again) {
      _again = false;
      await _sync();
    }
  }
}
