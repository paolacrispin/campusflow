import '../domain/models/task_item.dart';
import '../domain/repositories/task_repository.dart';

/// Temporary adapter for the first UI delivery. Its data lives only in memory.
class InMemoryTaskRepository implements TaskRepository {
  final String userId;
  final Map<String, TaskItem> _tasks = {};
  int _nextId = 0;

  InMemoryTaskRepository(this.userId);

  @override
  Future<List<TaskItem>> getTasks() async {
    final tasks = _tasks.values.toList()
      ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return tasks;
  }

  @override
  Future<TaskItem> createTask(TaskItem task) async {
    final saved = task.copyWith(id: 'local-${++_nextId}', userId: userId);
    _tasks[saved.id] = saved;
    return saved;
  }

  @override
  Future<TaskItem> updateTask(TaskItem task) async {
    if (!_tasks.containsKey(task.id)) throw StateError('Task missing');
    final saved = task.copyWith(userId: userId);
    _tasks[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> toggleTaskCompleted(String taskId, bool isCompleted) async {
    final task = _tasks[taskId];
    if (task == null) throw StateError('Task missing');
    _tasks[taskId] = task.copyWith(status: isCompleted ? 'done' : 'pending');
  }

  @override
  Future<void> deleteTask(String taskId) async {
    if (_tasks.remove(taskId) == null) throw StateError('Task missing');
  }
}
