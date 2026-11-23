import 'package:flutter_test/flutter_test.dart';

import '../lib/domain/availability_engine.dart';
import '../lib/domain/models.dart';
import '../lib/domain/models/personal_block.dart';
import '../lib/domain/recommendation_engine.dart';

/// HU-07 / #8 · Los bloqueos se excluyen del cálculo de espacios libres.
void main() {
  final monday = DateTime(2026, 11, 2);
  final now = DateTime(2026, 11, 2, 8);
  const prefs =
      StudyPreferences(startMinute: 480, endMinute: 780, bufferMinutes: 0);
  final klass = ScheduleBlock(
    id: 'c',
    subjectCode: 'SYN101',
    weekday: 1,
    startMinute: 540,
    endMinute: 600,
  );

  PersonalBlock block(
    int start,
    int end, {
    int weekday = 1,
    DateTime? from,
    DateTime? until,
  }) =>
      PersonalBlock(
        id: 'p-$start-$end',
        title: 'Bloqueo sintético',
        weekday: weekday,
        startMinute: start,
        endMinute: end,
        validFrom: from ?? DateTime(2026, 8, 1),
        validUntil: until ?? DateTime(2026, 12, 15),
      );

  List<(int, int)> slots(
    List<PersonalBlock> blocks, {
    List<ScheduleBlock> classes = const [],
    StudyPreferences preferences = prefs,
  }) =>
      AvailabilityEngine.calculate(
        day: monday,
        now: now,
        schedule: [...classes, for (final b in blocks) b.toScheduleBlock()],
        preferences: preferences,
      ).map((s) => (s.startMinute, s.endMinute)).toList();

  test('descuenta un bloqueo', () {
    expect(slots([block(600, 660)]), [(480, 600), (660, 780)]);
  });

  test('aplica el mismo margen que a las clases', () {
    expect(
      slots(
        [block(600, 660)],
        preferences: const StudyPreferences(
          startMinute: 480,
          endMinute: 780,
          bufferMinutes: 5,
        ),
      ),
      [(480, 595), (665, 780)],
    );
  });

  test('cruce parcial con una clase: se unen', () {
    expect(
      slots([block(570, 660)], classes: [klass]),
      [(480, 540), (660, 780)],
    );
  });

  test('bloqueo contenido en una clase y clase contenida en un bloqueo', () {
    expect(
      slots([block(550, 580)], classes: [klass]),
      [(480, 540), (600, 780)],
    );
    expect(
      slots([block(510, 630)], classes: [klass]),
      [(480, 510), (630, 780)],
    );
  });

  test('bloqueos cruzados, duplicados y contiguos entre sí', () {
    expect(
      slots([block(600, 660), block(630, 690), block(600, 660), block(690, 720)]),
      [(480, 600), (720, 780)],
    );
  });

  test('un bloqueo de todo el día deja cero huecos', () {
    expect(slots([block(0, 1440)]), isEmpty);
  });

  test('ignora otro día y vigencias pasadas o futuras', () {
    expect(
      slots([
        block(600, 660, weekday: 2),
        block(600, 660, until: DateTime(2026, 11, 1)),
        block(600, 660, from: DateTime(2026, 11, 3)),
      ]),
      [(480, 780)],
    );
  });

  test('el primer y el último día de vigencia cuentan', () {
    expect(
      slots([block(600, 660, from: monday, until: monday)]),
      [(480, 600), (660, 780)],
    );
  });

  test('la recomendación no cae dentro del bloqueo', () {
    Recommendation? recommend(List<PersonalBlock> blocks) =>
        RecommendationEngine.nextForDay(
          day: monday,
          now: now,
          schedule: [for (final b in blocks) b.toScheduleBlock()],
          tasks: [
            TaskItem(
              id: 't',
              title: 'Tarea sintética',
              dueAt: DateTime(2026, 11, 5),
              remainingMinutes: 60,
              priority: 2,
            ),
          ],
          preferences: prefs,
        );
    expect(recommend([])!.slot.startMinute, 480);
    expect(recommend([block(480, 660)])!.slot.startMinute, 660);
    expect(recommend([block(0, 1440)]), isNull);
  });
}
