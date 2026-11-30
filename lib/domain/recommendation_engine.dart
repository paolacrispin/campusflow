import 'availability_engine.dart';
import 'models.dart';

/// Recomendación explicable.
///
/// **Política v0 de selección de hueco** (aprobada por la líder en #10, sujeta
/// a evaluación durante las pruebas con estudiantes): se usa el primer hueco
/// del día que admite alguna tarea, aunque una tarea más urgente solo quepa en
/// un hueco posterior.
class RecommendationEngine {
  /// Duración máxima de una sesión recomendada (decisión MVP de la líder, #10).
  ///
  /// Las tareas divisibles se sugieren en sesiones parciales de hasta este
  /// valor. Una tarea **indivisible** con más minutos pendientes no cabe en
  /// ninguna sesión, así que no se recomienda.
  /// Aprobado por la líder para el MVP en la revisión final de HU-09 (#25/#10).
  static const maxSessionMinutes = 90;

  /// Calcula los huecos del día con [AvailabilityEngine] y elige con
  /// [nextInSlots]. Firma sin cambios respecto de v0.
  static Recommendation? nextForDay({
    required DateTime day,
    required DateTime now,
    required List<ScheduleBlock> schedule,
    required List<TaskItem> tasks,
    required StudyPreferences preferences,
  }) {
    final slots = AvailabilityEngine.calculate(
      day: day, now: now, schedule: schedule, preferences: preferences,
    );
    return nextInSlots(
      slots: slots, now: now, tasks: tasks, preferences: preferences,
    );
  }

  /// Elige la recomendación entre huecos **ya calculados** (p. ej. por
  /// `AvailabilityService`, #9), en el orden recibido: cronológico, como los
  /// devuelve [AvailabilityEngine].
  static Recommendation? nextInSlots({
    required List<FreeSlot> slots,
    required DateTime now,
    required List<TaskItem> tasks,
    required StudyPreferences preferences,
  }) {
    for (final slot in slots) {
      TaskItem? winner;
      var bestScore = double.negativeInfinity;
      var suggestedMinutes = 0;
      final dayStart = DateTime(slot.day.year, slot.day.month, slot.day.day);
      for (final task in tasks) {
        if (task.completed || task.remainingMinutes <= 0 || !task.dueAt.isAfter(now)) continue;
        final startAt = dayStart.add(Duration(minutes: slot.startMinute));
        final endAt = dayStart.add(Duration(minutes: slot.endMinute));
        if (!task.dueAt.isAfter(startAt)) continue;
        final cappedEndAt = task.dueAt.isBefore(endAt) ? task.dueAt : endAt;
        final untilEnd = cappedEndAt.difference(startAt).inMinutes;
        final possibleMinutes = untilEnd < maxSessionMinutes ? untilEnd : maxSessionMinutes;
        final session = task.remainingMinutes < possibleMinutes ? task.remainingMinutes : possibleMinutes;
        if (session <= 0 || (!task.divisible && session < task.remainingMinutes)) continue;
        if (session < preferences.minSessionMinutes && session < task.remainingMinutes) continue;

        final hoursLeft = task.dueAt.difference(now).inMinutes / 60;
        final urgency = hoursLeft <= 24 ? 1.0 : hoursLeft <= 72 ? 0.7 : hoursLeft <= 168 ? 0.4 : 0.1;
        final priority = task.priority / 3;
        final fit = session / slot.minutes;
        final finishes = session == task.remainingMinutes ? 1.0 : 0.0;
        final score = 0.40 * urgency + 0.30 * priority + 0.20 * fit + 0.10 * finishes;
        if (score > bestScore || (score == bestScore && winner != null && task.id.compareTo(winner.id) < 0)) {
          bestScore = score;
          winner = task;
          suggestedMinutes = session;
        }
      }
      if (winner != null) {
        return Recommendation(
          task: winner,
          slot: slot,
          suggestedMinutes: suggestedMinutes,
          reason: _explain(winner, now, suggestedMinutes),
        );
      }
    }
    return null;
  }

  /// Explica la sugerencia con los mismos plazos que usa el ranking
  /// (24 horas, 3 y 7 días). No influye en la elección.
  static String _explain(TaskItem task, DateTime now, int minutes) {
    final priority = switch (task.priority) {
      3 => 'alta',
      2 => 'media',
      _ => 'baja',
    };
    final hoursLeft = task.dueAt.difference(now).inMinutes / 60;
    final deadline = hoursLeft <= 24
        ? 'Vence en 24 horas o menos'
        : hoursLeft <= 72
            ? 'Vence en 3 días o menos'
            : hoursLeft <= 168
                ? 'Vence en 7 días o menos'
                : 'Vence en más de 7 días';
    final remaining = task.remainingMinutes;
    final session = minutes < remaining
        ? 'Puedes avanzar $minutes de $remaining minutos'
        : 'En $minutes ${minutes == 1 ? 'minuto' : 'minutos'} '
            'puedes terminarla';
    return 'Prioridad $priority. $deadline. $session.';
  }
}
