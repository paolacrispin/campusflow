import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/repositories/task_repository.dart';
import 'package:dabe_student_planner/domain/repositories/subject_repository.dart';
import 'package:dabe_student_planner/data/in_memory_subject_repository.dart';
import 'package:dabe_student_planner/features/tasks/tasks_controller.dart';
import 'package:dabe_student_planner/features/tasks/tasks_screen.dart';

class FakeTasks implements TaskRepository {
  final items = <TaskItem>[];
  bool failLoad = false;
  bool failWrite = false;
  @override
  Future<List<TaskItem>> getTasks() async {
    if (failLoad) throw StateError('private failure');
    return List.of(items);
  }

  @override
  Future<TaskItem> createTask(TaskItem task) async {
    if (failWrite) throw StateError('private failure');
    final saved = task.copyWith(id: 'new');
    items.add(saved);
    return saved;
  }

  @override
  Future<TaskItem> updateTask(TaskItem task) async {
    if (failWrite) throw StateError('private failure');
    items[items.indexWhere((item) => item.id == task.id)] = task;
    return task;
  }

  @override
  Future<void> toggleTaskCompleted(String id, bool completed) async {
    if (failWrite) throw StateError('private failure');
    final index = items.indexWhere((item) => item.id == id);
    items[index] =
        items[index].copyWith(status: completed ? 'done' : 'pending');
  }

  @override
  Future<void> deleteTask(String id) async {
    if (failWrite) throw StateError('private failure');
    items.removeWhere((item) => item.id == id);
  }
}

TaskItem sample() => TaskItem(
      id: 'one',
      userId: 'user-a',
      title: 'Informe',
      dueAt: DateTime.utc(2026, 11, 1, 12),
      priority: 3,
      estimatedMinutes: 60,
      remainingMinutes: 40,
    );

void main() {
  Future<TasksController> mount(
    WidgetTester tester,
    FakeTasks repo, {
    SubjectRepository? subjects,
  }) async {
    final controller = TasksController(repo);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TasksScreen(
            controller: controller,
            userId: 'user-a',
            subjectRepository: subjects,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('muestra lista vacía y error de carga con reintento',
      (tester) async {
    final repo = FakeTasks()..failLoad = true;
    await mount(tester, repo);
    expect(find.text('No se pudieron cargar las tareas.'), findsOneWidget);
    expect(find.text('private failure'), findsNothing);
    repo.failLoad = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Aún no tienes tareas.'), findsOneWidget);
  });

  testWidgets('una recarga fallida conserva la lista y muestra reintento',
      (tester) async {
    final repo = FakeTasks()..items.add(sample());
    final controller = await mount(tester, repo);
    repo.failLoad = true;
    await controller.load();
    await tester.pumpAndSettle();
    expect(find.text('Informe'), findsOneWidget);
    expect(find.text('No se pudieron cargar las tareas.'), findsOneWidget);
    repo.failLoad = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudieron cargar las tareas.'), findsNothing);
  });

  testWidgets('valida formulario y crea una tarea', (tester) async {
    final repo = FakeTasks();
    final subjects = InMemorySubjectRepository('user-a', repo);
    final subject = await subjects.createSubject(
      Subject(
        id: '',
        userId: 'user-a',
        courseCode: 'MAT101',
        groupCode: 'A',
        name: 'Matemática',
      ),
    );
    await mount(tester, repo, subjects: subjects);
    await tester.tap(find.text('Nueva tarea'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(find.text('Ingresa un título.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'Estudiar');
    await tester.enterText(find.byType(TextFormField).at(1), '30');
    await tester.enterText(find.byType(TextFormField).at(2), '45');
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(
      find.text('No puede superar los minutos estimados.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextFormField).at(2), '20');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MAT101 · A · Matemática').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Elegir fecha y hora límite'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.title, 'Estudiar');
    expect(repo.items.single.remainingMinutes, 20);
    expect(repo.items.single.subjectId, subject.id);
    expect(find.text('Estudiar'), findsOneWidget);
  });

  testWidgets('edita, completa, reabre y elimina con confirmación',
      (tester) async {
    final repo = FakeTasks()..items.add(sample());
    await mount(tester, repo);
    expect(find.text('Informe'), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Informe final');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.title, 'Informe final');
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Completar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.isCompleted, isTrue);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reabrir'));
    await tester.pumpAndSettle();
    expect(repo.items.single.isCompleted, isFalse);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(repo.items, hasLength(1));
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar').last);
    await tester.pumpAndSettle();
    expect(repo.items, isEmpty);
  });

  testWidgets(
      'un error de escritura conserva la tarea y oculta el detalle técnico',
      (tester) async {
    final repo = FakeTasks()
      ..items.add(sample())
      ..failWrite = true;
    await mount(tester, repo);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Completar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.isCompleted, isFalse);
    expect(
      find.text('No se pudo guardar el cambio. Intenta de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('private failure'), findsNothing);
  });
}
