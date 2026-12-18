enum Role { eleve, prof }

class Profile {
  const Profile({
    required this.id,
    required this.role,
    required this.fullName,
    this.phone,
    this.email,
    this.mustChangePassword = false,
  });

  final String id;
  final Role role;
  final String fullName;
  final String? phone;
  final String? email;

  /// Vrai tant que l'élève garde le mot de passe provisoire donné par le prof.
  final bool mustChangePassword;

  bool get isProf => role == Role.prof;

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    id: json['id'] as String,
    role: json['role'] == 'prof' ? Role.prof : Role.eleve,
    fullName: json['full_name'] as String,
    phone: json['phone'] as String?,
    email: json['email'] as String?,
    mustChangePassword: json['must_change_password'] as bool? ?? false,
  );
}

class SchoolClass {
  const SchoolClass({
    required this.id,
    required this.name,
    required this.schoolYear,
    this.studentCount,
  });

  final String id;
  final String name;
  final String schoolYear;
  final int? studentCount;

  factory SchoolClass.fromJson(Map<String, dynamic> json) {
    final members = json['class_members'];
    return SchoolClass(
      id: json['id'] as String,
      name: json['name'] as String,
      schoolYear: json['school_year'] as String,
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

  /// Identifiant de connexion tel que l'élève le tape.
  String get loginLabel => phone ?? email ?? '';

  factory StudentRow.fromJson(Map<String, dynamic> json) => StudentRow(
    id: json['id'] as String,
    fullName: json['full_name'] as String,
    phone: json['phone'] as String?,
    email: json['email'] as String?,
    classId: json['class_id'] as String?,
    className: json['class_name'] as String?,
  );
}
