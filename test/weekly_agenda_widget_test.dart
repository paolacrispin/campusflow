import 'dart:async';

import 'package:dabe_student_planner/domain/models.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:dabe_student_planner/data/supabase_schedule_repository.dart';
import 'package:dabe_student_planner/features/agenda/weekly_agenda_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeScheduleRepository implements ScheduleRepository {
  Future<List<ScheduleBlock>> Function(DateTime)? load;
  final weeks = <DateTime>[];

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime date) {
    weeks.add(date);
    return load?.call(date) ?? Future.value([]);
  }

  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {}
}

ScheduleBlock block(
  String id, {
  int weekday = 1,
  DateTime? from,
  DateTime? until,
}) => ScheduleBlock(
  id: id,
  subjectCode: 'MAT101',
  subjectName: 'Álgebra sintética',
  groupCode: 'B',
  room: 'A-12',
  weekday: weekday,
  startMinute: 8 * 60,
  endMinute: 9 * 60 + 30,
  validFrom: from,
  validUntil: until,
);

void main() {
  final today = DateTime(2026, 11, 18); // miércoles

  test('mapea materia, grupo y aula desde la fila del repositorio', () {
    final result = scheduleBlockFromRow({
      'id': 'synthetic-id',
      'weekday': 3,
      'start_minute': 480,
      'end_minute': 570,
      'valid_from': '2026-11-18',
      'valid_until': '2026-11-18',
      'room': 'A-12',
      'subjects': {
        'course_code': 'MAT101',
        'group_code': 'B',
        'name': 'Álgebra sintética',
      },
    });
    expect(result.subjectCode, 'MAT101');
    expect(result.subjectName, 'Álgebra sintética');
    expect(result.groupCode, 'B');
    expect(result.room, 'A-12');
    expect(result.activeOn(today), isTrue);
  });

  Future<void> mount(WidgetTester tester, FakeScheduleRepository repo) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeeklyAgendaScreen(repository: repo, today: today),
        ),
      ),
    );
  }

  testWidgets('muestra semana, materia, grupo, aula y evita duplicados', (
    tester,
  ) async {
    final repo = FakeScheduleRepository()
      ..load = (_) async => [
        block('pdf'),
        block('pdf'),
        block('manual', weekday: 3),
      ];
    await mount(tester, repo);
    await tester.pumpAndSettle();

    expect(repo.weeks.single, DateTime(2026, 11, 16));
    expect(find.text('16/11 – 22/11 · 2026'), findsOneWidget);
    expect(find.byKey(const ValueKey('agenda-class-pdf')), findsOneWidget);
    expect(find.byKey(const ValueKey('agenda-class-manual')), findsOneWidget);
    expect(find.text('Álgebra sintética'), findsNWidgets(2));
    expect(find.textContaining('Grupo B'), findsNWidgets(2));
    expect(find.textContaining('Aula A-12'), findsNWidgets(2));
  });

  testWidgets('respeta vigencia por fecha de clase y navega semanas', (
    tester,
  ) async {
    final repo = FakeScheduleRepository()
      ..load = (_) async => [
        block('before', from: DateTime(2026, 11, 17), until: DateTime(2026, 11, 18)),
        block(
          'during',
          weekday: 3,
          from: DateTime(2026, 11, 18),
          until: DateTime(2026, 11, 18),
        ),
      ];
    await mount(tester, repo);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda-class-before')), findsNothing);
    expect(find.byKey(const ValueKey('agenda-class-during')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('next-week')));
    await tester.pumpAndSettle();
    expect(repo.weeks.last, DateTime(2026, 11, 23));
    expect(find.text('No tienes clases esta semana.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('previous-week')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda-class-during')), findsOneWidget);
  });

  testWidgets('carga, error y reintento', (tester) async {
    final pending = Completer<List<ScheduleBlock>>();
    final repo = FakeScheduleRepository()..load = (_) => pending.future;
    await mount(tester, repo);
    expect(find.byKey(const ValueKey('agenda-loading')), findsOneWidget);
    pending.completeError(StateError('synthetic'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo cargar la agenda.'), findsOneWidget);

    repo.load = (_) async => [block('retry')];
    await tester.tap(find.byKey(const ValueKey('retry-agenda')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda-class-retry')), findsOneWidget);
  });

  testWidgets('no presenta respuesta tardía de otra semana', (tester) async {
    final pending = Completer<List<ScheduleBlock>>();
    final repo = FakeScheduleRepository()
      ..load = (date) => date.day == 16 ? pending.future : Future.value([]);
    await mount(tester, repo);
    await tester.tap(find.byKey(const ValueKey('next-week')));
    await tester.pumpAndSettle();
    pending.complete([block('old')]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda-class-old')), findsNothing);
  });
}
