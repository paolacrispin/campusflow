import 'package:flutter_test/flutter_test.dart';
import 'package:dabe_student_planner/domain/models.dart';
import 'package:dabe_student_planner/domain/recommendation_engine.dart';

void main() {
  test('recomienda tarea urgente en hueco viable', () {
    final now = DateTime(2026, 11, 2, 9);
    final recommendation = RecommendationEngine.nextForDay(
      day: DateTime(2026, 11, 2), now: now,
      schedule: [ScheduleBlock(id:'c1', subjectCode:'MAT', weekday:1, startMinute:660, endMinute:720)],
      tasks: [
        TaskItem(id:'low', title:'Lectura', dueAt:DateTime(2026,11,9), remainingMinutes:30, priority:1),
        TaskItem(id:'high', title:'Informe', dueAt:DateTime(2026,11,3), remainingMinutes:40, priority:3),
      ],
      preferences: const StudyPreferences(startMinute:480, endMinute:780),
    );
    expect(recommendation, isNotNull);
    expect(recommendation!.task.id, 'high');
    expect(recommendation.suggestedMinutes, 40);
  });

  test('no recomienda tarea indivisible mayor que el hueco', () {
    final now = DateTime(2026,11,2,9);
    final rec = RecommendationEngine.nextForDay(
      day: DateTime(2026,11,2), now: now,
      schedule: [],
      tasks: [TaskItem(id:'big', title:'Examen', dueAt:DateTime(2026,11,2,9,30), remainingMinutes:90, priority:3, divisible:false)],
      preferences: const StudyPreferences(startMinute:540, endMinute:600),
    );
    expect(rec, isNull);
  });
}
