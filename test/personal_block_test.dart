import 'package:flutter_test/flutter_test.dart';

import '../lib/data/in_memory_personal_block_repository.dart';
import '../lib/data/supabase_personal_block_repository.dart';
import '../lib/domain/repositories/personal_block_repository.dart';

PersonalBlock _valid({
  String title = 'Gimnasio',
  int weekday = 1,
  int start = 450,
  int end = 540,
  DateTime? from,
  DateTime? until,
}) =>
    PersonalBlock(
      title: title,
      weekday: weekday,
      startMinute: start,
      endMinute: end,
      validFrom: from ?? DateTime(2027, 2, 1),
      validUntil: until ?? DateTime(2027, 6, 30),
    );

Matcher _issue(PersonalBlockIssue issue) => throwsA(
      isA<InvalidPersonalBlock>().having((e) => e.issue, 'issue', issue),
    );

void main() {
  group('PersonalBlock · validación', () {
    test('acepta un bloqueo válido y normaliza título y fechas', () {
      final b = _valid(
        title: '  Gimnasio ',
        from: DateTime(2027, 2, 1, 15, 30),
        until: DateTime(2027, 2, 1, 8),
      );
      expect(b.title, 'Gimnasio');
      expect(b.validFrom, DateTime(2027, 2, 1));
      expect(b.validUntil, DateTime(2027, 2, 1)); // Un solo día es válido.
      expect(b.id, '');
    });

    test('título obligatorio', () {
      expect(() => _valid(title: '  '), _issue(PersonalBlockIssue.missingTitle));
    });

    test('día ISO 1..7', () {
      expect(
        () => _valid(weekday: 0),
        _issue(PersonalBlockIssue.invalidWeekday),
      );
      expect(
        () => _valid(weekday: 8),
        _issue(PersonalBlockIssue.invalidWeekday),
      );
      expect(_valid(weekday: 7).weekday, 7);
    });

    test('inicio < fin dentro del día; no cruza medianoche', () {
      for (final (start, end) in [(540, 540), (1380, 60), (-1, 60), (0, 1441)]) {
        expect(
          () => _valid(start: start, end: end),
          _issue(PersonalBlockIssue.invalidTimeRange),
          reason: '$start-$end',
        );
      }
      expect(_valid(start: 0, end: 1440).endMinute, 1440);
    });

    test('vigencia ordenada', () {
      expect(
        () => _valid(from: DateTime(2027, 6, 30), until: DateTime(2027, 2, 1)),
        _issue(PersonalBlockIssue.invalidValidity),
      );
    });

    test('copyWith cambia campos y revalida', () {
      final b = _valid();
      expect(b.copyWith(title: 'Trabajo').title, 'Trabajo');
      expect(
        () => b.copyWith(endMinute: 100),
        _issue(PersonalBlockIssue.invalidTimeRange),
      );
    });
  });

  group('mapeo de filas', () {
    test('personalBlockToRow no incluye id ni user_id', () {
      expect(personalBlockToRow(_valid()), {
        'title': 'Gimnasio',
        'weekday': 1,
        'start_minute': 450,
        'end_minute': 540,
        'valid_from': '2027-02-01',
        'valid_until': '2027-06-30',
      });
    });

    test('personalBlockFromRow ida y vuelta', () {
      final b = personalBlockFromRow({
        'id': 'p-1',
        'title': 'Trabajo',
        'weekday': 3,
        'start_minute': 600,
        'end_minute': 690,
        'valid_from': '2027-02-01',
        'valid_until': '2027-06-30',
      });
      expect(b.id, 'p-1');
      expect(b.weekday, 3);
      expect(b.validFrom, DateTime(2027, 2, 1));
      expect(personalBlockToRow(b)['valid_until'], '2027-06-30');
    });
  });

  test('InMemoryPersonalBlockRepository: CRUD ordenado y errores tipados',
      () async {
    final repo = InMemoryPersonalBlockRepository();
    final late = await repo
        .createPersonalBlock(_valid(weekday: 2, start: 600, end: 660));
    final noon = await repo.createPersonalBlock(_valid(start: 720, end: 780));
    final early = await repo.createPersonalBlock(_valid());
    // Cruces permitidos: misma franja que `early`.
    await repo.createPersonalBlock(_valid(title: 'Otro'));
    final listed = await repo.getPersonalBlocks();
    expect(
      listed.map((b) => (b.weekday, b.startMinute)),
      [(1, 450), (1, 450), (1, 720), (2, 600)],
    );
    expect({late.id, noon.id, early.id}, hasLength(3));

    final edited = await repo.updatePersonalBlock(late.copyWith(title: 'Cena'));
    expect(edited.title, 'Cena');
    expect((await repo.getPersonalBlocks()).last.title, 'Cena');

    await expectLater(
      repo.updatePersonalBlock(late.copyWith(id: 'no-existe')),
      throwsA(isA<PersonalBlockAccessDenied>()),
    );
    await repo.deletePersonalBlock(late.id);
    expect(await repo.getPersonalBlocks(), hasLength(3));
    await expectLater(
      repo.deletePersonalBlock(late.id),
      throwsA(isA<PersonalBlockAccessDenied>()),
    );
  });
}
