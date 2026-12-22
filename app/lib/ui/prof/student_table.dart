import 'package:material_ui/material_ui.dart';

import '../../core/identifiant.dart';
import '../../data/models.dart';
import '../../domain/connexion.dart';
import '../desktop.dart';
import '../desktop_widgets.dart';
import '../eleve/profil_page.dart' show initials;
import '../widgets/maquette.dart';

/// Élèves en tableau (ordinateur) : contact, classe, connexion, mot de passe
/// et dernière copie, chacun dans sa colonne.
class StudentTable extends StatelessWidget {
  const StudentTable({
    super.key,
    required this.students,
    required this.now,
    this.classOf,
    this.actions,
    this.scrollable = false,
  });

  final List<StudentRow> students;
  final DateTime now;

  /// Classe(s) affichée(s) ; sans elle, pas de colonne « Classe ».
  final String Function(StudentRow s)? classOf;
  final Widget Function(StudentRow s)? actions;
  final bool scrollable;

  @override
  Widget build(BuildContext context) => DesktopTable(
    scrollable: scrollable,
    columns: [
      const ('Élève', 6),
      const ('Contact', 5),
      if (classOf != null) const ('Classe', 3),
      const ('Connexion', 5),
      const ('Mot de passe', 3),
      const ('Dernière copie', 4),
    ],
    rows: [
      for (final s in students)
        (
          onTap: null,
          cells: [
            Row(
              children: [
                RowBadge(text: initials(s.fullName)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    nomPropre(s.fullName),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              s.phone != null
                  ? Identifiant.formatPhone(s.phone!)
                  : s.email ?? '—',
            ),
            if (classOf != null) Text(classOf!(s)),
            _connexion(s),
            s.mustChangePassword
                ? const Tooltip(
                    message:
                        'L\'élève garde le mot de passe que vous avez '
                        'envoyé.',
                    child: StatusTag.todo('Provisoire'),
                  )
                : const StatusTag.ok('Personnel'),
            _copies(s),
          ],
        ),
    ],
    actions: actions == null ? null : [for (final s in students) actions!(s)],
  );

  Widget _connexion(StudentRow s) {
    final etat = etatConnexion(s, now);
    final online = etat == EtatConnexion.enLigne;
    // Jamais connecté : rond vide. Le rouge ferait croire à une erreur.
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: online
                ? const Color(0xFF2E7D32)
                : etat == EtatConnexion.jamais
                ? null
                : const Color(0xFF9AA3B5),
            border: etat == EtatConnexion.jamais
                ? Border.all(color: const Color(0xFF9AA3B5), width: 1.5)
                : null,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            libelleConnexion(s, now),
            style: TextStyle(
              color: online ? const Color(0xFF1B5E20) : Maquette.grey,
              fontWeight: online ? FontWeight.w600 : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _copies(StudentRow s) => s.pendingCopies > 0
      ? Text(
          '${compte(s.pendingCopies, 'copie')} à envoyer',
          style: const TextStyle(color: Color(0xFFB85200)),
        )
      : Text(
          s.lastCopyAt == null ? '—' : quand(s.lastCopyAt!, now),
          style: const TextStyle(color: Maquette.grey),
        );
}
