import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

class ClassRepository {
  ClassRepository(this._client);

  final SupabaseClient _client;

  Future<List<SchoolClass>> myClasses() async {
    final rows = await _client
        .from('classes')
        .select(
          'id, name, school_year, invite_code, invite_open, class_members(count)',
        )
        .order('created_at');
    return rows.map(SchoolClass.fromJson).toList();
  }

  Future<SchoolClass> create(String name) async {
    final row = await _client
        .from('classes')
        .insert({'name': name.trim()})
        .select('id, name, school_year, invite_code, invite_open')
        .single();
    return SchoolClass.fromJson(row);
  }

  Future<void> setInviteOpen(String classId, bool open) =>
      _client.from('classes').update({'invite_open': open}).eq('id', classId);

  Future<String> regenerateCode(String classId) async => await _client.rpc(
    'regenerate_invite_code',
    params: {'p_class_id': classId},
  ) as String;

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

  Future<void> createStudent({
    required String fullName,
    required String identifier,
    required String password,
    String? classId,
  }) => _client.functions.invoke(
    'admin-users',
    body: {
      'action': 'create_student',
      'full_name': fullName,
      'identifier': identifier,
      'password': password,
      'class_id': ?classId,
    },
  );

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
