import 'package:flutter_test/flutter_test.dart';

import '../lib/data/in_memory_personal_block_repository.dart';
import '../lib/data/in_memory_study_preferences_repository.dart';
import '../lib/domain/availability_service.dart';
import '../lib/domain/models.dart';
import '../lib/domain/repositories/personal_block_repository.dart';
import '../lib/domain/repositories/study_preferences_repository.dart';
import '../lib/domain/schedule_import.dart';

/// HU-08 / #9 · Servicio de disponibilidad con repositorios simulados.
/// Datos sintéticos; reloj inyectado.
final _monday = DateTime(2030, 3, 4);
final _sundayBefore = DateTime(2030, 3, 3);
final _from = DateTime(2030, 2, 1);
final _until = DateTime(2030, 6, 30);

/// Estudio 08:00–13:00, sesión mínima 20 y buffer 5 (valores de prueba
/// guardados por el estudiante sintético, no supuestos).
const _prefs = StudyPreferences(
  startMinute: 480,
  endMinute: 780,
  minSessionMinutes: 20,
  bufferMinutes: 5,
);

class _FakeClasses implements ScheduleRepository {
  List<ScheduleBlock> blocks;
  Object? error;
  final weeks = <DateTime>[];
  _FakeClasses([this.blocks = const []]);

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async {
    weeks.add(referenceDate);
    if (error != null) throw error!;
    return blocks;
  }

  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) =>
      throw UnimplementedError();
}

class _FailingPreferences implements StudyPreferencesRepository {
  @override
  Future<StudyPreferences?> getStudyPreferences() async =>
      throw const StudyPreferencesFailure();

  @override
  Future<StudyPreferences> saveStudyPreferences(StudyPreferences p) =>
      throw UnimplementedError();
}

class _FailingBlocks extends InMemoryPersonalBlockRepository {
  var calls = 0;
  @override
  Future<List<PersonalBlock>> getPersonalBlocks() async {
    calls++;
    throw const PersonalBlockAccessDenied();
  }
}

ScheduleBlock _class(
  int start,
  int end, {
  int weekday = DateTime.monday,
  DateTime? from,
  DateTime? until,
}) =>
    ScheduleBlock(
      id: 'c-$weekday-$start',
      subjectCode: 'SYN',
      weekday: weekday,
      startMinute: start,
      endMinute: end,
      validFrom: from ?? _from,
      validUntil: until ?? _until,
    );

PersonalBlock _block(
  int start,
  int end, {
  int weekday = DateTime.monday,
  DateTime? from,
  DateTime? until,
}) =>
    PersonalBlock(
      title: 'Bloqueo sintético',
      weekday: weekday,
      startMinute: start,
      endMinute: end,
      validFrom: from ?? _from,
      validUntil: until ?? _until,
    );

Future<AvailabilityResult> _run({
  StudyPreferencesRepository? preferences,
  ScheduleRepository? classes,
  PersonalBlockRepository? personalBlocks,
  List<PersonalBlock> blocks = const [],
  DateTime? day,
  DateTime? now,
}) async {
  final blockRepo = personalBlocks ?? InMemoryPersonalBlockRepository();
  for (final b in blocks) {
    await blockRepo.createPersonalBlock(b);
  }
  return AvailabilityService(
    preferences: preferences ?? InMemoryStudyPreferencesRepository(_prefs),
    classes: classes ?? _FakeClasses(),
    personalBlocks: blockRepo,
  ).freeSlotsForDay(day: day ?? _monday, now: now ?? _sundayBefore);
}

List<(int, int)> _slots(AvailabilityResult result) {
  expect(result, isA<AvailabilityReady>());
  return [
    for (final s in (result as AvailabilityReady).slots)
      (s.startMinute, s.endMinute),
  ];
}

void main() {
  group('preferencias', () {
    test('sin preferencias guardadas: configuración pendiente', () async {
      final classes = _FakeClasses([_class(540, 600)]);
      final blocks = _FailingBlocks();
      final result = await _run(
        preferences: InMemoryStudyPreferencesRepository(),
        classes: classes,
        personalBlocks: blocks,
      );
      expect(result, isA<AvailabilityNeedsPreferences>());
      // No calcula ni carga nada más con valores supuestos.
      expect(classes.weeks, isEmpty);
      expect(blocks.calls, 0);
    });

    test('usa las preferencias guardadas, no las de por defecto', () async {
      final result = await _run(
        preferences: InMemoryStudyPreferencesRepository(
          const StudyPreferences(
            startMinute: 600,
            endMinute: 700,
            minSessionMinutes: 30,
            bufferMinutes: 0,
          ),
        ),
      );
      expect(_slots(result), [(600, 700)]);
      expect((result as AvailabilityReady).preferences.startMinute, 600);
    });
  });

  group('errores de carga: nunca se ofrece tiempo libre', () {
    test('falla la lectura de preferencias', () async {
      final result = await _run(preferences: _FailingPreferences());
      expect(
        result,
        isA<AvailabilityLoadFailed>()
            .having((r) => r.source, 'source', AvailabilitySource.preferences)
            .having((r) => r.error, 'error', isA<StudyPreferencesFailure>()),
      );
    });

    test('fallan las clases (p. ej. sin sesión)', () async {
      final classes = _FakeClasses()..error = StateError('sin sesión');
      final result = await _run(classes: classes);
      expect(
        result,
        isA<AvailabilityLoadFailed>()
            .having((r) => r.source, 'source', AvailabilitySource.classes),
      );
    });

    test('fallan los bloqueos personales', () async {
      final result = await _run(
        classes: _FakeClasses([_class(540, 600)]),
        personalBlocks: _FailingBlocks(),
      );
      expect(
        result,
        isA<AvailabilityLoadFailed>()
            .having(
              (r) => r.source,
              'source',
              AvailabilitySource.personalBlocks,
            )
            .having((r) => r.error, 'error', isA<PersonalBlockAccessDenied>()),
      );
    });

    test('un día sin tiempo libre no es un error', () async {
      final result = await _run(classes: _FakeClasses([_class(0, 1440)]));
      expect(_slots(result), isEmpty);
    });
  });

  group('combina clases y bloqueos', () {
    test('descuenta ambos con el mismo buffer', () async {
      final result = await _run(
        classes: _FakeClasses([_class(540, 600)]),
        blocks: [_block(660, 720)],
      );
      expect(_slots(result), [(480, 535), (605, 655), (725, 780)]);
    });

    test('consulta las clases de la semana del día pedido', () async {
      final classes = _FakeClasses();
      await _run(classes: classes);
      expect(classes.weeks, [_monday]);
    });

    test('ningún hueco se solapa con clases o bloqueos', () async {
      final classes = [_class(500, 530), _class(610, 640)];
      final blocks = [_block(560, 590), _block(700, 760)];
      final result = await _run(
        classes: _FakeClasses(classes),
        blocks: blocks,
      );
      final slots = _slots(result);
      expect(slots, isNotEmpty);
      final busy = [
        for (final c in classes) (c.startMinute, c.endMinute),
        for (final b in blocks) (b.startMinute, b.endMinute),
      ];
      for (final (start, end) in slots) {
        for (final (bStart, bEnd) in busy) {
          expect(
            start < bEnd + 5 && bStart - 5 < end,
            isFalse,
            reason: 'hueco $start-$end vs ocupado $bStart-$bEnd',
          );
        }
      }
    });

    test('superposición entre clase y bloqueo cuenta como un solo tramo',
        () async {
      final result = await _run(
        classes: _FakeClasses([_class(540, 600)]),
        blocks: [_block(570, 660)],
      );
      expect(_slots(result), [(480, 535), (665, 780)]);
    });

    test('ignora bloqueos y clases de otro día', () async {
      final result = await _run(
        classes: _FakeClasses([_class(540, 600, weekday: DateTime.tuesday)]),
        blocks: [_block(600, 700, weekday: DateTime.sunday)],
      );
      expect(_slots(result), [(480, 780)]);
    });
  });

  group('vigencia', () {
    test('ignora bloqueos fuera de vigencia', () async {
      final result = await _run(
        blocks: [
          _block(540, 600, from: DateTime(2030, 3, 5), until: _until),
          _block(660, 720, from: _from, until: DateTime(2030, 3, 3)),
        ],
      );
      expect(_slots(result), [(480, 780)]);
    });

    test('ignora clases fuera de vigencia y respeta los bordes', () async {
      final result = await _run(
        classes: _FakeClasses([
          _class(540, 600, from: DateTime(2030, 3, 5)),
          _class(660, 720, until: _monday), // Último día: cuenta.
        ]),
      );
      expect(_slots(result), [(480, 655), (725, 780)]);
    });
  });

  group('reglas de horario', () {
    test('descarta huecos menores que la sesión mínima', () async {
      // Entre 545 y 560 quedan 15 minutos (< 20): no es hueco.
      final result = await _run(
        classes: _FakeClasses([_class(500, 540)]),
        blocks: [_block(565, 600)],
      );
      expect(_slots(result), [(605, 780)]);
    });

    test('hoy empieza en la hora actual', () async {
      final result = await _run(now: DateTime(2030, 3, 4, 9, 30));
      expect(_slots(result), [(570, 780)]);
    });

    test('un día pasado no tiene huecos', () async {
      final result = await _run(now: DateTime(2030, 3, 5));
      expect(_slots(result), isEmpty);
    });

    test('el buffer no cruza medianoche (limitación aprobada)', () async {
      final result = await _run(
        preferences: InMemoryStudyPreferencesRepository(
          const StudyPreferences(
            startMinute: 0,
            endMinute: 1440,
            minSessionMinutes: 20,
            bufferMinutes: 15,
          ),
        ),
        blocks: [
          _block(1430, 1440, weekday: DateTime.sunday), // Domingo 23:50.
          _block(0, 10, weekday: DateTime.tuesday), // Martes 00:00.
        ],
      );
      // Ni el domingo ni el martes recortan el lunes.
      expect(_slots(result), [(0, 1440)]);
    });
  });
}
