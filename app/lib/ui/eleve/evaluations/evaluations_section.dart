import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../data/evaluation_repository.dart';
import '../../../data/sync_service.dart';
import '../../../domain/attempt.dart';
import '../../../domain/evaluation_package.dart';
import '../../widgets/common.dart';
import 'paper_capture_page.dart';

String formatDate(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)} à ${two(d.hour)}h${two(d.minute)}';
}

/// Bandeau : en ligne / hors ligne, copies en attente d'envoi.
class SyncBanner extends StatelessWidget {
  const SyncBanner({super.key, required this.sync});

  final SyncService sync;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        return Card(
          color: sync.online
              ? scheme.secondaryContainer
              : scheme.errorContainer,
          child: ListTile(
            dense: true,
            leading: Icon(sync.online ? Icons.cloud_done : Icons.cloud_off),
            title: Text(sync.online ? 'En ligne' : 'Hors ligne'),
            subtitle: Text(
              sync.pending == 0
                  ? 'Toutes vos copies sont envoyées'
                  : '${sync.pending} copie(s) en attente d\'envoi'
                        '${sync.lastError != null ? ' : ${sync.lastError}' : ''}',
            ),
            trailing: sync.pending > 0 && sync.online
                ? IconButton(
                    tooltip: 'Envoyer maintenant',
                    icon: sync.syncing
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync),
                    onPressed: sync.syncNow,
                  )
                : null,
          ),
        );
      },
    );
  }
}

/// Liste des évaluations de l'élève : à faire, en cours, terminées.
class EvaluationsSection extends StatefulWidget {
  const EvaluationsSection({
    super.key,
    required this.repo,
    required this.sync,
    this.studentName = '',
  });

  final EvaluationRepository repo;
  final SyncService sync;
  final String studentName;

  @override
  State<EvaluationsSection> createState() => EvaluationsSectionState();
}

class _Item {
  _Item(this.info, this.downloaded, this.local, this.server, this.reopen);

  final EvaluationInfo info;
  final bool downloaded;
  final LocalAttempt? local;
  final AttemptRow? server;

  /// Copie renvoyée par le prof, pas encore reprise sur cet appareil.
  final ReopenInfo? reopen;
}

class EvaluationsSectionState extends State<EvaluationsSection> {
  late Future<(List<_Item>, bool)> _future = _load();
  final _busy = <String>{};

  Future<(List<_Item>, bool)> _load() async {
    final (list, fromCache) = await widget.repo.studentList();
    final locals = await widget.repo.localAttempts();
    var server = <AttemptRow>[];
    if (!fromCache) {
      try {
        server = await widget.repo.myServerAttempts();
      } catch (_) {}
    }
    final reopens = await widget.repo.reopenInfos();
    final items = <_Item>[];
    for (final e in list) {
      final local = locals.where((a) => a.evaluationId == e.id).firstOrNull;
      final srv = server.where((a) => a.evaluationId == e.id).firstOrNull;
      final reopen = reopens[srv?.id ?? local?.id];
      items.add(
        _Item(
          e,
          await widget.repo.isDownloaded(e.id),
          local,
          srv,
          reopen != null && reopen.pendingFor(local) ? reopen : null,
        ),
      );
    }
    return (items, fromCache);
  }

  void reload() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    widget.sync.addListener(_onSync);
  }

  int _lastPending = 0;
  void _onSync() {
    if (widget.sync.pending < _lastPending) reload();
    _lastPending = widget.sync.pending;
  }

  @override
  void dispose() {
    widget.sync.removeListener(_onSync);
    super.dispose();
  }

  Future<void> _download(EvaluationInfo e) async {
    setState(() => _busy.add(e.id));
    try {
      await widget.repo.download(e.id);
      if (mounted) {
        showInfo(context, '« ${e.title} » est disponible hors ligne.');
      }
      reload();
    } catch (err) {
      if (mounted) showError(context, err);
    } finally {
      if (mounted) setState(() => _busy.remove(e.id));
    }
  }

  Future<void> _start(
    EvaluationInfo e,
    LocalAttempt? existing, {
    ReopenInfo? reopen,
  }) async {
    // Copie renvoyée absente du téléphone : on la récupère tant qu'internet
    // est là (avant le mode avion).
    if (reopen != null && existing == null) {
      setState(() => _busy.add(e.id));
      try {
        existing = await widget.repo.fetchServerCopy(
          reopen.attemptId,
          e.durationMinutes,
        );
        await widget.repo.saveLocal(existing);
      } catch (_) {
        if (mounted) {
          showInfo(
            context,
            'Activez internet un instant pour récupérer votre copie, '
            'puis remettez le mode avion.',
          );
        }
        return;
      } finally {
        if (mounted) setState(() => _busy.remove(e.id));
      }
    }
    if (!mounted) return;
    final ready = await context.push<bool>('/eleve/preparation', extra: e);
    if (ready != true || !mounted) return;
    final code = await _askCode(e);
    if (code == null || !mounted) return;
    setState(() => _busy.add(e.id));
    try {
      final pkg = await widget.repo.open(e.id, code);
      var attempt = existing;
      if (attempt == null) {
        final id = const Uuid().v4();
        attempt = LocalAttempt(
          id: id,
          evaluationId: e.id,
          startedAt: DateTime.now(),
          durationMinutes: pkg.durationMinutes,
          questionOrder: buildQuestionOrder(
            pkg.exercises,
            shuffle: pkg.shuffle,
            seed: id,
          ),
        );
        await widget.repo.saveLocal(attempt);
      }
      if (attempt.questionOrder.isEmpty) {
        attempt.questionOrder.addAll(
          buildQuestionOrder(
            pkg.exercises,
            shuffle: pkg.shuffle,
            seed: attempt.id,
          ),
        );
      }
      if (reopen != null && attempt.reopenRound < reopen.count) {
        attempt.reopen(
          round: reopen.count,
          minutes: reopen.minutes ?? e.durationMinutes,
          now: DateTime.now(),
        );
        await widget.repo.saveLocal(attempt);
      }
      if (!mounted) return;
      await context.push(
        '/eleve/epreuve',
        extra: (package: pkg, attempt: attempt),
      );
      widget.sync.syncNow();
      reload();
    } on WrongAccessCode {
      if (mounted) showInfo(context, 'Clé d\'accès incorrecte.');
    } catch (err) {
      if (mounted) showError(context, err);
    } finally {
      if (mounted) setState(() => _busy.remove(e.id));
    }
  }

  Future<String?> _askCode(EvaluationInfo e) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(e.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Durée : ${e.durationMinutes} min. Le chrono démarre dès '
              'l\'ouverture et continue même si vous quittez l\'application.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Clé d\'accès donnée par le professeur',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text),
            child: const Text('Commencer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(List<_Item>, bool)>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.cloud_off),
              title: Text('Évaluations indisponibles hors ligne'),
              subtitle: Text(
                'Connectez-vous une première fois avec internet pour les voir.',
              ),
            ),
          );
        }
        final (items, fromCache) = snap.data!;
        if (items.isEmpty) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.assignment_outlined),
              title: Text('Aucune évaluation pour le moment'),
            ),
          );
        }
        return Column(
          children: [
            if (fromCache)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Liste enregistrée sur le téléphone (hors ligne).'),
              ),
            for (final it in items) _card(context, it),
          ],
        );
      },
    );
  }

  Widget _card(BuildContext context, _Item it) {
    final e = it.info;
    final now = DateTime.now();
    final busy = _busy.contains(e.id);
    final local = it.local;
    final reopen = it.reopen;
    final note = it.server?.note20 ?? local?.note20;
    final resumed = local != null && local.status == AttemptStatus.enCours;
    final finished =
        reopen == null && !resumed && (it.server != null || local != null);

    String status;
    Widget? action;
    final paperMissing =
        e.hasPaper &&
        local != null &&
        local.status != AttemptStatus.enCours &&
        local.paperPages == null;
    if (reopen != null) {
      final minutes = reopen.minutes ?? e.durationMinutes;
      if (!it.downloaded) {
        status =
            'Copie renvoyée par le professeur · téléchargez le devoir pour '
            'la reprendre';
        action = FilledButton.tonal(
          onPressed: busy ? null : () => _download(e),
          child: const Text('Télécharger'),
        );
      } else {
        status = 'Copie renvoyée par le professeur · $minutes min accordées';
        action = FilledButton(
          onPressed: busy ? null : () => _start(e, local, reopen: reopen),
          child: const Text('Reprendre'),
        );
      }
    } else if (finished) {
      final auto = it.server?.autoScore ?? local?.autoScore;
      final autoTotal = it.server?.autoTotal ?? local?.autoTotal;
      status = note != null
          ? 'Terminée · note ${note.toStringAsFixed(2)} / 20'
          : e.hasPaper && auto != null
          ? 'Partie automatique : $auto / $autoTotal · copie papier en correction'
          : 'Terminée · copie en attente d\'envoi';
      if (paperMissing) {
        status = '$status · photos de la copie manquantes';
        action = FilledButton.tonal(
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute<bool>(
                builder: (_) => PaperCapturePage(
                  repo: widget.repo,
                  attempt: local,
                  title: e.title,
                  studentName: widget.studentName,
                ),
              ),
            );
            widget.sync.syncNow();
            reload();
          },
          child: const Text('Photographier'),
        );
      }
      if (action == null &&
          it.server != null &&
          e.isClosed(now) &&
          (local == null || local.status == AttemptStatus.envoyee)) {
        action = TextButton(
          onPressed: () => context.push('/eleve/corrige/${it.server!.id}'),
          child: const Text('Corrigé'),
        );
      }
    } else if (resumed) {
      status = 'En cours · ${local.remainingSeconds(now) ~/ 60} min restantes';
      action = FilledButton(
        onPressed: busy ? null : () => _start(e, local),
        child: const Text('Reprendre'),
      );
    } else if (e.isClosed(now)) {
      status = 'Fermée depuis le ${formatDate(e.closesAt)}';
    } else if (!it.downloaded) {
      status =
          'À télécharger avant l\'épreuve'
          '${e.packageSize != null ? ' (${(e.packageSize! / 1024).ceil()} Ko)' : ''}';
      action = FilledButton.tonal(
        onPressed: busy ? null : () => _download(e),
        child: busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Télécharger'),
      );
    } else if (!e.isOpen(now)) {
      status = 'Téléchargée · ouvre le ${formatDate(e.opensAt)}';
    } else {
      status = 'Prête · à faire avant le ${formatDate(e.closesAt)}';
      action = FilledButton(
        onPressed: busy ? null : () => _start(e, null),
        child: const Text('Commencer'),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  reopen != null
                      ? Icons.replay
                      : finished
                      ? Icons.task_alt
                      : it.downloaded
                      ? Icons.offline_pin
                      : Icons.assignment,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text('${e.durationMinutes} min · $status'),
                    ],
                  ),
                ),
              ],
            ),
            if (action != null)
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SizedBox(width: 160, child: action),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
