import 'models.dart' as engine;
import 'models/task_item.dart' as stored;

/// HU-09 / #10 · Adaptador explícito entre la tarea persistida
/// (`models/task_item.dart`, la que usan los repositorios) y la que consume
/// el motor de recomendaciones (`models.dart`).
///
/// Decisión de la líder (#10): adaptar en lugar de unificar ambos modelos,
/// para no afectar funcionalidades ya integradas.
///
/// Mapeo: `id`, `title`, `dueAt` (mismo instante, UTC o local),
/// `remainingMinutes`, `priority` y `divisible` se copian;
/// `completed = status == 'done'`. No pasan al motor: `userId`, `subjectId`,
/// `estimatedMinutes`, `createdAt` ni `updatedAt`. El `id` se conserva para
/// que la UI encuentre la tarea persistida a partir de la recomendación.
engine.TaskItem toEngineTask(stored.TaskItem task) => engine.TaskItem(
      id: task.id,
      title: task.title,
      dueAt: task.dueAt,
      remainingMinutes: task.remainingMinutes,
      priority: task.priority,
      divisible: task.divisible,
      completed: task.isCompleted,
    );
