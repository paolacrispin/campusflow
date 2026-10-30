import 'availability_engine.dart';
import 'models.dart';

/// Recomendación explicable. Política v0: primer hueco del día que admite una tarea.
class RecommendationEngine {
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
    for (final slot in slots) {
      TaskItem? winner;
      var bestScore = double.negativeInfinity;
      var suggestedMinutes = 0;
      for (final task in tasks) {
        if (task.completed || task.remainingMinutes <= 0 || !task.dueAt.isAfter(now)) continue;
        final startAt = DateTime(day.year, day.month, day.day).add(Duration(minutes: slot.startMinute));
        final endAt = DateTime(day.year, day.month, day.day).add(Duration(minutes: slot.endMinute));
        if (!task.dueAt.isAfter(startAt)) continue;
        final cappedEndAt = task.dueAt.isBefore(endAt) ? task.dueAt : endAt;
        final possibleMinutes = cappedEndAt.difference(startAt).inMinutes;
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
          reason: 'Prioridad ${winner.priority}/3, fecha límite próxima y sesión factible de $suggestedMinutes minutos.',
        );
      }
    }
    return null;
  }
}
