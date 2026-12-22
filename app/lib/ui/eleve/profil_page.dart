import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../data/auth_repository.dart';
import '../../data/models.dart';
import '../../domain/tracking.dart';
import '../../services.dart';
import '../desktop.dart';
import '../widgets/common.dart';
import '../widgets/maquette.dart';
import '../widgets/push_test.dart';
import '../../platform/push.dart';
import 'eleve_widgets.dart';
import 'sign_out.dart';

/// Initiales affichées à la place d'une photo : « Moussa Fall » → « MF ».
String initials(String fullName) {
  final words = fullName.trim().split(RegExp(r'\s+'));
  if (words.first.isEmpty) return '?';
  final first = words.first.characters.first;
  final last = words.length > 1 ? words.last.characters.first : '';
  return '$first$last'.toUpperCase();
}

/// Numéro sénégalais lisible : 221771234567 → « 77 123 45 67 ».
String readablePhone(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  final local = digits.length == 12 && digits.startsWith('221')
      ? digits.substring(3)
      : digits;
  if (local.length != 9) return phone;
  return '${local.substring(0, 2)} ${local.substring(2, 5)} '
      '${local.substring(5, 7)} ${local.substring(7)}';
}

/// « Mon profil » : l'élève voit son compte et ses chiffres. Son nom, son
/// numéro et sa classe sont gérés par le prof.
class ProfilPage extends StatefulWidget {
  const ProfilPage({super.key, required this.services});

  final AppServices services;

  @override
  State<ProfilPage> createState() => _ProfilPageState();
}

class _ProfilPageState extends State<ProfilPage> {
  List<SchoolClass> _classes = [];
  double? _average;
  int? _notes;
  int? _toResume;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Chaque chiffre est indépendant : hors ligne, ce qui manque reste « — ».
  Future<void> _load() async {
    final s = widget.services;
    final me = s.session.profile!;
    Future<void> part(Future<void> Function() read) async {
      try {
        await read();
        if (mounted) setState(() {});
      } catch (_) {}
    }

    await Future.wait([
      part(() async => s.push?.resync()),
      part(() async => _classes = await s.classes.myClasses()),
      part(() async {
        final d = await s.tracking.mine(me.id, me.fullName);
        final grid = TrackingGrid.build(
          evaluations: d.evaluations,
          students: d.students,
          results: d.results,
        );
        _average = grid.studentAverage(me.id);
        _notes = grid.curve(me.id).length;
      }),
      part(() async {
        final infos = await s.evaluations.reopenInfos();
        _toResume = infos.values.where((r) => r.open).length;
      }),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.services;
    final me = s.session.profile!;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mon profil'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.sync, ?s.push?.status]),
        builder: (context, _) {
          final desktop = isDesktop(context);
          final header = [
            _header(me, s.sync.online),
            EvenRow(
              children: [
                FigureTile(
                  label: 'Ma moyenne',
                  value: _average == null ? '—' : note2(_average!),
                  centered: true,
                ),
                FigureTile(
                  label: 'Notes reçues',
                  value: '${_notes ?? '—'}',
                  centered: true,
                ),
                FigureTile(
                  label: 'À reprendre',
                  value: '${_toResume ?? '—'}',
                  centered: true,
                ),
              ],
            ),
          ];
          final infos = [
            const SectionTitle('Mes informations'),
            _Rows([
              (
                icon: Icons.phone,
                label: 'Téléphone',
                value: me.phone == null
                    ? 'Non renseigné'
                    : readablePhone(me.phone!),
                onTap: null,
              ),
              (
                icon: Icons.mail_outline,
                label: 'E-mail',
                value: me.email ?? 'Non renseigné',
                onTap: null,
              ),
              (
                icon: Icons.event,
                label: 'Année scolaire',
                value: _classes.firstOrNull?.schoolYear ?? '—',
                onTap: null,
              ),
            ]),
          ];
          final account = [
            const SectionTitle('Mon compte'),
            _Rows([
              (
                icon: Icons.lock_reset,
                label: 'Changer mon mot de passe',
                value: null,
                onTap: () => context.push('/eleve/mot-de-passe'),
              ),
              (
                icon: s.sync.pending == 0
                    ? Icons.cloud_done
                    : Icons.cloud_upload,
                label: 'Copies à envoyer',
                value: s.sync.pending == 0 ? 'Aucune' : '${s.sync.pending}',
                onTap: null,
              ),
              if (s.push != null) ...[
                (
                  icon: (s.push!.status.value ?? '').startsWith('Activées')
                      ? Icons.notifications_active
                      : Icons.notifications_off,
                  label: 'Notifications',
                  value: s.push!.status.value ?? 'Vérification…',
                  onTap: null,
                ),
                if (PushService.supported)
                  (
                    icon: Icons.notification_add_outlined,
                    label: 'M\'envoyer une notification d\'essai',
                    value: null,
                    onTap: () => showPushTest(context, s),
                  ),
              ],
            ]),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 14),
              child: Text(
                'Une erreur dans votre nom ou votre numéro ? Demandez à votre '
                'professeur de la corriger.',
                style: TextStyle(color: Maquette.grey, fontSize: 13.5),
              ),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Maquette.red,
                side: const BorderSide(color: Maquette.red, width: 1.5),
                minimumSize: const Size.fromHeight(46),
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.logout),
              label: const Text('Se déconnecter'),
              onPressed: () => signOutEleve(context, s),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Center(
                child: SelectableText(
                  'Version ${AppConfig.buildLabel}',
                  style: const TextStyle(color: Maquette.grey, fontSize: 12.5),
                ),
              ),
            ),
          ];
          return MaquettePage(
            onRefresh: _load,
            wide: desktop,
            children: [
              if (desktop)
                TwoColumns(
                  leftFlex: 1,
                  rightFlex: 1,
                  left: [...header, ...infos],
                  right: account,
                )
              else ...[
                ...header,
                ...infos,
                ...account,
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _header(Profile me, bool online) {
    final color = online ? eleveGreen : Maquette.grey;
    return StudentCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: maquetteTint,
                foregroundColor: maquetteTintText,
                child: Text(
                  initials(me.fullName),
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Positioned(
                right: 1,
                bottom: 1,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  me.fullName,
                  style: const TextStyle(
                    fontSize: 20,
                    height: 1.2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  ['Élève', for (final c in _classes) c.name].join(' · '),
                  style: eleveSecondary,
                ),
                const SizedBox(height: 3),
                Text(
                  online ? 'En ligne' : 'Hors ligne',
                  style: TextStyle(
                    fontSize: 14,
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

typedef _RowData = ({
  IconData icon,
  String label,
  String? value,
  VoidCallback? onTap,
});

/// Lignes « libellé … valeur » dans une même carte.
class _Rows extends StatelessWidget {
  const _Rows(this.rows);
  final List<_RowData> rows;

  @override
  Widget build(BuildContext context) => StudentCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) eleveRowLine,
          InkWell(
            onTap: r.onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(r.icon, size: 22, color: Maquette.blue),
                    const SizedBox(width: 12),
                    if (r.value == null) ...[
                      Expanded(
                        child: Text(
                          r.label,
                          style: const TextStyle(fontSize: 15),
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: Maquette.blue),
                    ] else ...[
                      Text(
                        r.label,
                        style: eleveSecondary.copyWith(fontSize: 15),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          r.value!,
                          textAlign: TextAlign.end,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// L'élève remplace lui-même son mot de passe, depuis son profil.
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _visible = false;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.auth.updatePassword(_password.text);
      if (!mounted) return;
      showInfo(context, 'Mot de passe changé.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _decoration(String label, {String? helper}) =>
      InputDecoration(
        labelText: label,
        helperText: helper,
        suffixIcon: IconButton(
          tooltip: _visible ? 'Cacher' : 'Afficher',
          icon: Icon(
            _visible
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
          ),
          onPressed: () => setState(() => _visible = !_visible),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Changer mon mot de passe')),
      body: Form(
        key: _form,
        child: MaquettePage(
          children: [
            StudentCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CardLine(
                    leading: IconTile(Icons.lock_outline),
                    title: 'Votre mot de passe',
                    detail:
                        'Choisissez un mot de passe que vous seul connaissez.',
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _password,
                    obscureText: !_visible,
                    decoration: _decoration(
                      'Nouveau mot de passe',
                      helper: '8 caractères au minimum',
                    ),
                    validator: validatePassword,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _confirm,
                    obscureText: !_visible,
                    decoration: _decoration('Confirmer le mot de passe'),
                    validator: (v) => v != _password.text
                        ? 'Les mots de passe ne correspondent pas'
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: maquetteButton(Maquette.blue),
              onPressed: _busy ? null : _submit,
              child: boldLabel(_busy ? 'Enregistrement…' : 'Enregistrer'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: const Text('Annuler'),
            ),
          ],
        ),
      ),
    );
  }
}
