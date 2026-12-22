import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../domain/connexion.dart';
import '../desktop_widgets.dart';

/// Pastille de couleur : vert en ligne, gris sinon, rouge jamais connecté.
class PastilleConnexion extends StatelessWidget {
  const PastilleConnexion({super.key, required this.etat});

  final EtatConnexion etat;

  @override
  Widget build(BuildContext context) {
    final color = switch (etat) {
      EtatConnexion.enLigne => Colors.green,
      EtatConnexion.recent => Colors.blueGrey,
      EtatConnexion.ancien => Colors.orange,
      EtatConnexion.jamais => Colors.red,
    };
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// Icône de l'élève avec sa pastille de connexion.
class AvatarConnexion extends StatelessWidget {
  const AvatarConnexion({super.key, required this.student, required this.now});

  final StudentRow student;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        children: [
          const Center(child: Icon(Icons.person)),
          Positioned(
            right: 2,
            bottom: 2,
            child: PastilleConnexion(etat: etatConnexion(student, now)),
          ),
        ],
      ),
    );
  }
}

/// Lignes sous le nom de l'élève : connexion, mot de passe, copies.
class DetailsConnexion extends StatelessWidget {
  const DetailsConnexion({
    super.key,
    required this.student,
    required this.now,
    this.premiereLigne,
  });

  final StudentRow student;
  final DateTime now;

  /// Texte affiché avant (identifiant, classe…).
  final String? premiereLigne;

  @override
  Widget build(BuildContext context) {
    final s = student;
    final small = Theme.of(context).textTheme.bodySmall;
    final warn = small?.copyWith(color: Colors.orange.shade900);
    final etat = etatConnexion(s, now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (premiereLigne != null && premiereLigne!.isNotEmpty)
          Text(premiereLigne!),
        Text(
          libelleConnexion(s, now),
          style: etat == EtatConnexion.enLigne
              ? small?.copyWith(
                  color: Colors.green.shade800,
                  fontWeight: FontWeight.bold,
                )
              : small,
        ),
        if (s.mustChangePassword)
          Text('Mot de passe provisoire pas encore changé', style: warn),
        if (s.pendingCopies > 0)
          Text(
            s.pendingCopies == 1
                ? '1 copie terminée pas encore envoyée'
                : '${s.pendingCopies} copies terminées pas encore envoyées',
            style: warn,
          ),
        if (s.lastCopyAt != null)
          Text(
            'Dernière copie reçue ${quand(s.lastCopyAt!, now)}',
            style: small,
          ),
      ],
    );
  }
}

/// Résumé et filtres en haut de la liste.
class ResumeConnexion extends StatelessWidget {
  const ResumeConnexion({
    super.key,
    required this.students,
    required this.now,
    required this.filtre,
    required this.onFiltre,
    this.misAJour,
  });

  final List<StudentRow> students;
  final DateTime now;
  final FiltreConnexion filtre;
  final ValueChanged<FiltreConnexion> onFiltre;
  final DateTime? misAJour;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final f in FiltreConnexion.values)
              if (f == FiltreConnexion.tous ||
                  f == filtre ||
                  students.any((s) => correspond(s, f, now)))
                ChoiceChip(
                  label: Text(
                    '${libelleFiltre(f)} '
                    '(${students.where((s) => correspond(s, f, now)).length})',
                  ),
                  selected: filtre == f,
                  onSelected: (_) => onFiltre(f),
                ),
          ],
        ),
        if (misAJour != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Mis à jour à ${misAJour!.hour.toString().padLeft(2, '0')}:'
              '${misAJour!.minute.toString().padLeft(2, '0')}. « En ligne » = '
              'app ouverte avec du réseau dans les 7 dernières minutes.',
              style: small,
            ),
          ),
      ],
    );
  }
}

/// Les mêmes filtres sur ordinateur.
class FiltresConnexion extends StatelessWidget {
  const FiltresConnexion({
    super.key,
    required this.students,
    required this.now,
    required this.filtre,
    required this.onFiltre,
  });

  final List<StudentRow> students;
  final DateTime now;
  final FiltreConnexion filtre;
  final ValueChanged<FiltreConnexion> onFiltre;

  @override
  Widget build(BuildContext context) => FilterTabs<FiltreConnexion>(
    value: filtre,
    items: [
      for (final f in FiltreConnexion.values)
        if (students.where((s) => correspond(s, f, now)).length case final n
            when n > 0 || f == FiltreConnexion.tous || f == filtre)
          (f, libelleFiltre(f), n),
    ],
    onChanged: onFiltre,
  );
}

/// Heure de mise à jour et sens de « En ligne », sous le tableau.
class NoteConnexion extends StatelessWidget {
  const NoteConnexion({super.key, this.misAJour});

  final DateTime? misAJour;

  @override
  Widget build(BuildContext context) {
    final t = misAJour;
    if (t == null) return const SizedBox.shrink();
    String two(int n) => n.toString().padLeft(2, '0');
    return Text(
      'Mis à jour à ${two(t.hour)}:${two(t.minute)}. « En ligne » : application '
      'ouverte avec du réseau dans les 7 dernières minutes.',
      style: const TextStyle(fontSize: 13, color: Color(0xFF666666)),
    );
  }
}
