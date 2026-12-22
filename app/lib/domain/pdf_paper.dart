/// Sujet publié en PDF avec sa correction (parfois à venir) : épreuve du bac
/// ou devoir. Les PDF sont gardés en pages (images),
/// lisibles partout et hors ligne.
abstract class PdfPaper {
  const PdfPaper({
    required this.id,
    required this.pages,
    this.correctionPages = const [],
  });

  final String id;
  final List<String> pages;
  final List<String> correctionPages;

  bool get hasCorrection => correctionPages.isNotEmpty;
  List<String> get allPages => [...pages, ...correctionPages];

  /// Titre et sous-titre de la page de lecture.
  String get heading;
  String get subheading;

  /// Titre et détail de la carte, dans la liste.
  String get cardTitle;
  String get cardDetail;
}

/// Groupe de la liste, sans titre s'il est seul ; [filter] est le texte du
/// bouton qui n'affiche que lui.
typedef PaperGroup<T> = ({String filter, String title, List<T> papers});

/// Partie de l'application qui publie des sujets, et ses textes.
class PaperArea<T extends PdfPaper> {
  const PaperArea({
    required this.name,
    required this.path,
    required this.group,
    required this.sqlFile,
    required this.profSubtitle,
    required this.studentSubtitle,
    required this.paperTitle,
    required this.publishTitle,
    required this.editTitle,
    required this.deleteTooltip,
    required this.deleteTitle,
    required this.deleteText,
    required this.deleted,
    required this.published,
    required this.choosePdf,
    required this.pdfDetail,
    required this.pdfPurpose,
    required this.pdfName,
    required this.correctionName,
    required this.publishedTag,
    required this.unavailable,
    required this.kept,
    required this.alreadyKept,
    required this.all,
    required this.empty,
    required this.emptyStudent,
    required this.soon,
    required this.offline,
    required this.offlineNote,
  });

  /// Nom affiché.
  final String name;

  /// Adresse : /prof/[path] et /eleve/[path].
  final String path;
  final List<PaperGroup<T>> Function(List<T>) group;

  /// Fichier à coller dans Supabase tant que la partie n'est pas installée.
  final String sqlFile;

  final String profSubtitle, studentSubtitle;
  final String paperTitle, publishTitle, editTitle;
  final String deleteTooltip, deleteTitle, deleteText, deleted, published;
  final String choosePdf, pdfDetail, pdfPurpose, pdfName, correctionName;
  final String publishedTag, unavailable, kept, alreadyKept;
  final String all, empty, emptyStudent, soon, offline, offlineNote;
}
