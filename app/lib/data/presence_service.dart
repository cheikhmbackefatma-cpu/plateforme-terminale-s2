import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../platform/web_env.dart';
import 'session.dart';
import 'sync_service.dart';

/// Signale au serveur que l'élève a l'app ouverte, pour que le prof voie qui
/// est en ligne et quand chacun s'est connecté. Très léger : un petit appel à
/// l'ouverture, au retour dans l'app, puis au plus toutes les 5 minutes tant
/// que l'app est au premier plan. Sans réseau, l'appel échoue sans rien dire.
class PresenceService {
  PresenceService(
    this.session,
    this.sync, {
    Future<void> Function(String platform, int pending)? send,
  }) : _send = send ?? _rpc;

  final AppSession session;
  final SyncService sync;
  final Future<void> Function(String platform, int pending) _send;

  static const interval = Duration(minutes: 5);

  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  DateTime? _lastSent;
  int? _lastPending;
  bool _foreground = true;

  static Future<void> _rpc(String platform, int pending) =>
      Supabase.instance.client.rpc(
        'signaler_presence',
        params: {'p_platform': platform, 'p_pending': pending},
      );

  bool get _isStudent {
    final p = session.profile;
    return session.signedIn && p != null && !p.isProf;
  }

  void start() {
    session.addListener(_onSession);
    sync.addListener(_onSync);
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _foreground = state == AppLifecycleState.resumed;
        if (_foreground) ping(force: false);
      },
    );
    _timer = Timer.periodic(interval, (_) {
      if (_foreground) ping(force: true);
    });
    ping(force: true);
  }

  void _onSession() {
    if (!session.loading) ping(force: false);
  }

  /// Copies envoyées ou mises en attente : le prof voit le bon nombre.
  void _onSync() {
    if (!sync.syncing && _lastPending != null && sync.pending != _lastPending) {
      ping(force: true);
    }
  }

  /// [force] : envoie même si un signal est parti il y a moins d'une minute.
  Future<void> ping({bool force = false}) async {
    if (!_isStudent) return;
    final now = DateTime.now();
    if (!force &&
        _lastSent != null &&
        now.difference(_lastSent!) < const Duration(minutes: 1)) {
      return;
    }
    if (!sync.online) return;
    _lastSent = now;
    _lastPending = sync.pending;
    try {
      await _send(platformLabel(), sync.pending);
    } catch (_) {
      // Réseau coupé ou serveur pas encore mis à jour : on réessaiera plus tard.
      _lastSent = null;
      _lastPending = null;
    }
  }

  static String platformLabel() {
    if (kIsWeb) return WebEnv.isIos ? 'iphone-web' : 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'iphone',
      TargetPlatform.windows => 'windows',
      TargetPlatform.macOS => 'mac',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => 'autre',
    };
  }

  void dispose() {
    session.removeListener(_onSession);
    sync.removeListener(_onSync);
    _lifecycle?.dispose();
    _timer?.cancel();
  }
}
