import 'package:flutter/foundation.dart';

import '../../domain/models/task_failure.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_patch.dart';
import '../../domain/repositories/task_repository.dart';

String taskIssueMessage(TaskIssue issue) => switch (issue) {
      TaskIssue.staleRevision =>
        'La tarea cambió desde que la abriste. Revisa su estado actual antes de decidir de nuevo.',
      TaskIssue.remainingAdjustmentRequired =>
        'Ajusta los minutos restantes de forma explícita para reducir el estimado.',
      TaskIssue.invalidMinutes =>
        'Revisa los minutos. El estimado debe ser positivo y el saldo debe estar entre cero y el estimado.',
      TaskIssue.invalidValue => 'Revisa los valores de la tarea.',
      TaskIssue.invalidId => 'El identificador de la tarea no es válido.',
      TaskIssue.notFound => 'La tarea ya no está disponible.',
      TaskIssue.unauthenticated => 'Tu sesión venció. Vuelve a iniciar sesión.',
      TaskIssue.persistence =>
        'No se pudo confirmar el cambio. Revisa las tareas actualizadas antes de intentarlo de nuevo.',
    };

class TasksController extends ChangeNotifier {
  TasksController(this.repository, {bool Function()? isSessionCurrent})
      : _isSessionCurrent = isSessionCurrent;

  final TaskRepository repository;
  final bool Function()? _isSessionCurrent;

  List<TaskItem> tasks = [];
  bool loading = false;
  bool busy = false;
  TaskIssue? issue;
  bool loadFailed = false;
  bool _disposed = false;
  int _loadGeneration = 0;

  bool get _isCurrent => !_disposed && _isSessionCurrent?.call() != false;
  bool get canWrite => _isCurrent && !busy && !loading && !loadFailed;

  String? get error => loadFailed
      ? 'No se pudieron cargar las tareas.'
      : issue == null
          ? null
          : taskIssueMessage(issue!);

  TaskItem? currentTask(String id) =>
      tasks.where((task) => task.id == id).firstOrNull;

  Future<void> load() async {
    if (!_isCurrent || busy) return;
    await _readTasks();
  }

  Future<void> _readTasks() async {
    final generation = ++_loadGeneration;
    loading = true;
    loadFailed = false;
    notifyListeners();
    try {
      final next = await repository.getTasks();
      if (_isCurrent && generation == _loadGeneration) tasks = next;
    } catch (_) {
      if (_isCurrent && generation == _loadGeneration) loadFailed = true;
    } finally {
      if (generation == _loadGeneration) {
        loading = false;
        if (_isCurrent) notifyListeners();
      }
    }
  }

  Future<bool> create(TaskItem task) =>
      _change(() => repository.createTask(task));

  Future<bool> patch(TaskItem task, TaskPatch patch) =>
      _change(() => repository.patchTask(task.id, task.revision, patch));

  Future<bool> setCompleted(TaskItem task, bool completed) => _change(
        () => repository.setTaskCompleted(task.id, task.revision, completed),
      );

  Future<bool> delete(TaskItem task) =>
      _change(() => repository.softDeleteTask(task.id, task.revision));

  Future<bool> _change(Future<void> Function() operation) async {
    if (!canWrite) return false;
    busy = true;
    issue = null;
    notifyListeners();
    try {
      try {
        await operation();
      } catch (error) {
        issue = error is TaskFailure ? error.issue : TaskIssue.persistence;
        if (_isCurrent &&
            (issue == TaskIssue.staleRevision ||
                issue == TaskIssue.notFound ||
                issue == TaskIssue.persistence ||
                issue == TaskIssue.remainingAdjustmentRequired)) {
          await _readTasks();
        }
        return false;
      }

      if (!_isCurrent) return false;
      await _readTasks();
      return _isCurrent;
    } finally {
      busy = false;
      if (_isCurrent) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
