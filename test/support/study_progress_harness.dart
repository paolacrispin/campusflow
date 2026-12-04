import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/domain/models/study_session.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/repositories/study_session_repository.dart';
import '../../tool/support/study_progress_fixture.dart';

final studyNow = DateTime(2026, 12, 4, 10);

TaskItem studyTask({
  String id = 'essay',
  String user = 'a',
  String title = 'Ensayo sintético',
  int remaining = 30,
  bool completed = false,
}) =>
    TaskItem(
      id: id,
      userId: user,
      title: title,
      dueAt: studyNow.add(const Duration(days: 1)),
      priority: 3,
      estimatedMinutes: 45,
      remainingMinutes: remaining,
      status: completed ? 'done' : 'pending',
    );

class SessionSpy implements StudySessionRepository {
  SessionSpy(this.delegate);
  final StudySessionRepository delegate;
  final requests = <RecordStudySession>[];

  @override
  Future<StudySessionReceipt> recordSession(RecordStudySession request) {
    requests.add(request);
    return delegate.recordSession(request);
  }

  @override
  Future<List<StudySession>> listSessions(String taskId) =>
      delegate.listSessions(taskId);
}

class StudyTaskReads extends FixtureStudyTasks {
  StudyTaskReads(super.store, super.taskIds);
  Future<void> Function()? beforeRead;

  @override
  Future<List<TaskItem>> getTasks() async {
    await beforeRead?.call();
    return super.getTasks();
  }
}

class StudyProgressFixture {
  StudyProgressFixture(List<TaskItem> tasks, {String user = 'a'})
      : store = InMemoryStudyInteractions(tasks),
        ids = [
          for (final task in tasks)
            if (task.userId == user) task.id,
        ],
        user = user;

  final InMemoryStudyInteractions store;
  final List<String> ids;
  final String user;
  late final data = store.forUser(user);
  late final tasks = StudyTaskReads(data, ids);
}
