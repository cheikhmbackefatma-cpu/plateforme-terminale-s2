import 'package:supabase_flutter/supabase_flutter.dart';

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

  Future<void> createStudent(NewStudentData s, {String? classId}) =>
      _client.functions.invoke(
        'admin-users',
        body: {
          'action': 'create_student',
          'full_name': s.fullName,
          'identifier': s.identifier,
          'password': s.password,
          'class_id': ?classId,
        },
      );

  /// Ajout en masse. Retourne, pour chaque élève, null si créé, sinon l'erreur.
  Future<List<String?>> createStudents(
    List<NewStudentData> students, {
    String? classId,
  }) async {
    final res = await _client.functions.invoke(
      'admin-users',
      body: {
        'action': 'create_students',
        'class_id': ?classId,
        'students': [
          for (final s in students)
            {
              'full_name': s.fullName,
              'identifier': s.identifier,
              'password': s.password,
            },
        ],
      },
    );
    final results = (res.data as Map<String, dynamic>)['results'] as List;
    return [
      for (final r in results) (r as Map<String, dynamic>)['error'] as String?,
    ];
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
