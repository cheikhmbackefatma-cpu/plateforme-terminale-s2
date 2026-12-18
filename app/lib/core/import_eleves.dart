import 'identifiant.dart';

/// Ligne lue dans la liste collée par le prof : « Prénom Nom ; 77 123 45 67 ».
class StudentLine {
  const StudentLine({
    required this.lineNumber,
    required this.fullName,
    required this.identifier,
    this.error,
  });

  final int lineNumber;
  final String fullName;
  final String identifier;
  final String? error;

  bool get ok => error == null;
}

/// Lit une liste d'élèves, une ligne par élève. Séparateurs acceptés :
/// point-virgule, tabulation (copier-coller depuis un tableur) ou virgule.
List<StudentLine> parseStudentLines(String text) {
  final result = <StudentLine>[];
  final seen = <String>{};
  final lines = text.split(RegExp(r'\r?\n'));
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    final parts = line
        .split(RegExp(r'[;\t,]'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    String? error;
    var name = '';
    var ident = '';
    if (parts.length < 2) {
      error = 'Il faut le nom puis le téléphone ou l\'e-mail';
      name = parts.isEmpty ? '' : parts.first;
    } else {
      // L'identifiant est la dernière colonne ; le nom peut être sur deux colonnes.
      ident = parts.last;
      name = parts.sublist(0, parts.length - 1).join(' ');
      final id = Identifiant.parse(ident);
      if (name.length < 2) {
        error = 'Nom manquant';
      } else if (id == null) {
        error = 'Téléphone ou e-mail invalide';
      } else if (!seen.add(id.email)) {
        error = 'Identifiant en double dans la liste';
      }
    }
    result.add(
      StudentLine(
        lineNumber: i + 1,
        fullName: name,
        identifier: ident,
        error: error,
      ),
    );
  }
  return result;
}
