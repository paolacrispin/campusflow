import '../models/task_item.dart';
import '../models/task_patch.dart';

abstract class TaskRepository {
  /// Solo tareas activas: las eliminadas lógicamente no se devuelven.
  Future<List<TaskItem>> getTasks();
  Future<TaskItem> createTask(TaskItem task);

  // Rutas anteriores a #59. Se retiran cuando el cliente de Tareas use las
  // operaciones con revisión y se aplique el corte de permisos.
  Future<TaskItem> updateTask(TaskItem task);
  Future<void> toggleTaskCompleted(String taskId, bool isCompleted);
  Future<void> deleteTask(String taskId);

  // Operaciones con revisión (#59). Fallan con TaskFailure.

  /// Aplica solo los campos de [patch] si la revisión vigente es
  /// [expectedRevision]. Devuelve la tarea con su nueva revisión.
  Future<TaskItem> patchTask(
    String taskId,
    int expectedRevision,
    TaskPatch patch,
  );

  /// Completa o reabre la tarea sin cambiar el saldo.
  Future<TaskItem> setTaskCompleted(
    String taskId,
    int expectedRevision,
    bool completed,
  );

  /// Eliminación lógica tras la confirmación de HU-05. Conserva sesiones,
  /// decisiones, valoraciones y recibos, y excluye la tarea de las lecturas.
  Future<void> softDeleteTask(String taskId, int expectedRevision);
}
