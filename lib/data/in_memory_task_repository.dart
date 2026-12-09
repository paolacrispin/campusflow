import '../domain/models/task_failure.dart';
import '../domain/models/task_item.dart';
import '../domain/models/task_patch.dart';
import '../domain/repositories/task_repository.dart';

/// Temporary adapter for the first UI delivery. Its data lives only in memory.
/// Reproduce la revisión y la eliminación lógica de #59 para probar la UI.
class InMemoryTaskRepository implements TaskRepository {
  final String userId;
  final Map<String, TaskItem> _tasks = {};
  final Set<String> _deleted = {};
  int _nextId = 0;

  InMemoryTaskRepository(this.userId);

  @override
  Future<List<TaskItem>> getTasks() async {
    final tasks = _tasks.values.where((t) => !_deleted.contains(t.id)).toList()
      ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return tasks;
  }

  @override
  Future<TaskItem> createTask(TaskItem task) async {
    final saved = task.copyWith(
      id: 'local-${++_nextId}',
      userId: userId,
      revision: 1,
    );
    _tasks[saved.id] = saved;
    return saved;
  }

  @override
  Future<TaskItem> updateTask(TaskItem task) async {
    final current = _active(task.id, missing: StateError('Task missing'));
    final saved = task.copyWith(userId: userId, revision: current.revision + 1);
    _tasks[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> toggleTaskCompleted(String taskId, bool isCompleted) async {
    final task = _active(taskId, missing: StateError('Task missing'));
    _tasks[taskId] = task.copyWith(
      status: isCompleted ? 'done' : 'pending',
      revision: task.revision + 1,
    );
  }

  @override
  Future<void> deleteTask(String taskId) async {
    _active(taskId, missing: StateError('Task missing'));
    _tasks.remove(taskId);
  }

  @override
  Future<TaskItem> patchTask(
    String taskId,
    int expectedRevision,
    TaskPatch patch,
  ) async {
    final task = _current(taskId, expectedRevision);
    final estimated = patch.estimatedMinutes ?? task.estimatedMinutes;
    final remaining = patch.remainingAdjustment ?? task.remainingMinutes;
    if (patch.remainingAdjustment != null && remaining > estimated) {
      throw const TaskFailure(TaskIssue.invalidMinutes);
    }
    if (patch.remainingAdjustment == null && estimated < remaining) {
      throw const TaskFailure(TaskIssue.remainingAdjustmentRequired);
    }
    final saved = TaskItem(
      id: task.id,
      userId: task.userId,
      subjectId: patch.clearSubject ? null : patch.subjectId ?? task.subjectId,
      title: patch.title?.trim() ?? task.title,
      dueAt: patch.dueAt ?? task.dueAt,
      priority: patch.priority ?? task.priority,
      estimatedMinutes: estimated,
      remainingMinutes: remaining,
      divisible: patch.divisible ?? task.divisible,
      status: task.status,
      createdAt: task.createdAt,
      updatedAt: DateTime.now(),
      revision: task.revision + 1,
    );
    _tasks[taskId] = saved;
    return saved;
  }

  @override
  Future<TaskItem> setTaskCompleted(
    String taskId,
    int expectedRevision,
    bool completed,
  ) async {
    final task = _current(taskId, expectedRevision);
    final saved = task.copyWith(
      status: completed ? 'done' : 'pending',
      revision: task.revision + 1,
    );
    _tasks[taskId] = saved;
    return saved;
  }

  @override
  Future<void> softDeleteTask(String taskId, int expectedRevision) async {
    final task = _current(taskId, expectedRevision);
    _tasks[taskId] = task.copyWith(revision: task.revision + 1);
    _deleted.add(taskId);
  }

  TaskItem _active(String taskId, {required Object missing}) {
    final task = _tasks[taskId];
    if (task == null || _deleted.contains(taskId)) throw missing;
    return task;
  }

  TaskItem _current(String taskId, int expectedRevision) {
    final task = _active(
      taskId,
      missing: const TaskFailure(TaskIssue.notFound),
    );
    if (task.revision != expectedRevision) {
      throw const TaskFailure(TaskIssue.staleRevision);
    }
    return task;
  }
}
