import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import '../lib/domain/availability_engine.dart';
import '../lib/domain/models.dart';
import '../lib/domain/recommendation_engine.dart';

/// HU-09 / #10 · Viabilidad, orden y explicación de las recomendaciones.
/// Datos sintéticos; reloj inyectado.
final _monday = DateTime(2026, 11, 2);
final _eight = DateTime(2026, 11, 2, 8);

TaskItem _task(
  String id, {
  DateTime? due,
  int remaining = 60,
  int priority = 2,
  bool divisible = true,
  bool completed = false,
}) =>
    TaskItem(
      id: id,
      title: 'Tarea sintética $id',
      dueAt: due ?? DateTime(2026, 11, 20),
      remainingMinutes: remaining,
      priority: priority,
      divisible: divisible,
      completed: completed,
    );

ScheduleBlock _busy(int start, int end, {int weekday = DateTime.monday}) =>
    ScheduleBlock(
      id: '$weekday-$start-$end',
      subjectCode: 'SYN',
      weekday: weekday,
      startMinute: start,
      endMinute: end,
    );

/// Lunes 08:00, estudio 08:00–13:00, sesión mínima 20, sin margen.
Recommendation? _next(
  List<TaskItem> tasks, {
  DateTime? day,
  DateTime? now,
  List<ScheduleBlock> schedule = const [],
  int minSession = 20,
  int buffer = 0,
}) =>
    RecommendationEngine.nextForDay(
      day: day ?? _monday,
      now: now ?? _eight,
      schedule: schedule,
      tasks: tasks,
      preferences: StudyPreferences(
        startMinute: 480,
        endMinute: 780,
        minSessionMinutes: minSession,
        bufferMinutes: buffer,
      ),
    );

String? _id(
  List<TaskItem> tasks, {
  List<ScheduleBlock> schedule = const [],
}) =>
    _next(tasks, schedule: schedule)?.task.id;

void main() {
  group('tareas que no se sugieren', () {
    test('sin tareas o sin huecos', () {
      expect(_next([]), isNull);
      expect(_next([_task('a')], schedule: [_busy(0, 1440)]), isNull);
    });

    test('completadas o sin minutos pendientes', () {
      expect(_next([_task('a', completed: true)]), isNull);
      expect(_next([_task('a', remaining: 0)]), isNull);
    });

    test('vencidas o que vencen justo ahora', () {
      expect(_next([_task('a', due: DateTime(2026, 11, 1))]), isNull);
      expect(_next([_task('a', due: _eight)]), isNull);
    });

    test('que vencen antes o al inicio del hueco', () {
      final schedule = [_busy(480, 600)]; // Libre desde las 10:00.
      expect(
        _next(
          [_task('a', due: DateTime(2026, 11, 2, 9, 30))],
          schedule: schedule,
        ),
        isNull,
      );
      expect(
        _next([_task('a', due: DateTime(2026, 11, 2, 10))], schedule: schedule),
        isNull,
      );
    });

    test('en un día pasado', () {
      expect(_next([_task('a')], now: DateTime(2026, 11, 3)), isNull);
    });

    test('se descartan sin impedir sugerir una viable', () {
      expect(
        _id([
          _task('vencida', due: DateTime(2026, 11, 1), priority: 3),
          _task('hecha', completed: true, priority: 3),
          _task('grande', remaining: 301, divisible: false, priority: 3),
          _task('viable', priority: 1),
        ]),
        'viable',
      );
    });
  });

  group('duración', () {
    test('indivisible: cabe justa en el hueco o no se sugiere', () {
      final schedule = [_busy(540, 780)]; // Único hueco: 08:00–09:00.
      final exact = _next(
        [_task('a', divisible: false)],
        schedule: schedule,
      )!;
      expect(exact.suggestedMinutes, 60);
      expect(
        _next(
          [_task('a', remaining: 61, divisible: false)],
          schedule: schedule,
        ),
        isNull,
      );
    });

    test('indivisible usa un hueco posterior si no cabe en el primero', () {
      final result = _next(
        [_task('a', divisible: false)],
        schedule: [_busy(520, 600)],
      )!;
      expect(result.slot.startMinute, 600);
      expect(result.suggestedMinutes, 60);
    });

    test('divisible: avanza lo que cabe en el hueco', () {
      final result = _next(
        [_task('a', remaining: 90)],
        schedule: [_busy(510, 780)],
      )!;
      expect(result.suggestedMinutes, 30);
    });

    test('la fecha límite recorta la sesión', () {
      final due = DateTime(2026, 11, 2, 8, 30);
      expect(_next([_task('a', due: due)])!.suggestedMinutes, 30);
      expect(_next([_task('a', due: due, divisible: false)]), isNull);
      expect(
        _next([_task('a', due: due, remaining: 30, divisible: false)])!
            .suggestedMinutes,
        30,
      );
    });

    test('no sugiere una sesión parcial menor que la mínima', () {
      expect(
        _next([_task('a', due: DateTime(2026, 11, 2, 8, 19))]),
        isNull,
      );
      expect(
        _next([_task('a', due: DateTime(2026, 11, 2, 8, 20))])!
            .suggestedMinutes,
        20,
      );
    });

    test('sí permite terminar una tarea más corta que la sesión mínima', () {
      expect(_next([_task('a', remaining: 10)])!.suggestedMinutes, 10);
    });
  });

  // Decisión de la líder (#10): máximo de 90 minutos por sesión recomendada.
  group('duración máxima de 90 minutos', () {
    test('la constante es 90', () {
      expect(RecommendationEngine.maxSessionMinutes, 90);
    });

    test('divisible: sesión parcial de 90 aunque el hueco sea mayor', () {
      final result = _next([_task('a', remaining: 600)])!; // Hueco de 300.
      expect(result.suggestedMinutes, 90);
      expect(result.reason, endsWith('Puedes avanzar 90 de 600 minutos.'));
    });

    test('divisible de 90 o menos: se termina en una sesión', () {
      expect(_next([_task('a', remaining: 90)])!.suggestedMinutes, 90);
      expect(
        _next([_task('a', remaining: 90)])!.reason,
        endsWith('En 90 minutos puedes terminarla.'),
      );
    });

    test('el hueco o la fecha límite pueden acortar por debajo de 90', () {
      expect(
        _next([_task('a', remaining: 600)], schedule: [_busy(540, 780)])!
            .suggestedMinutes,
        60,
      );
      expect(
        _next([_task('a', remaining: 600, due: DateTime(2026, 11, 2, 8, 45))])!
            .suggestedMinutes,
        45,
      );
    });

    test('indivisible de exactamente 90: se sugiere', () {
      expect(
        _next([_task('a', remaining: 90, divisible: false)])!.suggestedMinutes,
        90,
      );
    });

    // TODO(líder): confirmar que una indivisible > 90 nunca se recomienda.
    test('indivisible de más de 90: nunca se sugiere, aunque quepa el hueco',
        () {
      expect(_next([_task('a', remaining: 91, divisible: false)]), isNull);
      expect(_next([_task('a', remaining: 300, divisible: false)]), isNull);
      // Tampoco con todo el día libre.
      expect(
        RecommendationEngine.nextForDay(
          day: _monday,
          now: _eight,
          schedule: const [],
          tasks: [_task('a', remaining: 120, divisible: false)],
          preferences: const StudyPreferences(startMinute: 0, endMinute: 1440),
        ),
        isNull,
      );
    });

    test('una indivisible > 90 no impide sugerir otra viable', () {
      expect(
        _id([
          _task('grande', remaining: 120, divisible: false, priority: 3),
          _task('viable', priority: 1),
        ]),
        'viable',
      );
    });
  });

  group('hueco y horario', () {
    test('respeta clases y margen', () {
      final result = _next(
        [_task('a')],
        schedule: [_busy(480, 600)],
        buffer: 5,
      )!;
      expect(result.slot.startMinute, 605);
    });

    test('empieza en la hora actual', () {
      final result = _next([_task('a')], now: DateTime(2026, 11, 2, 9, 0, 1))!;
      expect(result.slot.startMinute, 541);
    });

    test('un día futuro usa su propio horario', () {
      final result = _next(
        [_task('a')],
        day: DateTime(2026, 11, 3),
        schedule: [_busy(480, 600, weekday: DateTime.tuesday)],
      )!;
      expect(result.slot.day, DateTime(2026, 11, 3));
      expect(result.slot.startMinute, 600);
    });

    test('la fecha límite es un instante: UTC y local dan lo mismo', () {
      final due = DateTime(2026, 11, 2, 8, 30);
      final local = _next([_task('a', due: due)])!;
      final utc = _next([_task('a', due: due.toUtc())])!;
      expect(utc.suggestedMinutes, local.suggestedMinutes);
      expect(utc.reason, local.reason);
    });

    // Política v0 aprobada por la líder (#10): primer hueco que admite alguna
    // tarea. Sujeta a evaluación durante las pruebas con estudiantes.
    test('usa el primer hueco aunque una urgente solo quepa después', () {
      final result = _next(
        [
          _task(
            'urgente',
            due: DateTime(2026, 11, 3),
            priority: 3,
            divisible: false,
          ),
          _task('leve', remaining: 20, priority: 1),
        ],
        schedule: [_busy(500, 560)],
      )!;
      expect(result.task.id, 'leve');
      expect(result.slot.endMinute, 500);
    });
  });

  group('orden de preferencia', () {
    test('a igualdad, gana la prioridad', () {
      expect(_id([_task('a', priority: 1), _task('b', priority: 2)]), 'b');
      expect(_id([_task('a', priority: 2), _task('b', priority: 3)]), 'b');
    });

    test('a igualdad, gana el tramo de urgencia más cercano', () {
      for (final hours in [24, 72, 168]) {
        final limit = _eight.add(Duration(hours: hours));
        expect(
          _id([
            _task('a', due: limit.add(const Duration(minutes: 1))),
            _task('b', due: limit),
          ]),
          'b',
          reason: '$hours horas',
        );
      }
    });

    test('a igualdad, gana la que aprovecha mejor el hueco', () {
      expect(_id([_task('a', remaining: 30), _task('b', remaining: 90)]), 'b');
    });

    test('terminar una tarea suma frente a dejarla a medias', () {
      // Ambas usan 90 minutos; solo "b" termina.
      expect(
        _id([_task('a', remaining: 120), _task('b', remaining: 90)]),
        'b',
      );
    });

    test('la urgencia pesa más que la prioridad', () {
      expect(
        _id([
          _task('importante', due: DateTime(2026, 12, 20), priority: 3),
          _task('urgente', due: DateTime(2026, 11, 2, 20), priority: 1),
        ]),
        'urgente',
      );
    });

    test('el empate se resuelve por id, sin depender del orden', () {
      final a = _task('a');
      final b = _task('b');
      expect(_id([a, b]), 'a');
      expect(_id([b, a]), 'a');
    });
  });

  group('explicación', () {
    String reason(TaskItem task, {List<ScheduleBlock> schedule = const []}) =>
        _next([task], schedule: schedule)!.reason;

    test('tarea lejana: no dice que la fecha está próxima', () {
      expect(
        reason(_task('a', due: DateTime(2026, 12, 2), priority: 1)),
        'Prioridad baja. Vence en más de 7 días. '
        'En 60 minutos puedes terminarla.',
      );
    });

    test('usa los plazos del ranking, con sus bordes', () {
      String at(int hours, int minutes) => reason(
            _task(
              'a',
              due: _eight.add(Duration(hours: hours, minutes: minutes)),
            ),
          );
      expect(at(24, 0), contains('Vence en 24 horas o menos.'));
      expect(at(24, 1), contains('Vence en 3 días o menos.'));
      expect(at(72, 0), contains('Vence en 3 días o menos.'));
      expect(at(72, 1), contains('Vence en 7 días o menos.'));
      expect(at(168, 0), contains('Vence en 7 días o menos.'));
      expect(at(168, 1), contains('Vence en más de 7 días.'));
    });

    test('nombra la prioridad', () {
      expect(reason(_task('a', priority: 1)), startsWith('Prioridad baja.'));
      expect(reason(_task('a', priority: 2)), startsWith('Prioridad media.'));
      expect(reason(_task('a', priority: 3)), startsWith('Prioridad alta.'));
    });

    test('indica la duración: terminar, avanzar y singular', () {
      expect(
        reason(_task('a', remaining: 90), schedule: [_busy(510, 780)]),
        endsWith('Puedes avanzar 30 de 90 minutos.'),
      );
      expect(
        reason(_task('a', remaining: 45)),
        endsWith('En 45 minutos puedes terminarla.'),
      );
      expect(
        reason(_task('a', remaining: 1)),
        endsWith('En 1 minuto puedes terminarla.'),
      );
    });
  });

  test('cumple las reglas en 3000 casos generados', () {
    final random = Random(10); // Semilla fija: siempre los mismos casos.
    var recommended = 0;
    for (var i = 0; i < 3000; i++) {
      final day = DateTime(2026, 11, 2 + random.nextInt(3));
      final now = DateTime(
        2026,
        11,
        2,
        random.nextInt(24),
        random.nextInt(60),
        random.nextInt(60),
      );
      final tasks = List.generate(
        random.nextInt(6),
        (k) => _task(
          't$k',
          due: now.add(Duration(minutes: random.nextInt(6000) - 600)),
          remaining: random.nextInt(400),
          priority: 1 + random.nextInt(3),
          divisible: random.nextBool(),
          completed: random.nextInt(5) == 0,
        ),
      );
      final schedule = List.generate(random.nextInt(4), (_) {
        final start = random.nextInt(1400);
        return _busy(
          start,
          min(1440, start + 1 + random.nextInt(200)),
          weekday: day.weekday,
        );
      });
      final preferences = StudyPreferences(
        startMinute: 480,
        endMinute: 1320,
        minSessionMinutes: 1 + random.nextInt(60),
        bufferMinutes: random.nextInt(15),
      );
      Recommendation? next(List<TaskItem> tasks) =>
          RecommendationEngine.nextForDay(
            day: day,
            now: now,
            schedule: schedule,
            tasks: tasks,
            preferences: preferences,
          );
      // Viabilidad calculada aparte: minutos que admite cada tarea por hueco.
      final slots = AvailabilityEngine.calculate(
        day: day,
        now: now,
        schedule: schedule,
        preferences: preferences,
      );
      int fits(TaskItem task, FreeSlot slot) {
        final start = day.add(Duration(minutes: slot.startMinute));
        final untilDue = task.dueAt.difference(start).inMinutes;
        final minutes = [
          slot.minutes,
          untilDue,
          task.remainingMinutes,
          RecommendationEngine.maxSessionMinutes,
        ].reduce(min);
        final viable = !task.completed &&
            minutes > 0 &&
            (minutes == task.remainingMinutes ||
                (task.divisible && minutes >= preferences.minSessionMinutes));
        return viable ? minutes : 0;
      }

      final first =
          slots.where((s) => tasks.any((t) => fits(t, s) > 0)).firstOrNull;
      final result = next(tasks);
      final reason = 'caso $i: día $day, ahora $now';
      expect(result == null, first == null, reason: reason);
      // Con los huecos ya calculados (#9) se elige exactamente lo mismo.
      final inSlots = RecommendationEngine.nextInSlots(
        slots: slots,
        now: now,
        tasks: tasks,
        preferences: preferences,
      );
      expect(inSlots?.task.id, result?.task.id, reason: reason);
      expect(
        inSlots?.slot.startMinute,
        result?.slot.startMinute,
        reason: reason,
      );
      expect(
        inSlots?.suggestedMinutes,
        result?.suggestedMinutes,
        reason: reason,
      );
      expect(inSlots?.reason, result?.reason, reason: reason);
      expect(
        next(tasks.reversed.toList())?.task.id,
        result?.task.id,
        reason: reason,
      );
      if (result == null) continue;
      recommended++;
      expect(result.slot.startMinute, first!.startMinute, reason: reason);
      expect(
        result.suggestedMinutes,
        fits(result.task, first),
        reason: reason,
      );
      expect(result.suggestedMinutes, greaterThan(0), reason: reason);
    }
    expect(recommended, greaterThan(500)); // El generador sí produce casos.
  });
}
