// Synthetic data for the HU-11 demo and tests.
import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/models/task_patch.dart';
import 'package:dabe_student_planner/domain/repositories/task_repository.dart';

/// Both screens read directly from the store that records study sessions.
class FixtureStudyTasks implements TaskRepository {
  FixtureStudyTasks(this.store, this.taskIds);

  final InMemoryInteractionRepositories store;
  final List<String> taskIds;

  @override
  Future<List<TaskItem>> getTasks() =>
      Future.wait(taskIds.map(store.getTaskSnapshot));

  Never _readOnly() =>
      throw UnsupportedError('CRUD fuera de esta demostración');

  @override
  Future<TaskItem> createTask(TaskItem task) async => _readOnly();

  @override
  Future<TaskItem> updateTask(TaskItem task) async => _readOnly();

  @override
  Future<void> deleteTask(String taskId) async => _readOnly();

  @override
  Future<void> toggleTaskCompleted(String taskId, bool isCompleted) async =>
      _readOnly();

  @override
  Future<TaskItem> patchTask(String id, int revision, TaskPatch patch) async =>
      _readOnly();

  @override
  Future<TaskItem> setTaskCompleted(String id, int revision, bool done) async =>
      _readOnly();

  @override
  Future<void> softDeleteTask(String id, int revision) async => _readOnly();
}
