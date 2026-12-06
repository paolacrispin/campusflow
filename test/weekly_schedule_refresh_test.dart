import 'dart:async';
import 'dart:typed_data';

import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_manual_class_repository.dart';
import 'package:dabe_student_planner/data/in_memory_subject_repository.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/models/manual_class_block.dart';
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/features/schedule/pdf_selection.dart';
import 'package:dabe_student_planner/features/schedule/schedule_screen.dart';
import 'package:dabe_student_planner/features/schedule/upsa_pdf_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recommendations_widget_test.dart' show MemorySchedule;
import 'widget_test.dart' show FakeAuth;

const _userId = 'user-a';
const _newClass = ValueKey('new-manual-class');
const _subjectPicker = ValueKey('class-subject');

Future<void> _mount(
  WidgetTester tester,
  InMemorySubjectRepository subjects,
  InMemoryManualClassRepository manual, {
  Future<List<dynamic>> Function()? loadSavedBlocks,
  PickPdf? pickPdf,
  ParsePdf? parsePdf,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(960, 1000);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final auth = FakeAuth(const AuthUser(_userId));
  addTearDown(auth.changes.close);
  final schedule = MemorySchedule();
  await tester.pumpWidget(
    StudentPlannerApp(
      repository: auth,
      taskRepositoryFactory: (_) => subjects.tasks,
      subjectRepositoryFactory: (_, __) => subjects,
      agendaBuilder: (_) =>
          const Center(child: Text('Disponibilidad sintética')),
      scheduleBuilder: (_) => ScheduleScreen(
        repository: schedule,
        manualClassRepository: manual,
        subjectRepository: subjects,
        loadSavedBlocks: loadSavedBlocks,
        pickPdf: pickPdf ?? () async => null,
        parsePdf: parsePdf ?? (_) async => throw StateError('PDF inesperado'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _navigate(WidgetTester tester, String label) => _tap(
      tester,
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );

Future<void> _openWeek(WidgetTester tester) async {
  await _navigate(tester, 'Agenda');
  final week = find.widgetWithText(ChoiceChip, 'Horario semanal');
  if (!tester.widget<ChoiceChip>(week).selected) await _tap(tester, week);
}

void main() {
  testWidgets('Nueva clase permite seleccionar una materia creada al volver',
      (tester) async {
    final subjects =
        InMemorySubjectRepository(_userId, InMemoryTaskRepository(_userId));
    await _mount(tester, subjects, InMemoryManualClassRepository());
    await _openWeek(tester);
    final newClass = find.byKey(_newClass);
    expect(tester.widget<FilledButton>(newClass).onPressed, isNull);

    await _navigate(tester, 'Materias');
    await _tap(tester, find.text('Nueva materia'));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'MAT101');
    await tester.enterText(fields.at(1), 'A');
    await tester.enterText(fields.at(2), 'Cálculo sintético');
    await _tap(tester, find.text('Guardar'));
    final created = (await subjects.getSubjects()).single;

    await _openWeek(tester);
    expect(tester.widget<FilledButton>(newClass).onPressed, isNotNull);
    await _tap(tester, newClass);
    await _tap(tester, find.byKey(_subjectPicker));
    await _tap(tester, find.text('MAT101 · A · Cálculo sintético').last);
    final picker =
        tester.state<FormFieldState<String>>(find.byKey(_subjectPicker));
    expect(picker.value, created.id);
  });

  testWidgets('actualiza nombres y horario persistido conservando el borrador',
      (tester) async {
    final subjects =
        InMemorySubjectRepository(_userId, InMemoryTaskRepository(_userId));
    final original = await subjects.createSubject(
      Subject(
        id: '',
        userId: _userId,
        courseCode: 'MAT101',
        groupCode: 'A',
        name: 'Cálculo original',
      ),
    );
    final manual = InMemoryManualClassRepository();
    await manual.createManualClass(
      ManualClassBlock(
        subjectId: original.id,
        weekday: 1,
        startMinute: 480,
        endMinute: 570,
        validFrom: DateTime(2026, 8, 1),
        validUntil: DateTime(2026, 12, 31),
      ),
    );
    var savedReads = 0;
    var parseCalls = 0;
    var importedRoom = 'A-1';
    final pdf = Uint8List.fromList('%PDF-synthetic'.codeUnits);
    await _mount(
      tester,
      subjects,
      manual,
      loadSavedBlocks: () async {
        savedReads++;
        final stored = (await subjects.getSubjects()).single;
        return [
          {
            'source': 'pdf_upsa',
            'weekday': 2,
            'start_minute': 600,
            'end_minute': 660,
            'room': importedRoom,
            'subjects': {'name': stored.name},
          },
        ];
      },
      pickPdf: () async => PdfSelection(
        name: 'borrador-sintetico.pdf',
        size: pdf.length,
        readBytes: () async => pdf,
      ),
      parsePdf: (_) async {
        parseCalls++;
        return UpsaScheduleResult(
          subjects: [
            ParsedSubject(
              courseCode: 'FIS101',
              groupCode: 'A',
              name: 'Borrador sintético',
            ),
          ],
          blocks: [
            ParsedBlock(
              courseCode: 'FIS101',
              groupCode: 'A',
              weekday: 3,
              startMinute: 480,
              endMinute: 540,
              room: 'B-1',
            ),
          ],
          issues: [],
        );
      },
    );

    await _openWeek(tester);
    await _tap(tester, find.byKey(const ValueKey('pick-pdf')));
    expect(find.text('MAT101 · A · Cálculo original'), findsOneWidget);
    expect(find.text('Cálculo original'), findsOneWidget);
    expect(find.textContaining('Aula A-1'), findsOneWidget);
    expect(savedReads, 1);

    await _navigate(tester, 'Materias');
    await _tap(tester, find.byTooltip('Acciones de Cálculo original, grupo A'));
    await _tap(tester, find.text('Editar'));
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'Cálculo actualizado',
    );
    await _tap(tester, find.text('Guardar'));
    importedRoom = 'A-2';

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('MAT101 · A · Cálculo actualizado'), findsOneWidget);
    expect(find.text('Cálculo actualizado'), findsOneWidget);
    expect(find.textContaining('Aula A-2'), findsOneWidget);
    expect(find.textContaining('Cálculo original'), findsNothing);
    expect(savedReads, 2);

    expect(parseCalls, 1);
    await _tap(tester, find.byKey(const ValueKey('review-pdf')));
    final draftName = tester.state<FormFieldState<String>>(
      find.byKey(const ValueKey('subject-name-0')),
    );
    expect(draftName.value, 'Borrador sintético');
  });

  testWidgets('descarta datos guardados de una consulta anterior',
      (tester) async {
    final subjects = InMemorySubjectRepository(
      _userId,
      InMemoryTaskRepository(_userId),
    );
    final delayed = Completer<List<dynamic>>();
    var reads = 0;
    List<Map<String, dynamic>> blocks(String name) => [
          {
            'source': 'pdf_upsa',
            'weekday': 2,
            'start_minute': 600,
            'end_minute': 660,
            'subjects': {'name': name},
          },
        ];
    await _mount(
      tester,
      subjects,
      InMemoryManualClassRepository(),
      loadSavedBlocks: () async => switch (++reads) {
        1 => blocks('Horario inicial'),
        2 => await delayed.future,
        _ => blocks('Horario vigente'),
      },
    );
    await _openWeek(tester);
    expect(find.text('Horario inicial'), findsOneWidget);

    await _navigate(tester, 'Hoy');
    await _openWeek(tester);
    expect(reads, 2);
    await _navigate(tester, 'Hoy');
    await _openWeek(tester);

    expect(reads, 3);
    expect(find.text('Horario vigente'), findsOneWidget);
    delayed.complete(blocks('Horario desactualizado'));
    await tester.pumpAndSettle();
    expect(find.text('Horario vigente'), findsOneWidget);
    expect(find.text('Horario desactualizado'), findsNothing);

    tester.view.physicalSize = const Size(1440, 1000);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Horario vigente'), findsOneWidget);
    expect(reads, 3);
  });
}
