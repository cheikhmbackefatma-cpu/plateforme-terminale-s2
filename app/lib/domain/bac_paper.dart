/// Session du bac : normale ou de remplacement.
enum BacSession {
  normale('Session normale'),
  remplacement('Session de remplacement');

  const BacSession(this.label);
  final String label;
}

/// Matières proposées à la publication (les maths d'abord).
const bacSubjects = ['Mathématiques', 'Sciences physiques', 'SVT'];

/// Épreuve du bac publiée dans BACSEN, avec sa correction (parfois à venir).
/// Les PDF sont gardés en pages (images), lisibles partout et hors ligne.
class BacPaper {
  const BacPaper({
    required this.id,
    required this.year,
    required this.pages,
    this.session = BacSession.normale,
    this.subject = 'Mathématiques',
    this.correctionPages = const [],
  });

  final String id;
  final int year;
  final BacSession session;
  final String subject;
  final List<String> pages;
  final List<String> correctionPages;

  bool get hasCorrection => correctionPages.isNotEmpty;
  List<String> get allPages => [...pages, ...correctionPages];

  factory BacPaper.fromJson(Map<String, dynamic> j) => BacPaper(
    id: j['id'] as String,
    year: j['year'] as int,
    session: j['session'] == 'remplacement'
        ? BacSession.remplacement
        : BacSession.normale,
    subject: j['subject'] as String,
    pages: (j['pages'] as List).cast<String>(),
    correctionPages: (j['correction_pages'] as List? ?? []).cast<String>(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'year': year,
    'session': session.name,
    'subject': subject,
    'pages': pages,
    'correction_pages': correctionPages,
  };
}

/// Épreuves groupées par année, la plus récente d'abord ; dans une année,
/// session normale puis remplacement.
List<({int year, List<BacPaper> papers})> groupByYear(
  Iterable<BacPaper> papers,
) {
  final byYear = <int, List<BacPaper>>{};
  for (final p in papers) {
    byYear.putIfAbsent(p.year, () => []).add(p);
  }
  final years = byYear.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final y in years)
      (
        year: y,
        papers: byYear[y]!
          ..sort((a, b) {
            final s = a.session.index.compareTo(b.session.index);
            return s != 0 ? s : a.subject.compareTo(b.subject);
          }),
      ),
  ];
}
