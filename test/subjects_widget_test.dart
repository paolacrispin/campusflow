import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dabe_student_planner/data/in_memory_subject_repository.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/repositories/subject_repository.dart';
import 'package:dabe_student_planner/features/subjects/subjects_controller.dart';
import 'package:dabe_student_planner/features/subjects/subjects_screen.dart';

class FailingSubjects implements SubjectRepository {
  bool fail = true;
  @override
  Future<List<Subject>> getSubjects() async {
    if (fail) throw StateError('private failure');
    return [];
  }

  @override
  Future<Subject> createSubject(Subject subject) async => subject;
  @override
  Future<Subject> updateSubject(Subject subject) async => subject;
  @override
  Future<void> deleteSubject(String id) async {}
}

void main() {
  Future<SubjectsController> mount(
    WidgetTester tester,
    SubjectRepository repository,
  ) async {
    final controller = SubjectsController(repository);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SubjectsScreen(controller: controller, userId: 'user-a'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('carga, error seguro y reintento', (tester) async {
    final repo = FailingSubjects();
    await mount(tester, repo);
    expect(find.text('No se pudieron cargar las materias.'), findsOneWidget);
    expect(find.text('private failure'), findsNothing);
    repo.fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Aún no tienes materias.'), findsOneWidget);
  });

  testWidgets('crea, valida unicidad, edita y elimina con confirmación',
      (tester) async {
    final tasks = InMemoryTaskRepository('user-a');
    final repo = InMemorySubjectRepository('user-a', tasks);
    await mount(tester, repo);
    await tester.tap(find.text('Nueva materia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(find.text('Campo obligatorio.'), findsNWidgets(3));
    await tester.enterText(find.byType(TextFormField).at(0), 'MAT101');
    await tester.enterText(find.byType(TextFormField).at(1), 'A');
    await tester.enterText(find.byType(TextFormField).at(2), 'Matemática');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Matemática'), findsOneWidget);

    await tester.tap(find.text('Nueva materia'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'MAT101');
    await tester.enterText(find.byType(TextFormField).at(1), 'A');
    await tester.enterText(find.byType(TextFormField).at(2), 'Duplicada');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(
      find.text('Ya existe una materia con ese código y grupo.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(2), 'Matemática I');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Matemática I'), findsOneWidget);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect((await repo.getSubjects()), hasLength(1));
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar').last);
    await tester.pumpAndSettle();
    expect((await repo.getSubjects()), isEmpty);
  });

  testWidgets('impide eliminar materia con tarea o bloque vinculado',
      (tester) async {
    final tasks = InMemoryTaskRepository('user-a');
    final links = <String>{};
    final repo =
        InMemorySubjectRepository('user-a', tasks, scheduleSubjectIds: links);
    final subject = await repo.createSubject(
      Subject(
        id: '',
        userId: 'user-a',
        courseCode: 'FIS101',
        groupCode: 'B',
        name: 'Física',
      ),
    );
    await tasks.createTask(
      TaskItem(
        id: '',
        userId: 'user-a',
        subjectId: subject.id,
        title: 'Informe',
        dueAt: DateTime.utc(2026, 11, 30),
        estimatedMinutes: 30,
        remainingMinutes: 30,
      ),
    );
    await mount(tester, repo);
    Future<void> tryDelete() async {
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar').last);
      await tester.pumpAndSettle();
    }

    await tryDelete();
    expect(
      find.text('Esta materia tiene tareas o bloques de horario vinculados.'),
      findsOneWidget,
    );
    expect((await repo.getSubjects()), hasLength(1));
    await tasks.deleteTask((await tasks.getTasks()).single.id);
    links.add(subject.id);
    await tryDelete();
    expect((await repo.getSubjects()), hasLength(1));
  });
}
