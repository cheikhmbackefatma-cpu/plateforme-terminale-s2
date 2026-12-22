import 'package:flutter_math_fork/flutter_math.dart';
import 'package:material_ui/material_ui.dart';

/// Morceau d'un texte : texte simple ou formule LaTeX.
class MathSegment {
  const MathSegment(this.text, {this.isMath = false, this.display = false});

  final String text;
  final bool isMath;

  /// Formule centrée sur sa ligne ($$...$$).
  final bool display;
}

/// Découpe « Soit $f(x)=\ln x$ » en texte et formules ($...$ ou $$...$$).
List<MathSegment> splitMath(String input) {
  final re = RegExp(r'\$\$(.+?)\$\$|\$(.+?)\$', dotAll: true);
  final out = <MathSegment>[];
  var last = 0;
  for (final m in re.allMatches(input)) {
    if (m.start > last) out.add(MathSegment(input.substring(last, m.start)));
    final display = m.group(1) != null;
    out.add(
      MathSegment(
        (m.group(1) ?? m.group(2))!.trim(),
        isMath: true,
        display: display,
      ),
    );
    last = m.end;
  }
  if (last < input.length) out.add(MathSegment(input.substring(last)));
  return out;
}

/// Affiche un texte contenant des formules LaTeX, rendu sur l'appareil (hors ligne).
class MathText extends StatelessWidget {
  const MathText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    final spans = <InlineSpan>[];
    for (final s in splitMath(text)) {
      if (!s.isMath) {
        spans.add(TextSpan(text: s.text));
        continue;
      }
      final math = Math.tex(
        s.text,
        mathStyle: s.display ? MathStyle.display : MathStyle.text,
        textScaleFactor: 1.15,
        textStyle: base,
        onErrorFallback: (err) => Text(
          '\$${s.text}\$',
          style: base.copyWith(color: Theme.of(context).colorScheme.error),
        ),
      );
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: s.display
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Center(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: math,
                    ),
                  ),
                )
              : math,
        ),
      );
      if (s.display) spans.add(const TextSpan(text: '\n'));
    }
    return Text.rich(TextSpan(style: base, children: spans));
  }
}

/// Titre saisi sans \$ : « (x+1)e^{-x} » s'affiche avec de vrais exposants.
class MathTitle extends StatelessWidget {
  const MathTitle(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  static final _sup = RegExp(r'\^(?:\{([^{}]*)\}|(\w))');

  @override
  Widget build(BuildContext context) {
    if (text.contains(r'$')) return MathText(text, style: style);
    final size = style.fontSize ?? 15;
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _sup.allMatches(text)) {
      spans
        ..add(TextSpan(text: text.substring(last, m.start)))
        ..add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Transform.translate(
              offset: Offset(0, -size * 0.4),
              child: Text(
                (m.group(1) ?? m.group(2)!).replaceAll('-', '−'),
                style: style.copyWith(fontSize: size * 0.75),
              ),
            ),
          ),
        );
      last = m.end;
    }
    spans.add(TextSpan(text: text.substring(last)));
    return Text.rich(TextSpan(style: style, children: spans));
  }
}
