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
  bool _disposed = false;
  int _loadGeneration = 0;

  Future<void> load() async {
    if (_disposed) return;
    final generation = ++_loadGeneration;
    loading = true;
    error = null;
    loadFailed = false;
    notifyListeners();
    try {
      final next = await repository.getTasks();
      if (!_disposed && generation == _loadGeneration) tasks = next;
    } catch (_) {
      if (_disposed || generation != _loadGeneration) return;
      error = 'No se pudieron cargar las tareas.';
      loadFailed = true;
    } finally {
      if (!_disposed && generation == _loadGeneration) {
        loading = false;
        notifyListeners();
      }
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
    if (_disposed || busy) return false;
    busy = true;
    error = null;
    loadFailed = false;
    notifyListeners();
    int? generation;
    try {
      await operation();
      if (_disposed) return false;
      generation = ++_loadGeneration;
      final next = await repository.getTasks();
      if (!_disposed && generation == _loadGeneration) {
        tasks = next;
        loadFailed = false;
        error = null;
      }
      return !_disposed;
    } catch (_) {
      if (_disposed) return false;
      error = 'No se pudo guardar el cambio. Intenta de nuevo.';
      return false;
    } finally {
      busy = false;
      if (generation == _loadGeneration) loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
