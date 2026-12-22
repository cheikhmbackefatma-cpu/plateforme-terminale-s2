import 'pdf_paper.dart';

/// Devoir publié dans DevSen, avec sa correction (parfois à venir).
class DevPaper extends PdfPaper {
  const DevPaper({
    required super.id,
    required this.description,
    required this.createdAt,
    required super.pages,
    this.subject = 'Mathématiques',
    super.correctionPages,
  });

  /// Texte libre du prof : lycée, numéro du devoir, année…
  final String description;
  final String subject;
  final DateTime createdAt;

  @override
  String get heading => description;
  @override
  String get subheading => subject;
  @override
  String get cardTitle => description;
  @override
  String get cardDetail => '$subject · Terminale S2';

  factory DevPaper.fromJson(Map<String, dynamic> j) => DevPaper(
    id: j['id'] as String,
    description: j['description'] as String,
    subject: j['subject'] as String,
    createdAt: DateTime.parse(j['created_at'] as String),
    pages: (j['pages'] as List).cast<String>(),
    correctionPages: (j['correction_pages'] as List? ?? []).cast<String>(),
  );
}

/// Une seule liste, le dernier devoir publié d'abord.
List<PaperGroup<DevPaper>> _newestFirst(List<DevPaper> papers) => [
  (
    filter: '',
    title: '',
    papers: [...papers]..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  ),
];

const devsenArea = PaperArea<DevPaper>(
  name: 'DevSen',
  path: 'devsen',
  group: _newestFirst,
  sqlFile: 'devsen.sql',
  profSubtitle: 'Devoirs publiés aux élèves',
  studentSubtitle: 'Des devoirs de lycées, avec leur correction',
  paperTitle: 'Devoir',
  publishTitle: 'Publier un devoir',
  editTitle: 'Modifier le devoir',
  deleteTooltip: 'Supprimer le devoir',
  deleteTitle: 'Supprimer ce devoir ?',
  deleteText: 'Le devoir et sa correction disparaissent pour tous les élèves.',
  deleted: 'Devoir supprimé.',
  published: 'Publié : les élèves voient le devoir dans DevSen.',
  choosePdf: 'Choisissez d\'abord le PDF du devoir.',
  pdfDetail: 'PDF du devoir',
  pdfPurpose: 'Le sujet que les élèves liront dans DevSen.',
  pdfName: 'Sujet du devoir',
  correctionName: 'Correction du devoir',
  publishedTag: 'Devoir publié',
  unavailable: 'Devoir indisponible.',
  kept: 'Devoir gardé : il s\'ouvre sans internet.',
  alreadyKept: 'Ce devoir s\'ouvre déjà sans internet.',
  all: 'Tous',
  empty: 'Aucun devoir pour le moment',
  emptyStudent: 'Ils apparaîtront ici dès leur publication.',
  soon: 'Les devoirs arrivent bientôt',
  offline: 'Devoirs indisponibles hors ligne',
  offlineNote:
      'Hors ligne : seuls les devoirs gardés sur l\'appareil s\'ouvrent.',
);
