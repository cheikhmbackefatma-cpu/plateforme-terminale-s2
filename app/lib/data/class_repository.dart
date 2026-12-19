import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/erreurs.dart';
import '../core/identifiant.dart';
import 'models.dart';

typedef NewStudentData = ({
  String fullName,
  String identifier,
  String password,
});

class ClassRepository {
  ClassRepository(this._client);

  final SupabaseClient _client;

  Future<List<SchoolClass>> myClasses() async {
    final rows = await _client
        .from('classes')
        .select('id, name, school_year, class_members(count)')
        .order('created_at');
    return rows.map(SchoolClass.fromJson).toList();
  }

  Future<SchoolClass> create(String name) async {
    final row = await _client
        .from('classes')
        .insert({'name': name.trim()})
        .select('id, name, school_year')
        .single();
    return SchoolClass.fromJson(row);
  }

  Future<List<StudentRow>> students({String? classId}) async {
    var query = _client.from('students_overview').select();
    if (classId != null) query = query.eq('class_id', classId);
    final rows = await query.order('full_name');
    return rows.map(StudentRow.fromJson).toList();
  }

  Future<void> removeStudent(String classId, String studentId) => _client
      .from('class_members')
      .delete()
      .match({'class_id': classId, 'student_id': studentId});

  /// Élèves qui ne sont plus dans aucune classe (par exemple retirés par erreur).
  Future<List<StudentRow>> studentsWithoutClass() async {
    final rows = await _client
        .from('students_overview')
        .select()
        .isFilter('class_id', null)
        .order('full_name');
    return rows.map(StudentRow.fromJson).toList();
  }

  /// Remet des élèves qui existent déjà dans une classe.
  Future<void> addExistingStudents(
    String classId,
    List<String> studentIds,
  ) async {
    if (studentIds.isEmpty) return;
    await _client
        .from('class_members')
        .upsert(
          [
            for (final id in studentIds)
              {'class_id': classId, 'student_id': id},
          ],
          onConflict: 'class_id,student_id',
          ignoreDuplicates: true,
        );
  }

  /// Comptes élèves existants pour ces identifiants : identifiant saisi -> id.
  Future<Map<String, String>> _existingStudentIds(
    List<String> identifiers,
  ) async {
    final phones = <String, String>{};
    final emails = <String, String>{};
    for (final raw in identifiers) {
      final id = Identifiant.parse(raw);
      if (id == null) continue;
      if (id.isPhone) {
        phones[id.phone!] = raw;
      } else {
        emails[id.email] = raw;
      }
    }
    final found = <String, String>{};
    if (phones.isNotEmpty) {
      final rows = await _client
          .from('profiles')
          .select('id, phone')
          .eq('role', 'eleve')
          .inFilter('phone', phones.keys.toList());
      for (final r in rows) {
        found[phones[r['phone']]!] = r['id'] as String;
      }
    }
    if (emails.isNotEmpty) {
      final rows = await _client
          .from('profiles')
          .select('id, email')
          .eq('role', 'eleve')
          .inFilter('email', emails.keys.toList());
      for (final r in rows) {
        found[emails[r['email']]!] = r['id'] as String;
      }
    }
    return found;
  }

  /// Crée le compte, ou, si l'élève existe déjà (par exemple après l'avoir
  /// retiré de la classe), le remet dans la classe avec ce nouveau mot de passe.
  Future<void> createStudent(NewStudentData s, {String? classId}) async {
    final existing = await _existingStudentIds([s.identifier]);
    final id = existing[s.identifier];
    if (id != null) {
      if (classId != null) await addExistingStudents(classId, [id]);
      await resetStudentPassword(id, s.password);
      return;
    }
    await _client.functions.invoke(
      'admin-users',
      body: {
        'action': 'create_student',
        'full_name': s.fullName,
        'identifier': s.identifier,
        'password': s.password,
        'class_id': ?classId,
      },
    );
  }

  /// Ajout en masse. Retourne, pour chaque élève, null si c'est bon, sinon
  /// l'erreur. Les élèves qui ont déjà un compte sont remis dans la classe et
  /// reçoivent le nouveau mot de passe, au lieu d'être refusés.
  Future<List<String?>> createStudents(
    List<NewStudentData> students, {
    String? classId,
  }) async {
    final existing = await _existingStudentIds([
      for (final s in students) s.identifier,
    ]);
    final errors = List<String?>.filled(students.length, null);

    final fresh = [
      for (final (i, s) in students.indexed)
        if (!existing.containsKey(s.identifier)) i,
    ];
    if (fresh.isNotEmpty) {
      final res = await _client.functions.invoke(
        'admin-users',
        body: {
          'action': 'create_students',
          'class_id': ?classId,
          'students': [
            for (final i in fresh)
              {
                'full_name': students[i].fullName,
                'identifier': students[i].identifier,
                'password': students[i].password,
              },
          ],
        },
      );
      final results = (res.data as Map<String, dynamic>)['results'] as List;
      for (final (k, r) in results.indexed) {
        errors[fresh[k]] = (r as Map<String, dynamic>)['error'] as String?;
      }
    }

    final reused = [
      for (final (i, s) in students.indexed)
        if (existing.containsKey(s.identifier)) i,
    ];
    if (reused.isNotEmpty && classId != null) {
      await addExistingStudents(classId, [
        for (final i in reused) existing[students[i].identifier]!,
      ]);
    }
    for (final i in reused) {
      try {
        await resetStudentPassword(
          existing[students[i].identifier]!,
          students[i].password,
        );
      } catch (e) {
        errors[i] = 'mot de passe non changé (${messageErreur(e)})';
      }
    }
    return errors;
  }

  /// Nouveaux mots de passe provisoires pour plusieurs élèves, sans toucher à
  /// leurs comptes ni à leurs résultats. Retourne l'erreur de chacun, ou null.
  Future<List<String?>> resetStudentPasswords(
    List<({String userId, String password})> items, {
    void Function(int done)? onProgress,
  }) async {
    final errors = <String?>[];
    for (final item in items) {
      try {
        await resetStudentPassword(item.userId, item.password);
        errors.add(null);
      } catch (e) {
        errors.add(messageErreur(e));
      }
      onProgress?.call(errors.length);
    }
    return errors;
  }

  Future<void> resetStudentPassword(String userId, String password) =>
      _client.functions.invoke(
        'admin-users',
        body: {
          'action': 'reset_password',
          'user_id': userId,
          'password': password,
        },
      );
}
