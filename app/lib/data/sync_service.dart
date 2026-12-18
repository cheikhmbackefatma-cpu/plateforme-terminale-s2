import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../core/erreurs.dart';
import '../domain/attempt.dart';
import 'evaluation_repository.dart';

/// Envoie automatiquement les copies en attente dès que le réseau revient.
/// Une copie n'est retirée de la file qu'après confirmation du serveur ; le
/// serveur ignore un renvoi (même identifiant) : ni perte, ni doublon.
class SyncService extends ChangeNotifier {
  SyncService(this.repo, {Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final EvaluationRepository repo;
  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _timer;

  bool online = true;
  int pending = 0;
  bool syncing = false;
  String? lastError;

  Future<void> start() async {
    online = _isOnline(await _connectivity.checkConnectivity());
    _sub = _connectivity.onConnectivityChanged.listen((r) {
      final was = online;
      online = _isOnline(r);
      notifyListeners();
      if (online && !was) syncNow();
    });
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => syncNow());
    await syncNow();
  }

  static bool _isOnline(List<ConnectivityResult> r) =>
      r.any((c) => c != ConnectivityResult.none);

  Future<void> syncNow() async {
    if (syncing) return;
    syncing = true;
    try {
      final waiting = (await repo.localAttempts())
          .where((a) => a.status == AttemptStatus.aEnvoyer)
          .toList();
      pending = waiting.length;
      notifyListeners();
      if (!online) return;
      for (final a in waiting) {
        try {
          await repo.submit(a);
          pending--;
          lastError = null;
        } catch (e) {
          a.syncError = messageErreur(e);
          lastError = a.syncError;
          await repo.saveLocal(a);
        }
        notifyListeners();
      }
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    super.dispose();
  }
}
