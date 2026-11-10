import '../models/subject.dart';

class SubjectConflict implements Exception {
  const SubjectConflict();
}

class SubjectInUse implements Exception {
  const SubjectInUse();
}

class SubjectAccessDenied implements Exception {
  const SubjectAccessDenied();
}

class SubjectFailure implements Exception {
  const SubjectFailure();
}

abstract interface class SubjectRepository {
  Future<List<Subject>> getSubjects();
  Future<Subject> createSubject(Subject subject);
  Future<Subject> updateSubject(Subject subject);
  Future<void> deleteSubject(String id);
}
