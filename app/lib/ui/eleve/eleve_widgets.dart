import 'package:material_ui/material_ui.dart';

import '../../domain/paper.dart';
import '../desktop.dart';
import '../suivi/note_style.dart';
import '../widgets/maquette.dart';
import '../widgets/math_text.dart';

/// Composants communs aux pages de l'élève, sur téléphone et sur ordinateur :
/// mêmes cadres blancs, mêmes bords et mêmes pastilles que les pages du prof.
const eleveGreen = Color(0xFF2E7D32);
const eleveSecondary = TextStyle(
  fontSize: 14,
  height: 1.3,
  color: Maquette.grey,
);
const eleveRowLine = Divider(height: 1, color: Color(0xFFE6EAF3));

/// « 1 pt », « 2 pts », « 0,5 pt ».
String pointsLabel(double p) => '${formatPoints(p)} pt${p >= 2 ? 's' : ''}';

/// Nombre écrit à la française, sans arrondi : 2.5 → « 2,5 », 3.0 → « 3 ».
String frenchNumber(double? n) =>
    '${n ?? ''}'.replaceFirst(RegExp(r'\.0$'), '').replaceAll('.', ',');

/// Cadre blanc bordé. [accent] : liseré de couleur à gauche.
class StudentCard extends StatelessWidget {
  const StudentCard({
    super.key,
    required this.child,
    this.onTap,
    this.accent,
    this.color = Colors.white,
    this.padding = const EdgeInsets.all(14),
    this.margin = const EdgeInsets.only(bottom: 10),
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color? accent;
  final Color color;
  final EdgeInsets padding;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final body = Container(
      decoration: accent == null
          ? null
          : BoxDecoration(
              border: Border(left: BorderSide(color: accent!, width: 4)),
            ),
      padding: padding,
      child: child,
    );
    return Padding(
      padding: margin,
      child: Material(
        color: color,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: accent == null
              ? desktopLine
              : BorderSide(color: accent!.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: onTap == null ? body : InkWell(onTap: onTap, child: body),
      ),
    );
  }
}

/// Icône dans un carré arrondi de couleur claire, en tête de carte.
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.background = maquetteTint,
    this.foreground = maquetteTintText,
  });

  const IconTile.ok(this.icon, {super.key})
    : background = const Color(0xFFDDF1DE),
      foreground = eleveGreen;

  const IconTile.warning(this.icon, {super.key})
    : background = const Color(0xFFFFE3C2),
      foreground = const Color(0xFFB85200);

  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Icon(icon, size: 22, color: foreground),
  );
}

/// Note sur fond de couleur, comme dans les tableaux du prof.
class NoteBadge extends StatelessWidget {
  const NoteBadge(this.note, {super.key});

  final double note;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 40),
    height: 40,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      color: noteBackground(note),
      borderRadius: BorderRadius.circular(11),
    ),
    child: Center(
      widthFactor: 1,
      child: Text(
        formatNote(note),
        textScaler: TextScaler.noScaling,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: Colors.black87,
        ),
      ),
    ),
  );
}

/// Contenu d'une carte : icône, titre, détail, puis chevron ou bouton.
class CardLine extends StatelessWidget {
  const CardLine({
    super.key,
    required this.leading,
    required this.title,
    this.detail,
    this.trailing,
  });

  final Widget leading;
  final String title;
  final String? detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      leading,
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MathTitle(
              title,
              style: DefaultTextStyle.of(context).style.copyWith(
                fontSize: 15.5,
                height: 1.25,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (detail != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(detail!, style: eleveSecondary),
              ),
          ],
        ),
      ),
      if (trailing != null) ...[const SizedBox(width: 10), trailing!],
    ],
  );
}

const cardChevron = Icon(Icons.chevron_right, color: Maquette.blue);

/// Rien à afficher : icône, phrase courte, explication.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
  });

  final IconData icon;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconTile(icon),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        if (detail != null) ...[
          const SizedBox(height: 4),
          Text(detail!, textAlign: TextAlign.center, style: eleveSecondary),
        ],
      ],
    ),
  );
}

/// Cadre d'une question : numéro, barème, énoncé, puis la réponse.
class QuestionCard extends StatelessWidget {
  const QuestionCard({
    super.key,
    required this.number,
    required this.points,
    required this.prompt,
    this.hint,
    this.tag,
    required this.children,
  });

  final int number;
  final double points;
  final String prompt;
  final String? hint;

  /// État de la question (« Répondue », « Juste »…), à droite du numéro.
  final StatusTag? tag;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => StudentCard(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: 'Question $number',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: maquetteTintText,
                  ),
                  children: [
                    TextSpan(
                      text: '   ${pointsLabel(points)}',
                      style: eleveSecondary.copyWith(
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ?tag,
          ],
        ),
        const SizedBox(height: 10),
        MathText(
          prompt,
          style: DefaultTextStyle.of(context).style
              .copyWith(fontSize: 16, height: 1.45),
        ),
        if (hint != null) ...[
          const SizedBox(height: 4),
          Text(hint!, style: eleveSecondary),
        ],
        const SizedBox(height: 12),
        ...children,
      ],
    ),
  );
}

/// Énoncé commun à plusieurs questions, dans son propre cadre.
class StatementCard extends StatelessWidget {
  const StatementCard({
    super.key,
    required this.title,
    this.statement = '',
    this.children = const [],
  });

  final String title;
  final String statement;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => StudentCard(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(16),
    color: Maquette.blueTint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MathTitle(
          title,
          style: DefaultTextStyle.of(context).style.copyWith(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: maquetteTintText,
          ),
        ),
        if (statement.isNotEmpty) ...[
          const SizedBox(height: 8),
          MathText(
            statement,
            style: DefaultTextStyle.of(context).style
                .copyWith(fontSize: 16, height: 1.45),
          ),
        ],
        ...children,
      ],
    ),
  );
}

/// Réponse attendue et explication du corrigé, sous une question.
class ExplanationBox extends StatelessWidget {
  const ExplanationBox({super.key, this.expected, this.explanation = ''});

  final String? expected;
  final String explanation;

  @override
  Widget build(BuildContext context) {
    if (expected == null && explanation.isEmpty) return const SizedBox.shrink();
    final style = DefaultTextStyle.of(context).style
        .copyWith(fontSize: 15, height: 1.45);
    return NoticeBox(
      margin: const EdgeInsets.only(top: 12),
      color: Maquette.blueTint,
      accent: Maquette.blue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (expected != null)
            Text(expected!, style: style.copyWith(fontWeight: FontWeight.w600)),
          if (explanation.isNotEmpty) MathText(explanation, style: style),
        ],
      ),
    );
  }
}

/// Avancement : « 2 questions sur 5 » et sa barre.
class ProgressStrip extends StatelessWidget {
  const ProgressStrip({
    super.key,
    required this.label,
    required this.done,
    required this.total,
  });

  final String label;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: eleveSecondary.copyWith(fontSize: 13.5)),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
          minHeight: 6,
          value: total == 0 ? 0 : done / total,
          color: Maquette.blue,
          backgroundColor: maquetteTint,
        ),
      ),
    ],
  );
}

/// Temps restant, bien lisible dans la barre bleue ; rouge à la fin.
class ExamClock extends StatelessWidget {
  const ExamClock(this.text, {super.key, this.urgent = false});

  final String text;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    final color = urgent ? Maquette.red : maquetteTintText;
    return Container(
      margin: const EdgeInsets.only(right: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: urgent ? Maquette.redBg : Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 18, color: color),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
