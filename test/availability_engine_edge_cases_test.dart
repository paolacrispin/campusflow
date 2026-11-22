import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import '../lib/domain/availability_engine.dart';
import '../lib/domain/models.dart';

/// HU-08 / #9 · Bordes y reglas del motor de disponibilidad.
/// Datos sintéticos; reloj inyectado.
final _monday = DateTime(2026, 11, 2);

ScheduleBlock _block(
  int start,
  int end, {
  int weekday = DateTime.monday,
  DateTime? from,
  DateTime? until,
}) =>
    ScheduleBlock(
      id: '$weekday-$start-$end',
      subjectCode: 'SYN',
      weekday: weekday,
      startMinute: start,
      endMinute: end,
      validFrom: from,
      validUntil: until,
    );

/// Rango de estudio 08:00–13:00, sesión mínima 20, sin margen.
List<(int, int)> _slots(
  List<ScheduleBlock> schedule, {
  DateTime? day,
  DateTime? now,
  int start = 480,
  int end = 780,
  int minSession = 20,
  int buffer = 0,
}) =>
    AvailabilityEngine.calculate(
      day: day ?? _monday,
      now: now ?? _monday,
      schedule: schedule,
      preferences: StudyPreferences(
        startMinute: start,
        endMinute: end,
        minSessionMinutes: minSession,
        bufferMinutes: buffer,
      ),
    ).map((s) => (s.startMinute, s.endMinute)).toList();

/// Cálculo independiente, minuto a minuto, de los huecos esperados.
List<(int, int)> _oracle(
  List<ScheduleBlock> schedule, {
  required DateTime day,
  required DateTime now,
  required int start,
  required int end,
  required int minSession,
  required int buffer,
}) {
  final today = DateTime(now.year, now.month, now.day);
  if (day.isBefore(today)) return [];
  final active = schedule.where((b) => b.activeOn(day)).toList();
  final nowMs = now.difference(today).inMilliseconds;
  final result = <(int, int)>[];
  int? open;
  for (var m = start; m <= end; m++) {
    final free = m < end &&
        (day != today || m * 60000 >= nowMs) &&
        !active.any(
          (b) => m >= b.startMinute - buffer && m < b.endMinute + buffer,
        );
    if (free) {
      open ??= m;
    } else if (open != null) {
      if (m - open >= minSession) result.add((open, m));
      open = null;
    }
  }
  return result;
}

void main() {
  group('rango de estudio y fronteras del día', () {
    test('sin ocupaciones devuelve el rango completo del día pedido', () {
      final slots = AvailabilityEngine.calculate(
        day: DateTime(2026, 11, 2, 17, 30), // La hora de `day` no cuenta.
        now: _monday,
        schedule: const [],
        preferences: const StudyPreferences(startMinute: 480, endMinute: 780),
      );
      expect(slots.single.day, _monday);
      expect(slots.single.startMinute, 480);
      expect(slots.single.endMinute, 780);
    });

    test('admite el día completo 00:00–24:00', () {
      expect(_slots([], start: 0, end: 1440), [(0, 1440)]);
      expect(
        _slots([_block(0, 60), _block(1380, 1440)], start: 0, end: 1440),
        [(60, 1380)],
      );
    });

    test('recorta bloques que exceden el rango e ignora los externos', () {
      expect(_slots([_block(420, 540), _block(720, 900)]), [(540, 720)]);
      expect(_slots([_block(0, 480), _block(780, 1440)]), [(480, 780)]);
    });

    test('un bloque que cubre todo el rango no deja huecos', () {
      expect(_slots([_block(480, 780)]), isEmpty);
      expect(_slots([_block(0, 1440)]), isEmpty);
    });

    test('solo cuenta el día de la semana pedido', () {
      final sunday = DateTime(2026, 11, 8);
      final blocks = [_block(600, 660, weekday: DateTime.sunday)];
      expect(_slots(blocks), [(480, 780)]);
      expect(_slots(blocks, day: sunday), [(480, 600), (660, 780)]);
    });

    // Comportamiento vigente, no necesariamente deseado.
    // TODO(líder): decidir si el margen debe pasar de un día al siguiente.
    test('el margen no se extiende al día anterior ni al siguiente', () {
      expect(
        _slots(
          [
            _block(1380, 1440, weekday: DateTime.sunday),
            _block(0, 60, weekday: DateTime.tuesday),
          ],
          start: 0,
          end: 1440,
          buffer: 10,
        ),
        [(0, 1440)],
      );
    });
  });

  group('hora actual', () {
    test('un día pasado no tiene huecos, incluso al cambiar de mes o año', () {
      expect(_slots([], now: DateTime(2026, 11, 3)), isEmpty);
      expect(
        _slots([], day: DateTime(2026, 12, 31), now: DateTime(2027)),
        isEmpty,
      );
    });

    test('un día futuro ignora la hora actual', () {
      expect(_slots([], now: DateTime(2026, 11, 1, 23, 59)), [(480, 780)]);
    });

    test('hoy empieza en la hora actual y redondea hacia arriba', () {
      expect(_slots([], now: DateTime(2026, 11, 2, 7, 59, 59)), [(480, 780)]);
      expect(_slots([], now: DateTime(2026, 11, 2, 8)), [(480, 780)]);
      expect(_slots([], now: DateTime(2026, 11, 2, 9, 0)), [(540, 780)]);
      expect(_slots([], now: DateTime(2026, 11, 2, 9, 0, 1)), [(541, 780)]);
      expect(_slots([], now: DateTime(2026, 11, 2, 9, 0, 0, 1)), [(541, 780)]);
    });

    test('dentro de un bloque o de su margen espera a que terminen', () {
      final blocks = [_block(540, 600)];
      final inside = DateTime(2026, 11, 2, 9, 30);
      final inBuffer = DateTime(2026, 11, 2, 10, 2);
      expect(_slots(blocks, now: inside, buffer: 5), [(605, 780)]);
      expect(_slots(blocks, now: inBuffer, buffer: 5), [(605, 780)]);
    });

    test('al final del rango exige la sesión mínima', () {
      expect(_slots([], now: DateTime(2026, 11, 2, 12, 40)), [(760, 780)]);
      expect(_slots([], now: DateTime(2026, 11, 2, 12, 41)), isEmpty);
      expect(_slots([], now: DateTime(2026, 11, 2, 12, 40, 1)), isEmpty);
      expect(_slots([], now: DateTime(2026, 11, 2, 13)), isEmpty);
      expect(_slots([], now: DateTime(2026, 11, 2, 23, 59, 59)), isEmpty);
    });
  });

  group('sesión mínima y margen', () {
    test('descarta huecos de 19 min y conserva los de 20 y 21', () {
      List<(int, int)> gap(int minutes) =>
          _slots([_block(480, 600), _block(600 + minutes, 780)]);
      expect(gap(19), isEmpty);
      expect(gap(20), [(600, 620)]);
      expect(gap(21), [(600, 621)]);
    });

    test('aplica la sesión mínima también al inicio del rango', () {
      expect(_slots([_block(499, 780)]), isEmpty);
      expect(_slots([_block(500, 780)]), [(480, 500)]);
    });

    test('el margen se descuenta antes y después del bloque', () {
      expect(
        _slots([_block(600, 660)], buffer: 10),
        [(480, 590), (670, 780)],
      );
    });

    test('el margen puede volver corto un hueco', () {
      final blocks = [_block(480, 600), _block(630, 780)];
      expect(_slots(blocks, buffer: 5), [(605, 625)]);
      expect(_slots(blocks, buffer: 6), isEmpty);
      expect(_slots(blocks, buffer: 20), isEmpty); // Los márgenes se cruzan.
    });

    test('el margen de un bloque fuera del rango sí entra en él', () {
      expect(_slots([_block(400, 478)], buffer: 5), [(483, 780)]);
      expect(_slots([_block(782, 900)], buffer: 5), [(480, 777)]);
    });

    test('los bloques contiguos no generan hueco', () {
      expect(
        _slots([_block(540, 600), _block(600, 660)], minSession: 1),
        [(480, 540), (660, 780)],
      );
    });
  });

  group('solapamientos', () {
    test('une cruces, duplicados y bloques desordenados', () {
      expect(
        _slots([
          _block(660, 700),
          _block(540, 600),
          _block(570, 630),
          _block(540, 600),
        ]),
        [(480, 540), (630, 660), (700, 780)],
      );
    });

    test('un bloque contenido en otro no adelanta el final', () {
      expect(
        _slots([_block(500, 700), _block(520, 540), _block(560, 580)]),
        [(480, 500), (700, 780)],
      );
      expect(_slots([_block(500, 520), _block(500, 700)]).last, (700, 780));
    });

    test('no modifica la lista recibida', () {
      final blocks = List<ScheduleBlock>.unmodifiable(
        [_block(660, 700), _block(540, 600)],
      );
      expect(_slots(blocks), hasLength(3));
      expect(blocks.map((b) => b.startMinute), [660, 540]);
    });
  });

  group('vigencia', () {
    test('incluye el primer y el último día y excluye los vecinos', () {
      final blocks = [
        _block(
          480,
          780,
          from: DateTime(2026, 11, 9, 23), // La hora no cuenta.
          until: DateTime(2026, 11, 16, 1),
        ),
      ];
      List<(int, int)> on(int day) =>
          _slots(blocks, day: DateTime(2026, 11, day));
      expect(on(2), [(480, 780)]);
      expect(on(9), isEmpty);
      expect(on(16), isEmpty);
      expect(on(23), [(480, 780)]);
    });

    test('los límites abiertos no caducan', () {
      final far = DateTime(2030, 11, 4); // Lunes.
      expect(_slots([_block(480, 780)], day: far), isEmpty);
      expect(
        _slots([_block(480, 780, from: DateTime(2026))], day: far),
        isEmpty,
      );
      expect(
        _slots([_block(480, 780, until: DateTime(2026))], day: far),
        [(480, 780)],
      );
    });

    test('funciona el 29 de febrero', () {
      final leap = DateTime(2028, 2, 29); // Martes.
      expect(
        _slots(
          [
            _block(
              600,
              660,
              weekday: DateTime.tuesday,
              from: leap,
              until: leap,
            ),
          ],
          day: leap,
        ),
        [(480, 600), (660, 780)],
      );
    });
  });

  test('rechaza preferencias inválidas', () {
    for (final call in <List<(int, int)> Function()>[
      () => _slots([], start: -1),
      () => _slots([], end: 1441),
      () => _slots([], start: 600, end: 600),
      () => _slots([], start: 700, end: 600),
      () => _slots([], buffer: -1),
      () => _slots([], minSession: 0),
    ]) {
      expect(call, throwsArgumentError);
    }
  });

  test('usa el horario del fixture sintético', () {
    final json = jsonDecode(
      File('fixtures/synthetic_schedule.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final schedule = [
      for (final b in (json['blocks'] as List).cast<Map<String, dynamic>>())
        ScheduleBlock(
          id: '${b['subject_code']}-${b['weekday']}',
          subjectCode: b['subject_code'] as String,
          weekday: b['weekday'] as int,
          startMinute: b['start_minute'] as int,
          endMinute: b['end_minute'] as int,
        ),
    ];
    expect(_slots(schedule, buffer: 5), [(575, 780)]);
    expect(
      _slots(schedule, day: DateTime(2026, 11, 3), buffer: 5),
      [(480, 595), (695, 780)],
    );
    expect(
      _slots(schedule, day: DateTime(2026, 11, 4), buffer: 5),
      [(480, 780)],
    );
  });

  test('coincide con un cálculo independiente en 3000 casos generados', () {
    final random = Random(9); // Semilla fija: siempre los mismos casos.
    for (var i = 0; i < 3000; i++) {
      final day = DateTime(2026, 11, 2 + random.nextInt(7));
      final now = DateTime(
        2026,
        11,
        2 + random.nextInt(7),
        random.nextInt(24),
        random.nextInt(60),
        random.nextInt(3) * 20,
        random.nextInt(2) * 500,
      );
      final start = random.nextInt(1440);
      final end = start + 1 + random.nextInt(1440 - start);
      final minSession = 1 + random.nextInt(90);
      final buffer = random.nextInt(31);
      final schedule = List.generate(random.nextInt(7), (_) {
        final from = random.nextInt(1440);
        final to = from + 1 + random.nextInt(min(240, 1440 - from));
        return _block(
          from,
          to,
          weekday: random.nextInt(3) == 0
              ? 1 + random.nextInt(7)
              : day.weekday,
          from: random.nextBool()
              ? DateTime(2026, 11, 1 + random.nextInt(9))
              : null,
          until: random.nextBool()
              ? DateTime(2026, 11, 1 + random.nextInt(9))
              : null,
        );
      });
      expect(
        _slots(
          schedule,
          day: day,
          now: now,
          start: start,
          end: end,
          minSession: minSession,
          buffer: buffer,
        ),
        _oracle(
          schedule,
          day: day,
          now: now,
          start: start,
          end: end,
          minSession: minSession,
          buffer: buffer,
        ),
        reason: 'caso $i: día $day, ahora $now, rango $start-$end, '
            'mínimo $minSession, margen $buffer',
      );
    }
  });
}
