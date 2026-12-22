import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../data/evaluation_repository.dart';
import '../../../data/sync_service.dart';
import '../../../domain/attempt.dart';
import '../../../domain/evaluation_package.dart';
import '../../../domain/paper.dart';
import '../../desktop.dart';
import '../../desktop_widgets.dart' show compte;
import '../../widgets/common.dart';
import '../../widgets/maquette.dart';
import '../eleve_widgets.dart';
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
        final ok = sync.online && sync.pending == 0;
        final text = sync.pending == 0
            ? 'Toutes vos copies sont envoyées'
            : '${compte(sync.pending, 'copie')} en attente d\'envoi'
                  '${sync.lastError != null ? ' : ${sync.lastError}' : ''}';
        return StudentCard(
          accent: ok ? eleveGreen : Maquette.orange,
          color: ok ? Maquette.onlineBg : Maquette.orangeBg,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Icon(
                sync.online ? Icons.cloud_done : Icons.cloud_off,
                size: 22,
                color: ok ? eleveGreen : const Color(0xFFB85200),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: sync.online ? 'En ligne' : 'Hors ligne',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                    children: [
                      TextSpan(
                        text: ' · $text',
                        style: const TextStyle(fontWeight: FontWeight.normal),
                      ),
                    ],
                  ),
                ),
              ),
              if (sync.pending > 0 && sync.online)
                IconButton(
                  tooltip: 'Envoyer maintenant',
                  icon: sync.syncing
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                  onPressed: sync.syncNow,
                ),
            ],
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
              style: eleveSecondary,
              'Durée : ${e.durationMinutes} min. Le chrono démarre dès '
              'l\'ouverture et continue même si vous quittez l\'application.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                letterSpacing: 2,
                fontWeight: FontWeight.w600,
              ),
              decoration: const InputDecoration(
                labelText: 'Clé d\'accès',
                helperText: 'Donnée par le professeur',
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
          return const StudentCard(
            child: EmptyState(
              icon: Icons.cloud_off,
              title: 'Évaluations indisponibles hors ligne',
              detail: 'Connectez-vous une première fois avec internet pour les voir.',
            ),
          );
        }
        final (items, fromCache) = snap.data!;
        if (items.isEmpty) {
          return const StudentCard(
            child: EmptyState(
              icon: Icons.assignment_outlined,
              title: 'Aucune évaluation pour le moment',
              detail: 'Elles apparaîtront ici dès leur publication.',
            ),
          );
        }
        final returned = items.where((i) => i.reopen != null).toList();
        final others = items.where((i) => i.reopen == null).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (returned.isNotEmpty) ...[
              const SectionTitle('À reprendre'),
              for (final it in returned) _card(context, it),
            ],
            const SectionTitle('Mes évaluations'),
            if (fromCache)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Liste enregistrée sur l\'appareil (hors ligne).',
                  style: eleveSecondary,
                ),
              ),
            if (others.isEmpty)
              const Text('Aucune autre évaluation.', style: eleveSecondary)
            else if (isDesktop(context))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _table(others),
              )
            else
              for (final it in others) _card(context, it),
          ],
        );
      },
    );
  }

  /// Tableau des évaluations (ordinateur), comme ceux du prof.
  Widget _table(List<_Item> items) => DesktopTable(
    columns: const [('Évaluation', 6), ('État', 3), ('À savoir', 5), ('', 4)],
    rows: [
      for (final it in items)
        if (_describe(it) case final d)
          (
            onTap: null,
            cells: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: CardLine(
                  leading: d.leading,
                  title: it.info.title,
                  detail: '${it.info.durationMinutes} min',
                ),
              ),
              d.tag,
              Text(_sentence(d.detail), style: eleveSecondary),
              Align(alignment: Alignment.centerRight, child: d.action),
            ],
          ),
    ],
  );

  static String _sentence(String s) => s[0].toUpperCase() + s.substring(1);

  /// Carte d'une évaluation (téléphone, et copie à reprendre partout).
  Widget _card(BuildContext context, _Item it) {
    final d = _describe(it);
    final returned = it.reopen != null;
    return StudentCard(
      color: returned ? Maquette.orangeBg : Colors.white,
      accent: returned ? Maquette.orange : null,
      child: Column(
        children: [
          CardLine(
            leading: d.leading,
            title: it.info.title,
            // Copie renvoyée : seul le temps accordé compte.
            detail: returned
                ? _sentence(d.detail)
                : '${it.info.durationMinutes} min · ${d.detail}',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: d.tag),
              if (d.action != null) ...[const SizedBox(width: 8), d.action!],
            ],
          ),
        ],
      ),
    );
  }

  /// Ce qui est affiché pour une évaluation : icône ou note, état, précision
  /// utile à l'élève et bouton.
  ({Widget leading, StatusTag tag, String detail, Widget? action}) _describe(
    _Item it,
  ) {
    final e = it.info;
    final now = DateTime.now();
    final busy = _busy.contains(e.id);
    final local = it.local;

    if (it.reopen case final reopen?) {
      return (
        leading: const IconTile.warning(Icons.replay),
        tag: const StatusTag.todo('Renvoyée par le professeur'),
        detail: it.downloaded
            ? '${reopen.minutes ?? e.durationMinutes} min accordées'
            : 'téléchargez le devoir pour la reprendre',
        action: it.downloaded
            ? PillButton(
                'Reprendre',
                onPressed: busy ? null : () => _start(e, local, reopen: reopen),
              )
            : PillButton(
                'Télécharger',
                tonal: true,
                onPressed: busy ? null : () => _download(e),
              ),
      );
    }
    if (local != null && local.status == AttemptStatus.enCours) {
      return (
        leading: const IconTile.warning(Icons.edit_note),
        tag: const StatusTag.todo('En cours'),
        detail: '${local.remainingSeconds(now) ~/ 60} min restantes',
        action: PillButton(
          'Reprendre',
          onPressed: busy ? null : () => _start(e, local),
        ),
      );
    }
    if (it.server != null || local != null) return _finished(it, now);
    if (e.isClosed(now)) {
      return (
        leading: const IconTile(
          Icons.lock_outline,
          background: Maquette.greyBg,
          foreground: Maquette.grey,
        ),
        tag: const StatusTag('Fermée', bg: Maquette.greyBg, fg: Maquette.grey),
        detail: 'fermée depuis le ${formatDate(e.closesAt)}',
        action: null,
      );
    }
    final when = e.isOpen(now)
        ? 'à faire avant le ${formatDate(e.closesAt)}'
        : 'ouvre le ${formatDate(e.opensAt)}';
    if (!it.downloaded) {
      return (
        leading: const IconTile(Icons.cloud_download_outlined),
        tag: const StatusTag.neutral('À télécharger'),
        detail: [
          if (e.packageSize != null) '${(e.packageSize! / 1024).ceil()} Ko',
          when,
        ].join(' · '),
        action: PillButton(
          busy ? 'Un instant…' : 'Télécharger',
          tonal: true,
          onPressed: busy ? null : () => _download(e),
        ),
      );
    }
    if (!e.isOpen(now)) {
      return (
        leading: const IconTile(Icons.event_outlined),
        tag: const StatusTag.neutral('Téléchargée'),
        detail: when,
        action: null,
      );
    }
    return (
      leading: const IconTile.ok(Icons.timer_outlined),
      tag: const StatusTag.ok('Prête'),
      detail: when,
      action: PillButton(
        'Commencer',
        onPressed: busy ? null : () => _start(e, null),
      ),
    );
  }

  /// Copie rendue : note, partie déjà corrigée, photos ou corrigé.
  ({Widget leading, StatusTag tag, String detail, Widget? action}) _finished(
    _Item it,
    DateTime now,
  ) {
    final e = it.info;
    final local = it.local;
    final note = it.server?.note20 ?? local?.note20;
    final auto = it.server?.autoScore ?? local?.autoScore;
    final autoTotal = it.server?.autoTotal ?? local?.autoTotal;
    final sent = it.server != null || local?.status == AttemptStatus.envoyee;
    final photosMissing =
        e.hasPaper && local != null && local.paperPages == null;
    final result = note != null
        ? 'note ${note2(note)} / 20'
        : e.hasPaper && auto != null
        ? 'partie automatique : ${formatPoints(auto)} / '
              '${formatPoints(autoTotal ?? 0)}'
        : sent
        ? 'copie envoyée, note à venir'
        : 'copie en attente d\'envoi';
    return (
      leading: note != null
          ? NoteBadge(note)
          : photosMissing
          ? const IconTile.warning(Icons.photo_camera_outlined)
          : const IconTile(Icons.task_alt),
      tag: photosMissing
          ? const StatusTag.todo('Photos manquantes')
          : note != null
          ? const StatusTag.ok('Corrigée')
          : e.hasPaper && auto != null
          ? const StatusTag.todo('En correction')
          : const StatusTag.neutral('Rendue'),
      detail: result,
      action: photosMissing
          ? PillButton('Photographier', onPressed: () => _photograph(e, local))
          : it.server != null &&
                e.isClosed(now) &&
                (local == null || local.status == AttemptStatus.envoyee)
          ? PillButton(
              'Corrigé',
              tonal: true,
              onPressed: () => context.push('/eleve/corrige/${it.server!.id}'),
            )
          : null,
    );
  }

  Future<void> _photograph(EvaluationInfo e, LocalAttempt attempt) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<bool>(
        builder: (_) => PaperCapturePage(
          repo: widget.repo,
          attempt: attempt,
          title: e.title,
          studentName: widget.studentName,
        ),
      ),
    );
    widget.sync.syncNow();
    reload();
  }
}
