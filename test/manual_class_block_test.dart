import 'package:flutter_test/flutter_test.dart';

import '../lib/data/in_memory_manual_class_repository.dart';
import '../lib/data/supabase_manual_class_repository.dart';
import '../lib/domain/repositories/manual_class_repository.dart';

ManualClassBlock _valid({
  String subjectId = 'subj-1',
  int weekday = 1,
  int start = 450,
  int end = 540,
  DateTime? from,
  DateTime? until,
  String? room,
}) =>
    ManualClassBlock(
      subjectId: subjectId,
      weekday: weekday,
      startMinute: start,
      endMinute: end,
      validFrom: from ?? DateTime(2027, 2, 1),
      validUntil: until ?? DateTime(2027, 6, 30),
      room: room,
    );

Matcher _issue(ManualClassIssue issue) => throwsA(
      isA<InvalidManualClass>().having((e) => e.issue, 'issue', issue),
    );

void main() {
  group('ManualClassBlock · validación', () {
    test('acepta una clase válida y normaliza textos y fechas', () {
      final b = _valid(
        subjectId: '  subj-1 ',
        from: DateTime(2027, 2, 1, 15, 30),
        until: DateTime(2027, 2, 1, 8),
        room: '  ',
      );
      expect(b.subjectId, 'subj-1');
      expect(b.validFrom, DateTime(2027, 2, 1));
      expect(b.validUntil, DateTime(2027, 2, 1)); // Un solo día es válido.
      expect(b.room, isNull);
      expect(b.id, '');
    });

    test('materia obligatoria', () {
      expect(
        () => _valid(subjectId: '   '),
        _issue(ManualClassIssue.missingSubject),
      );
    });

    test('día ISO 1..7', () {
      expect(() => _valid(weekday: 0), _issue(ManualClassIssue.invalidWeekday));
      expect(() => _valid(weekday: 8), _issue(ManualClassIssue.invalidWeekday));
      expect(_valid(weekday: 7).weekday, 7);
    });

    test('inicio < fin dentro del día', () {
      expect(
        () => _valid(start: 540, end: 540),
        _issue(ManualClassIssue.invalidTimeRange),
      );
      expect(
        () => _valid(start: 600, end: 540),
        _issue(ManualClassIssue.invalidTimeRange),
      );
      expect(
        () => _valid(start: -1),
        _issue(ManualClassIssue.invalidTimeRange),
      );
      expect(
        () => _valid(end: 1441),
        _issue(ManualClassIssue.invalidTimeRange),
      );
      expect(_valid(start: 0, end: 1440).endMinute, 1440);
    });

    test('vigencia ordenada', () {
      expect(
        () => _valid(from: DateTime(2027, 6, 30), until: DateTime(2027, 2, 1)),
        _issue(ManualClassIssue.invalidValidity),
      );
    });

    test('copyWith revalida y permite quitar el aula', () {
      final b = _valid(room: 'A-101');
      expect(b.copyWith(clearRoom: true).room, isNull);
      expect(
        () => b.copyWith(endMinute: 100),
        _issue(ManualClassIssue.invalidTimeRange),
      );
    });
  });

  group('mapeo de filas', () {
    test('manualClassToRow no incluye user_id ni source', () {
      final row = manualClassToRow(_valid(room: 'A-101'));
      expect(row, {
        'subject_id': 'subj-1',
        'weekday': 1,
        'start_minute': 450,
        'end_minute': 540,
        'valid_from': '2027-02-01',
        'valid_until': '2027-06-30',
        'room': 'A-101',
      });
    });

    test('manualClassFromRow ida y vuelta', () {
      final b = manualClassFromRow({
        'id': 'b-1',
        'subject_id': 'subj-1',
        'weekday': 3,
        'start_minute': 600,
        'end_minute': 690,
        'valid_from': '2027-02-01',
        'valid_until': '2027-06-30',
        'room': null,
      });
      expect(b.id, 'b-1');
      expect(b.weekday, 3);
      expect(b.validFrom, DateTime(2027, 2, 1));
      expect(manualClassToRow(b)['valid_until'], '2027-06-30');
    });

    test('fila manual sin materia se rechaza (contrato: materia obligatoria)',
        () {
      expect(
        () => manualClassFromRow({
          'id': 'b-1',
          'subject_id': null,
          'weekday': 3,
          'start_minute': 600,
          'end_minute': 690,
          'valid_from': '2027-02-01',
          'valid_until': '2027-06-30',
        }),
        _issue(ManualClassIssue.missingSubject),
      );
    });
  });

  group('InMemoryManualClassRepository', () {
    test('CRUD ordenado y errores tipados', () async {
      final repo = InMemoryManualClassRepository(
        subjectExists: (id) => id == 'subj-1',
      );
      final late = await repo
          .createManualClass(_valid(weekday: 2, start: 600, end: 660));
      final early = await repo.createManualClass(_valid(weekday: 1));
      // Choques permitidos: misma franja que `early`.
      await repo.createManualClass(_valid(weekday: 1));
      expect(early.id, isNotEmpty);
      expect((await repo.getManualClasses()).map((b) => b.weekday), [1, 1, 2]);

      final edited = await repo.updateManualClass(late.copyWith(room: 'B-2'));
      expect(edited.room, 'B-2');

      await expectLater(
        repo.createManualClass(_valid(subjectId: 'ajena')),
        throwsA(isA<ManualClassSubjectNotFound>()),
      );
      await expectLater(
        repo.updateManualClass(late.copyWith(id: 'no-existe')),
        throwsA(isA<ManualClassAccessDenied>()),
      );

      await repo.deleteManualClass(late.id);
      expect((await repo.getManualClasses()), hasLength(2));
      await expectLater(
        repo.deleteManualClass(late.id),
        throwsA(isA<ManualClassAccessDenied>()),
      );
    });
  });
}
