import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dabe_student_planner/design_system/campus_theme.dart';
import 'package:dabe_student_planner/design_system/campus_components.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/models/task_patch.dart';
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
  int reads = 0;
  @override
  Future<List<TaskItem>> getTasks() async {
    reads++;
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

  // Operaciones con revisión (#59): la UI aún no las usa.
  @override
  Future<TaskItem> patchTask(String id, int revision, TaskPatch patch) =>
      throw UnimplementedError();

  @override
  Future<TaskItem> setTaskCompleted(String id, int revision, bool done) =>
      throw UnimplementedError();

  @override
  Future<void> softDeleteTask(String id, int revision) =>
      throw UnimplementedError();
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

Future<void> _tap(WidgetTester tester, Finder control) async {
  await tester.ensureVisible(control);
  await tester.pump();
  await tester.tap(control);
}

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
        theme: CampusTheme.light,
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
    await _tap(tester, find.text('Reintentar'));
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
    await _tap(tester, find.text('Reintentar'));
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
    await _tap(tester, find.text('Nueva tarea'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Guardar'));
    await tester.pump();
    expect(find.text('Ingresa un título.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('task-title')),
      'Estudiar',
    );
    await tester.enterText(find.byKey(const ValueKey('task-estimated')), '30');
    await tester.enterText(find.byKey(const ValueKey('task-remaining')), '45');
    await _tap(tester, find.text('Guardar'));
    await tester.pump();
    expect(
      find.text('No puede superar los minutos estimados.'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const ValueKey('task-remaining')), '20');
    await _tap(tester, find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('MAT101 · A · Matemática').last);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Elegir fecha y hora límite'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('OK').last);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('OK').last);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.title, 'Estudiar');
    expect(repo.items.single.remainingMinutes, 20);
    expect(repo.items.single.dueAt.isUtc, isTrue);
    expect(repo.items.single.subjectId, subject.id);
    expect(find.text('Estudiar'), findsOneWidget);
  });

  testWidgets('edita, completa, reabre y elimina con confirmación',
      (tester) async {
    final repo = FakeTasks()..items.add(sample());
    await mount(tester, repo);
    expect(find.text('Informe'), findsOneWidget);
    await _tap(tester, find.byTooltip('Acciones de la tarea'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Informe final');
    await _tap(tester, find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.title, 'Informe final');
    await _tap(tester, find.byTooltip('Acciones de la tarea'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Completar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.isCompleted, isTrue);
    await _tap(tester, find.byTooltip('Acciones de la tarea'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Reabrir'));
    await tester.pumpAndSettle();
    expect(repo.items.single.isCompleted, isFalse);
    await _tap(tester, find.byTooltip('Acciones de la tarea'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Eliminar'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(repo.items, hasLength(1));
    await _tap(tester, find.byTooltip('Acciones de la tarea'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Eliminar'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Eliminar').last);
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
    await _tap(tester, find.byTooltip('Acciones de la tarea'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Completar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.isCompleted, isFalse);
    expect(
      find.text('No se pudo guardar el cambio. Intenta de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('private failure'), findsNothing);
  });

  testWidgets('busca por título o materia y filtra sin recargar los totales',
      (tester) async {
    final repo = FakeTasks();
    final subjects = InMemorySubjectRepository('user-a', repo);
    final subject = await subjects.createSubject(
      Subject(
        id: '',
        userId: 'user-a',
        courseCode: 'MAT101',
        groupCode: 'A',
        name: 'Álgebra aplicada',
      ),
    );
    repo.items.addAll([
      sample().copyWith(subjectId: subject.id),
      sample().copyWith(id: 'done', title: 'Ejercicios', status: 'done'),
    ]);
    await mount(tester, repo, subjects: subjects);
    expect(
      find.textContaining('1 pendiente', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('1 completada', findRichText: true),
      findsOneWidget,
    );
    final bar = tester.widget<CampusProgress>(
      find.descendant(
        of: find.byKey(const ValueKey('task-card-one')),
        matching: find.byType(CampusProgress),
      ),
    );
    expect(bar.value, closeTo(1 / 3, 0.001));
    expect(bar.valueLabel, '20 de 60 min');
    expect(find.text('60 min estimados'), findsWidgets);

    final search =
        find.widgetWithText(TextField, 'Buscar por título o materia');
    await tester.enterText(search, 'algebra');
    await tester.pumpAndSettle();
    expect(find.text('Informe'), findsOneWidget);
    expect(find.text('Ejercicios'), findsNothing);
    await _tap(tester, find.text('Completadas'));
    await tester.pumpAndSettle();
    expect(find.text('Informe'), findsNothing);
    expect(find.textContaining('No hay tareas que coincidan'), findsOneWidget);
    await _tap(tester, find.byTooltip('Limpiar búsqueda'));
    await tester.pumpAndSettle();
    expect(find.text('Ejercicios'), findsOneWidget);
    await _tap(tester, find.text('Pendientes'));
    await tester.enterText(search, 'INFORME');
    await tester.pumpAndSettle();
    expect(find.text('Informe'), findsOneWidget);
    expect(find.text('Ejercicios'), findsNothing);
    expect(
      find.textContaining('1 completada', findRichText: true),
      findsOneWidget,
    );
    expect(repo.reads, 1);
  });

  testWidgets(
      'una edición fallida mantiene el formulario y permite corregir y guardar',
      (tester) async {
    final repo = FakeTasks()..items.add(sample());
    await mount(tester, repo);
    await _tap(tester, find.byTooltip('Acciones de la tarea'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-title')),
      'Informe revisado',
    );
    repo.failWrite = true;
    await _tap(tester, find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Informe revisado'), findsOneWidget);
    expect(
      find.text('No se pudo guardar la tarea. Intenta de nuevo.'),
      findsOneWidget,
    );
    expect(repo.items.single.title, 'Informe');
    repo.failWrite = false;
    await _tap(tester, find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.title, 'Informe revisado');
  });

  for (final (width, height, scale) in [
    (320.0, 720.0, 1.0),
    (360.0, 740.0, 1.0),
    (390.0, 844.0, 1.0),
    (430.0, 932.0, 1.0),
    (768.0, 1024.0, 1.0),
    (1024.0, 768.0, 1.0),
    (1440.0, 900.0, 1.0),
    (844.0, 390.0, 1.0),
    (320.0, 720.0, 2.0),
    (844.0, 390.0, 2.0),
    (1440.0, 900.0, 2.0),
  ]) {
    testWidgets(
        'Tareas y formulario son desplazables a ${width}×$height, escala $scale',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, height);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repo = FakeTasks()..items.add(sample());
      await mount(tester, repo);
      expect(find.text('Mis tareas'), findsOneWidget);

      await _tap(tester, find.text('Nueva tarea'));
      await tester.pumpAndSettle();
      final title = find.byKey(const ValueKey('task-title'));
      await tester.enterText(title, 'Borrador');
      tester.view.viewInsets =
          FakeViewPadding(bottom: height < 500 ? 160 : 265);
      await tester.pumpAndSettle();
      final save = find.text('Guardar');
      await tester.ensureVisible(save);
      await tester.pump();
      expect(save.hitTestable(), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(repo.items, hasLength(1));

      final menu = find.byTooltip('Acciones de la tarea');
      await tester.scrollUntilVisible(
        menu,
        140,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('tasks-page-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await _tap(tester, menu);
      await tester.pumpAndSettle();
      expect(find.text('Editar').hitTestable(), findsOneWidget);
      expect(find.text('Completar').hitTestable(), findsOneWidget);
      expect(find.text('Eliminar').hitTestable(), findsOneWidget);
      await _tap(tester, find.text('Eliminar'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(repo.items, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }
}
