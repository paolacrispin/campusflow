import 'package:dabe_student_planner/data/supabase_schedule_repository.dart';
import 'package:dabe_student_planner/domain/models.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:dabe_student_planner/features/schedule/confirm_import_use_case.dart';
import 'package:dabe_student_planner/features/schedule/import_review_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Datos 100 % sintéticos: no corresponden a ningún horario real.
const _math = ImportedSubject(code: 'MAT101', group: 'A', name: 'Cálculo I');
const _mathZ2 = ImportedSubject(code: 'MAT101', group: 'Z2', name: 'Cálculo I');
const _monMath = ImportedBlock(
  code: 'MAT101',
  group: 'A',
  weekday: 1,
  startMinute: 450,
  endMinute: 540,
  room: 'A-1',
);

ConfirmedImport _normalize({
  List<ImportedSubject> subjects = const [_math],
  List<ImportedBlock> blocks = const [_monMath],
  DateTime? from,
  DateTime? until,
}) =>
    normalizeConfirmedImport(
      validFrom: from ?? DateTime(2026, 2, 2),
      validUntil: until ?? DateTime(2026, 6, 27),
      subjects: subjects,
      blocks: blocks,
    );

class _FakeRepo implements ScheduleRepository {
  final calls = <Map<String, Object>>[];

  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {
    calls.add({
      'from': validFrom,
      'until': validUntil,
      'subjects': subjects,
      'blocks': blocks,
    });
  }

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async => [];
}

void main() {
  group('normalizeConfirmedImport', () {
    test('elimina bloques idénticos (misma materia, día y horas)', () {
      final r = _normalize(
        blocks: [
          _monMath,
          _monMath,
          const ImportedBlock(
            code: ' MAT101 ',
            group: 'A',
            weekday: 1,
            startMinute: 450,
            endMinute: 540,
            room: 'otra aula',
          ),
        ],
      );
      expect(r.blocks, hasLength(1));
      expect(r.blocks.single.room, 'A-1');
    });

    test('grupos distintos de una misma sigla no se mezclan (PDF-05)', () {
      final r = _normalize(
        subjects: [_math, _mathZ2],
        blocks: [
          _monMath,
          const ImportedBlock(
            code: 'MAT101',
            group: 'Z2',
            weekday: 1,
            startMinute: 450,
            endMinute: 540,
          ),
        ],
      );
      expect(r.subjects, hasLength(2));
      expect(r.blocks.map((b) => b.subjectKey), ['MAT101-A', 'MAT101-Z2']);
    });

    test('recorta espacios y convierte textos vacíos en null', () {
      final r = _normalize(
        subjects: [
          const ImportedSubject(
            code: ' MAT101 ',
            group: ' A ',
            name: ' Cálculo I ',
            instructor: '  ',
          ),
        ],
        blocks: [
          const ImportedBlock(
            code: 'MAT101',
            group: 'A',
            weekday: 1,
            startMinute: 450,
            endMinute: 540,
            room: ' ',
          ),
        ],
      );
      expect(r.subjects.single.key, 'MAT101-A');
      expect(r.subjects.single.name, 'Cálculo I');
      expect(r.subjects.single.instructor, isNull);
      expect(r.blocks.single.room, isNull);
    });

    test('la vigencia se guarda como fecha, sin hora', () {
      final r = _normalize(
        from: DateTime(2026, 2, 2, 23, 59),
        until: DateTime(2026, 6, 27, 8),
      );
      expect(r.validFrom, DateTime(2026, 2, 2));
      expect(r.validUntil, DateTime(2026, 6, 27));
    });

    test('vigencia de un solo día es válida', () {
      final r = _normalize(from: DateTime(2026, 3, 2), until: DateTime(2026, 3, 2));
      expect(r.validFrom, r.validUntil);
    });

    void expectInvalid(void Function() f, String fragment) => expect(
          f,
          throwsA(
            isA<InvalidImportException>().having(
              (e) => e.problems.join(' | '),
              'problems',
              contains(fragment),
            ),
          ),
        );

    test('rechaza vigencia invertida', () {
      expectInvalid(
        () => _normalize(from: DateTime(2026, 6, 1), until: DateTime(2026, 2, 1)),
        'vigencia',
      );
    });

    test('rechaza lote sin materias', () {
      expectInvalid(() => _normalize(subjects: [], blocks: []), 'No hay materias');
    });

    test('rechaza materias repetidas o incompletas', () {
      expectInvalid(() => _normalize(subjects: [_math, _math]), 'repetida');
      expectInvalid(
        () => _normalize(
          subjects: [const ImportedSubject(code: 'MAT101', group: 'A', name: ' ')],
        ),
        'incompleta',
      );
    });

    test('rechaza bloques sin materia o fuera de rango', () {
      expectInvalid(
        () => _normalize(
          blocks: [
            const ImportedBlock(
              code: 'FIS100',
              group: 'A',
              weekday: 2,
              startMinute: 600,
              endMinute: 690,
            ),
          ],
        ),
        'ninguna materia',
      );
      for (final bad in [
        (8, 450, 540),
        (0, 450, 540),
        (1, 540, 540),
        (1, -1, 60),
        (1, 1400, 1441),
      ]) {
        expectInvalid(
          () => _normalize(
            blocks: [
              ImportedBlock(
                code: 'MAT101',
                group: 'A',
                weekday: bad.$1,
                startMinute: bad.$2,
                endMinute: bad.$3,
              ),
            ],
          ),
          'inválido',
        );
      }
    });

    test('rechaza lotes excesivos', () {
      final many = List.generate(
        kMaxImportedBlocks + 1,
        (i) => ImportedBlock(
          code: 'MAT101',
          group: 'A',
          weekday: 1,
          startMinute: i,
          endMinute: i + 1,
        ),
      );
      expectInvalid(() => _normalize(blocks: many), 'Demasiados bloques');
    });

    test('materia sin bloques es válida (se guarda solo la materia)', () {
      final r = _normalize(blocks: []);
      expect(r.subjects, hasLength(1));
      expect(r.blocks, isEmpty);
    });
  });

  group('isoWeekBounds', () {
    test('devuelve lunes y domingo de la semana', () {
      // 2026-11-18 es miércoles.
      final (mon, sun) = isoWeekBounds(DateTime(2026, 11, 18, 15));
      expect(mon, DateTime(2026, 11, 16));
      expect(sun, DateTime(2026, 11, 22));
    });

    test('domingo pertenece a la semana que empezó el lunes anterior', () {
      final (mon, sun) = isoWeekBounds(DateTime(2026, 11, 22));
      expect(mon, DateTime(2026, 11, 16));
      expect(sun, DateTime(2026, 11, 22));
    });

    test('cruza cambio de mes y año', () {
      final (mon, sun) = isoWeekBounds(DateTime(2027, 1, 1)); // viernes
      expect(mon, DateTime(2026, 12, 28));
      expect(sun, DateTime(2027, 1, 3));
    });
  });

  group('adaptador Supabase (sin red)', () {
    test('buildApplyImportParams arma el JSON que espera la RPC', () {
      final p = buildApplyImportParams(_normalize());
      expect(p, {
        'p_valid_from': '2026-02-02',
        'p_valid_until': '2026-06-27',
        'p_subjects': [
          {'code': 'MAT101', 'grp': 'A', 'name': 'Cálculo I', 'instructor': null},
        ],
        'p_blocks': [
          {
            'code': 'MAT101',
            'grp': 'A',
            'weekday': 1,
            'start_minute': 450,
            'end_minute': 540,
            'room': 'A-1',
          },
        ],
      });
    });

    test('formatSqlDate rellena con ceros', () {
      expect(formatSqlDate(DateTime(2026, 3, 4)), '2026-03-04');
    });

    test('scheduleBlockFromRow mapea filas importadas y manuales', () {
      final imported = scheduleBlockFromRow({
        'id': 'b1',
        'weekday': 1,
        'start_minute': 450,
        'end_minute': 540,
        'valid_from': '2026-02-02',
        'valid_until': '2026-06-27',
        'subjects': {'course_code': 'MAT101', 'group_code': 'A'},
      });
      expect(imported.subjectCode, 'MAT101');
      expect(imported.activeOn(DateTime(2026, 3, 2)), isTrue); // lunes
      expect(imported.activeOn(DateTime(2026, 7, 6)), isFalse); // fuera

      final manual = scheduleBlockFromRow({
        'id': 'b2',
        'weekday': 3,
        'start_minute': 600,
        'end_minute': 660,
        'valid_from': '2026-02-02',
        'valid_until': '2026-06-27',
        'subjects': null,
      });
      expect(manual.subjectCode, '');
    });

    test('valida el lote antes de tocar la red y exige sesión', () async {
      // Cliente apuntando a un host inexistente: si hiciera red, fallaría
      // con otro error. Ninguna de estas llamadas llega a la RPC.
      final client = SupabaseClient(
        'http://127.0.0.1:9',
        'test-anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final repo = SupabaseScheduleRepository(client);

      await expectLater(
        repo.applyConfirmedImport(
          validFrom: DateTime(2026, 6, 1),
          validUntil: DateTime(2026, 2, 1),
          subjects: const [_math],
          blocks: const [_monMath],
        ),
        throwsA(isA<InvalidImportException>()),
      );
      await expectLater(
        repo.applyConfirmedImport(
          validFrom: DateTime(2026, 2, 2),
          validUntil: DateTime(2026, 6, 27),
          subjects: const [_math],
          blocks: const [_monMath],
        ),
        throwsA(isA<StateError>()),
      );
      await expectLater(repo.listForWeek(DateTime(2026, 3, 2)), throwsStateError);
      await client.dispose();
    });
  });

  group('ConfirmImportUseCase', () {
    const confirmed = ImportReviewResult(
      subjects: [
        ConfirmedSubject(
          courseCode: 'MAT101',
          groupCode: 'A',
          name: 'Cálculo I',
          instructor: '',
        ),
      ],
      blocks: [
        ConfirmedBlock(
          courseCode: 'MAT101',
          groupCode: 'A',
          weekday: 1,
          startMinute: 450,
          endMinute: 540,
          room: '',
        ),
      ],
    );

    test('construirlo no guarda nada; solo llamarlo con lo confirmado', () async {
      final repo = _FakeRepo();
      final useCase = ConfirmImportUseCase(repo);
      expect(repo.calls, isEmpty);

      await useCase(
        confirmed: confirmed,
        validFrom: DateTime(2026, 2, 2),
        validUntil: DateTime(2026, 6, 27),
      );

      expect(repo.calls, hasLength(1));
      final call = repo.calls.single;
      expect(call['from'], DateTime(2026, 2, 2));
      expect(call['until'], DateTime(2026, 6, 27));
      final subjects = call['subjects']! as List<ImportedSubject>;
      final blocks = call['blocks']! as List<ImportedBlock>;
      expect(subjects.single.key, 'MAT101-A');
      expect(subjects.single.instructor, isNull);
      expect(blocks.single.identity, 'MAT101-A|1|450|540');
      expect(blocks.single.room, isNull);
    });
  });
}
