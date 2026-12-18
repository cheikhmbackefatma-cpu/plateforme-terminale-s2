enum Role { eleve, prof }

class Profile {
  const Profile({
    required this.id,
    required this.role,
    required this.fullName,
    this.phone,
    this.email,
  });

  final String id;
  final Role role;
  final String fullName;
  final String? phone;
  final String? email;

  bool get isProf => role == Role.prof;

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    id: json['id'] as String,
    role: json['role'] == 'prof' ? Role.prof : Role.eleve,
    fullName: json['full_name'] as String,
    phone: json['phone'] as String?,
    email: json['email'] as String?,
  );
}

class SchoolClass {
  const SchoolClass({
    required this.id,
    required this.name,
    required this.schoolYear,
    this.inviteCode,
    this.inviteOpen = true,
    this.studentCount,
  });

  final String id;
  final String name;
  final String schoolYear;

  /// Visible seulement par le prof.
  final String? inviteCode;
  final bool inviteOpen;
  final int? studentCount;

  factory SchoolClass.fromJson(Map<String, dynamic> json) {
    final members = json['class_members'];
    return SchoolClass(
      id: json['id'] as String,
      name: json['name'] as String,
      schoolYear: json['school_year'] as String,
      inviteCode: json['invite_code'] as String?,
      inviteOpen: json['invite_open'] as bool? ?? true,
      studentCount: members is List && members.isNotEmpty
          ? (members.first as Map)['count'] as int?
          : null,
    );
  }
}

class StudentRow {
  const StudentRow({
    required this.id,
    required this.fullName,
    this.phone,
    this.email,
    this.classId,
    this.className,
  });

  final String id;
  final String fullName;
  final String? phone;
  final String? email;
  final String? classId;
  final String? className;

  factory StudentRow.fromJson(Map<String, dynamic> json) => StudentRow(
    id: json['id'] as String,
    fullName: json['full_name'] as String,
    phone: json['phone'] as String?,
    email: json['email'] as String?,
    classId: json['class_id'] as String?,
    className: json['class_name'] as String?,
  );
}
