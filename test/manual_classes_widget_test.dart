import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/repositories/manual_class_repository.dart';
import 'package:dabe_student_planner/domain/repositories/subject_repository.dart';
import 'package:dabe_student_planner/features/schedule/manual_classes_section.dart';
import 'package:dabe_student_planner/features/schedule/schedule_screen.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:dabe_student_planner/domain/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ManualRepo implements ManualClassRepository {
  final classes = <ManualClassBlock>[];
  bool failLoad = false;
  bool failWrite = false;

  @override
  Future<List<ManualClassBlock>> getManualClasses() async {
    if (failLoad) throw StateError('private load detail');
    return List.of(classes);
  }

  @override
  Future<ManualClassBlock> createManualClass(ManualClassBlock block) async {
    if (failWrite) throw StateError('private write detail');
    final created = block.copyWith(id: 'new');
    classes.add(created);
    return created;
  }

  @override
  Future<ManualClassBlock> updateManualClass(ManualClassBlock block) async {
    if (failWrite) throw StateError('private write detail');
    classes[classes.indexWhere((item) => item.id == block.id)] = block;
    return block;
  }

  @override
  Future<void> deleteManualClass(String id) async {
    if (failWrite) throw StateError('private write detail');
    classes.removeWhere((item) => item.id == id);
  }
}

class _Subjects implements SubjectRepository {
  bool failLoad = false;
  final items = <Subject>[
    Subject(
      id: 'subject-1',
      userId: 'user-1',
      courseCode: 'MAT101',
      groupCode: 'A',
      name: 'Matemática',
    ),
  ];

  @override
  Future<List<Subject>> getSubjects() async {
    if (failLoad) throw StateError('private subject detail');
    return List.of(items);
  }

  @override
  Future<Subject> createSubject(Subject subject) async =>
      throw UnimplementedError();
  @override
  Future<Subject> updateSubject(Subject subject) async =>
      throw UnimplementedError();
  @override
  Future<void> deleteSubject(String id) async => throw UnimplementedError();
}

class _ScheduleRepo implements ScheduleRepository {
  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {}

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async => [];
}

ManualClassBlock _sample() => ManualClassBlock(
      id: 'existing',
      subjectId: 'subject-1',
      weekday: 1,
      startMinute: 480,
      endMinute: 570,
      validFrom: DateTime(2026, 8, 1),
      validUntil: DateTime(2026, 12, 1),
      room: 'A-1',
    );

Future<void> _mount(
  WidgetTester tester,
  _ManualRepo repo,
  _Subjects subjects,
) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ManualClassesSection(
            repository: repo,
            subjectRepository: subjects,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _chooseDate(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Horario muestra la clase manual una sola vez junto a las importadas',
    (tester) async {
      final repo = _ManualRepo()..classes.add(_sample());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScheduleScreen(
              repository: _ScheduleRepo(),
              manualClassRepository: repo,
              subjectRepository: _Subjects(),
              loadSavedBlocks: () async => [
                {
                  'source': 'manual',
                  'weekday': 1,
                  'start_minute': 480,
                  'end_minute': 570,
                  'subjects': {'name': 'Matemática'},
                },
                {
                  'source': 'pdf_upsa',
                  'weekday': 2,
                  'start_minute': 600,
                  'end_minute': 660,
                  'subjects': {'name': 'Física'},
                },
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('MAT101 · A · Matemática'), findsOneWidget);
      expect(find.text('Física'), findsOneWidget);
      expect(find.text('Matemática'), findsNothing);
    },
  );

  testWidgets('carga fallida ofrece reintento sin mostrar detalles privados',
      (tester) async {
    final repo = _ManualRepo()..failLoad = true;
    await _mount(tester, repo, _Subjects());
    expect(
      find.text('No se pudieron cargar las clases y materias.'),
      findsOneWidget,
    );
    expect(find.text('private load detail'), findsNothing);
    repo.failLoad = false;
    await tester.tap(find.text('Reintentar clases'));
    await tester.pumpAndSettle();
    expect(find.text('Aún no tienes clases manuales.'), findsOneWidget);
  });

  testWidgets('valida campos, crea clase y muestra su vigencia',
      (tester) async {
    final repo = _ManualRepo();
    await _mount(tester, repo, _Subjects());
    await tester.tap(find.byKey(const ValueKey('new-manual-class')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-manual-class')));
    await tester.pumpAndSettle();
    expect(find.text('Selecciona una materia.'), findsOneWidget);
    expect(find.text('Selecciona la fecha de inicio.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('class-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MAT101 · A · Matemática').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('class-day')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lunes').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('class-start')), '10:00');
    await tester.enterText(find.byKey(const ValueKey('class-end')), '09:00');
    await tester.tap(find.byKey(const ValueKey('save-manual-class')));
    await tester.pumpAndSettle();
    expect(find.text('El fin debe ser posterior al inicio.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('class-end')), '11:00');
    await tester.enterText(find.byKey(const ValueKey('class-room')), ' B-2 ');
    await _chooseDate(tester, 'class-from');
    await _chooseDate(tester, 'class-until');
    await tester.tap(find.byKey(const ValueKey('save-manual-class')));
    await tester.pumpAndSettle();
    expect(repo.classes, hasLength(1));
    expect(repo.classes.single.room, 'B-2');
    expect(repo.classes.single.startMinute, 600);
    expect(find.byKey(const ValueKey('manual-class-new')), findsOneWidget);
  });

  testWidgets('edita, cancela borrado y confirma borrado', (tester) async {
    final repo = _ManualRepo()..classes.add(_sample());
    await _mount(tester, repo, _Subjects());
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar clase'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('class-room')), 'C-3');
    await tester.tap(find.byKey(const ValueKey('save-manual-class')));
    await tester.pumpAndSettle();
    expect(repo.classes.single.room, 'C-3');
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar clase'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(repo.classes, hasLength(1));
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar clase'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(repo.classes, isEmpty);
  });

  testWidgets('error de escritura conserva datos y oculta detalle técnico',
      (tester) async {
    final repo = _ManualRepo()
      ..classes.add(_sample())
      ..failWrite = true;
    await _mount(tester, repo, _Subjects());
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar clase'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-manual-class')));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo completar la operación. Inténtalo de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('private write detail'), findsNothing);
    expect(repo.classes.single.room, 'A-1');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar clase'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(repo.classes, hasLength(1));
    expect(find.text('private write detail'), findsNothing);
  });
}
