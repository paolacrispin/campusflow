class Subject {
  final String id;
  final String userId;
  final String courseCode;
  final String groupCode;
  final String name;
  final String? instructor;

  Subject({
    required this.id,
    required this.userId,
    required this.courseCode,
    required this.groupCode,
    required this.name,
    this.instructor,
  }) {
    if (courseCode.trim().isEmpty ||
        groupCode.trim().isEmpty ||
        name.trim().isEmpty) {
      throw ArgumentError('Código, grupo y nombre son obligatorios.');
    }
  }
}
