import 'package:flutter_test/flutter_test.dart';
import 'package:dabe_student_planner/domain/availability_engine.dart';
import 'package:dabe_student_planner/domain/models.dart';

void main() {
  test('descuenta clases, solapamientos y buffers', () {
    final monday = DateTime(2026, 11, 2);
    final slots = AvailabilityEngine.calculate(
      day: monday,
      now: DateTime(2026, 11, 2, 8),
      schedule: [
        ScheduleBlock(id: 'a', subjectCode: 'MAT101', weekday: 1, startMinute: 480, endMinute: 540),
        ScheduleBlock(id: 'b', subjectCode: 'MAT102', weekday: 1, startMinute: 660, endMinute: 720),
        ScheduleBlock(id: 'c', subjectCode: 'MAT102', weekday: 1, startMinute: 670, endMinute: 725),
      ],
      preferences: const StudyPreferences(startMinute: 480, endMinute: 780, bufferMinutes: 5),
    );
    expect(slots.length, 2);
    expect(slots[0].startMinute, 545);
    expect(slots[0].endMinute, 655);
    expect(slots[1].startMinute, 730);
    expect(slots[1].endMinute, 780);
  });

  test('si es tarde y terminó la jornada, no recomienda huecos', () {
    final monday = DateTime(2026, 11, 2);
    final slots = AvailabilityEngine.calculate(
      day: monday,
      now: DateTime(2026, 11, 2, 23),
      schedule: [],
      preferences: const StudyPreferences(),
    );
    expect(slots, isEmpty);
  });

  test('no considera clases fuera de su vigencia', () {
    final monday = DateTime(2026, 11, 2);
    final slots = AvailabilityEngine.calculate(
      day: monday,
      now: DateTime(2026, 11, 2, 8),
      schedule: [
        ScheduleBlock(id: 'x', subjectCode: 'MAT', weekday: 1, startMinute: 480, endMinute: 600, validUntil: DateTime(2026, 10, 1)),
      ],
      preferences: const StudyPreferences(startMinute: 480, endMinute: 780),
    );
    expect(slots.single.minutes, 300);
  });
}
