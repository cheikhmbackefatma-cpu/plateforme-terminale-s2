import 'pdf_paper.dart';

/// Session du bac : normale ou de remplacement.
enum BacSession {
  normale('Session normale'),
  remplacement('Session de remplacement');

  const BacSession(this.label);
  final String label;
}

/// Matières proposées à la publication (les maths d'abord).
const bacSubjects = ['Mathématiques', 'Sciences physiques', 'SVT'];

/// Épreuve du bac publiée dans BacSen, avec sa correction (parfois à venir).
class BacPaper extends PdfPaper {
  const BacPaper({
    required super.id,
    required this.year,
    required super.pages,
    this.session = BacSession.normale,
    this.subject = 'Mathématiques',
    super.correctionPages,
  });

  final int year;
  final BacSession session;
  final String subject;

  @override
  String get heading => 'Bac $year';
  @override
  String get subheading => '${session.label} · $subject';
  @override
  String get cardTitle => session.label;
  @override
  String get cardDetail => '$subject · Terminale S2';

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

List<PaperGroup<BacPaper>> _groups(List<BacPaper> papers) => [
  for (final g in groupByYear(papers))
    (filter: '${g.year}', title: 'Bac ${g.year}', papers: g.papers),
];

const bacsenArea = PaperArea<BacPaper>(
  name: 'BacSen',
  path: 'bacsen',
  group: _groups,
  sqlFile: 'bacsen.sql',
  profSubtitle: 'Épreuves publiées aux élèves',
  studentSubtitle: 'Les épreuves du bac, par année',
  paperTitle: 'Épreuve',
  publishTitle: 'Publier une épreuve',
  editTitle: 'Modifier l\'épreuve',
  deleteTooltip: 'Supprimer l\'épreuve',
  deleteTitle: 'Supprimer cette épreuve ?',
  deleteText: 'L\'épreuve et sa correction disparaissent pour tous les élèves.',
  deleted: 'Épreuve supprimée.',
  published: 'Publié : les élèves voient l\'épreuve dans BacSen.',
  choosePdf: 'Choisissez d\'abord le PDF de l\'épreuve.',
  pdfDetail: 'PDF de l\'épreuve',
  pdfPurpose: 'Le sujet que les élèves liront dans BacSen.',
  pdfName: 'Sujet de l\'épreuve',
  correctionName: 'Correction de l\'épreuve',
  publishedTag: 'Épreuve publiée',
  unavailable: 'Épreuve indisponible.',
  kept: 'Épreuve gardée : elle s\'ouvre sans internet.',
  alreadyKept: 'Cette épreuve s\'ouvre déjà sans internet.',
  all: 'Toutes',
  empty: 'Aucune épreuve pour le moment',
  emptyStudent: 'Elles apparaîtront ici dès leur publication.',
  soon: 'Les épreuves arrivent bientôt',
  offline: 'Épreuves indisponibles hors ligne',
  offlineNote:
      'Hors ligne : seules les épreuves gardées sur l\'appareil s\'ouvrent.',
);
