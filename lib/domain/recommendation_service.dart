import 'availability_service.dart';
import 'models.dart';
import 'recommendation_engine.dart';
import 'repositories/task_repository.dart';
import 'task_item_adapter.dart';

/// Origen de los datos cuya carga falló.
enum RecommendationSource { tasks, preferences, classes, personalBlocks }

/// Resultado de [RecommendationService.nextForDay]. La UI decide el texto.
sealed class RecommendationResult {
  const RecommendationResult();
}

/// Sugerencia viable. `recommendation.task.id` es el id de la tarea
/// persistida.
final class RecommendationReady extends RecommendationResult {
  final Recommendation recommendation;
  const RecommendationReady(this.recommendation);
}

/// No hay tareas pendientes: ninguna tarea, o todas completadas, sin minutos
/// pendientes o vencidas.
final class RecommendationNoTasks extends RecommendationResult {
  const RecommendationNoTasks();
}

/// Hay tareas pendientes, pero el día no tiene espacios libres.
final class RecommendationNoFreeSlots extends RecommendationResult {
  const RecommendationNoFreeSlots();
}

/// Hay tareas y espacios, pero ninguna tarea cabe: vence antes del hueco, es
/// indivisible y no cabe entera (o supera la sesión máxima), o la sesión
/// parcial sería menor que la mínima.
final class RecommendationNoViableTask extends RecommendationResult {
  const RecommendationNoViableTask();
}

/// El estudiante no configuró sus preferencias de estudio (#9).
final class RecommendationNeedsPreferences extends RecommendationResult {
  const RecommendationNeedsPreferences();
}

/// No se pudo cargar [source]; no se recomienda nada. [error] es para
/// registro interno, no para mostrarlo al estudiante.
final class RecommendationLoadFailed extends RecommendationResult {
  final RecommendationSource source;
  final Object error;
  const RecommendationLoadFailed(this.source, this.error);
}

/// HU-09 / #10 · Recomendación del día con datos persistidos.
///
/// Lee las tareas del usuario, las adapta con [toEngineTask], obtiene los
/// espacios libres de [AvailabilityService] (#9: clases, bloqueos,
/// preferencias) y elige con [RecommendationEngine.nextInSlots], sin cambiar
/// la firma de `nextForDay`.
class RecommendationService {
  final TaskRepository tasks;
  final AvailabilityService availability;

  const RecommendationService({
    required this.tasks,
    required this.availability,
  });

  /// [day] y [now] deben ser fechas locales. [now] se inyecta (reloj del
  /// llamador); `AvailabilityService` usa su hora local para calcular los
  /// espacios. Un reloj UTC debe convertirse con `now.toLocal()` antes de
  /// llamar. Las fechas límite de las tareas conservan su instante UTC.
  Future<RecommendationResult> nextForDay({
    required DateTime day,
    required DateTime now,
  }) async {
    final List<TaskItem> pending;
    try {
      pending = (await tasks.getTasks())
          .map(toEngineTask)
          .where((task) => _isPending(task, now))
          .toList();
    } catch (error) {
      return RecommendationLoadFailed(RecommendationSource.tasks, error);
    }
    if (pending.isEmpty) return const RecommendationNoTasks();

    final result = await availability.freeSlotsForDay(day: day, now: now);
    switch (result) {
      case AvailabilityNeedsPreferences():
        return const RecommendationNeedsPreferences();
      case AvailabilityLoadFailed(:final source, :final error):
        return RecommendationLoadFailed(_source(source), error);
      case AvailabilityReady(:final slots, :final preferences):
        if (slots.isEmpty) return const RecommendationNoFreeSlots();
        final recommendation = RecommendationEngine.nextInSlots(
          slots: slots,
          now: now,
          tasks: pending,
          preferences: preferences,
        );
        return recommendation == null
            ? const RecommendationNoViableTask()
            : RecommendationReady(recommendation);
    }
  }

  /// Mismo filtro inicial que el motor.
  static bool _isPending(TaskItem task, DateTime now) =>
      !task.completed && task.remainingMinutes > 0 && task.dueAt.isAfter(now);

  static RecommendationSource _source(AvailabilitySource source) =>
      switch (source) {
        AvailabilitySource.preferences => RecommendationSource.preferences,
        AvailabilitySource.classes => RecommendationSource.classes,
        AvailabilitySource.personalBlocks =>
          RecommendationSource.personalBlocks,
      };
}
