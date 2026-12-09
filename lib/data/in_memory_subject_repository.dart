import 'in_memory_task_repository.dart';
import '../domain/models/subject.dart';
import '../domain/repositories/subject_repository.dart';
import '../domain/repositories/task_repository.dart';

/// Temporary adapter. [scheduleSubjectIds] represents linked schedule blocks.
class InMemorySubjectRepository implements SubjectRepository {
  final String userId;
  final TaskRepository tasks;
  final Set<String> scheduleSubjectIds;
  final Map<String, Subject> _subjects = {};
  int _nextId = 0;

  InMemorySubjectRepository(
    this.userId,
    this.tasks, {
    Set<String>? scheduleSubjectIds,
  }) : scheduleSubjectIds = scheduleSubjectIds ?? {};

  @override
  Future<List<Subject>> getSubjects() async {
    final result = _subjects.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return result;
  }

  void _checkUnique(Subject subject) {
    final code = subject.courseCode.trim();
    final group = subject.groupCode.trim();
    for (final existing in _subjects.values) {
      if (existing.id != subject.id &&
          existing.courseCode.trim() == code &&
          existing.groupCode.trim() == group) {
        throw const SubjectConflict();
      }
    }
  }

  Subject _owned(Subject subject, String id) => Subject(
        id: id,
        userId: userId,
        courseCode: subject.courseCode.trim(),
        groupCode: subject.groupCode.trim(),
        name: subject.name.trim(),
        instructor: subject.instructor?.trim(),
      );

  @override
  Future<Subject> createSubject(Subject subject) async {
    _checkUnique(subject);
    final saved = _owned(subject, 'local-subject-${++_nextId}');
    _subjects[saved.id] = saved;
    return saved;
  }

  @override
  Future<Subject> updateSubject(Subject subject) async {
    if (!_subjects.containsKey(subject.id)) throw StateError('Subject missing');
    _checkUnique(subject);
    final saved = _owned(subject, subject.id);
    _subjects[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> deleteSubject(String id) async {
    if (!_subjects.containsKey(id)) throw StateError('Subject missing');
    final repository = tasks;
    final hasTasks = repository is InMemoryTaskRepository
        ? repository.hasSubjectAssociation(id)
        : (await repository.getTasks()).any((task) => task.subjectId == id);
    if (scheduleSubjectIds.contains(id) || hasTasks) {
      throw const SubjectInUse();
    }
    _subjects.remove(id);
  }
}
