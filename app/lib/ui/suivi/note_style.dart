import 'package:material_ui/material_ui.dart';

import '../../domain/paper.dart';
import '../../domain/tracking.dart';

/// Couleurs des cases : < 10 rouge, 10 à 14 orange, > 14 vert.
/// Le chiffre reste toujours écrit : la couleur n'est jamais la seule information.
Color noteBackground(double note) => switch (levelOf(note)) {
  NoteLevel.faible => const Color(0xFFFAD4D0),
  NoteLevel.moyen => const Color(0xFFFCE3B6),
  NoteLevel.bon => const Color(0xFFCDEBCF),
};

String formatNote(double? n) => n == null ? '' : formatPoints(n);
