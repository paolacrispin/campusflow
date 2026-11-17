import 'package:flutter/foundation.dart';
import '../../domain/models/task_item.dart';
import '../../domain/repositories/task_repository.dart';

class TasksController extends ChangeNotifier {
  final TaskRepository repository;
  TasksController(this.repository);

  List<TaskItem> tasks = [];
  bool loading = false;
  bool busy = false;
  String? error;
  bool loadFailed = false;

  Future<void> load() async {
    loading = true;
    error = null;
    loadFailed = false;
    notifyListeners();
    try {
      tasks = await repository.getTasks();
    } catch (_) {
      error = 'No se pudieron cargar las tareas.';
      loadFailed = true;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<bool> save(TaskItem task, {required bool editing}) =>
      _change(() async {
        if (editing) {
          await repository.updateTask(task);
        } else {
          await repository.createTask(task);
        }
      });

  Future<bool> setCompleted(TaskItem task, bool completed) =>
      _change(() => repository.toggleTaskCompleted(task.id, completed));

  Future<bool> delete(TaskItem task) =>
      _change(() => repository.deleteTask(task.id));

  Future<bool> _change(Future<void> Function() operation) async {
    if (busy) return false;
    busy = true;
    error = null;
    loadFailed = false;
    notifyListeners();
    try {
      await operation();
      tasks = await repository.getTasks();
      return true;
    } catch (_) {
      error = 'No se pudo guardar el cambio. Intenta de nuevo.';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
