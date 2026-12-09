import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dabe_student_planner/design_system/campus_theme.dart';
import 'package:dabe_student_planner/design_system/campus_components.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/models/task_patch.dart';
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/domain/models/task_failure.dart';
import 'package:dabe_student_planner/domain/repositories/subject_repository.dart';
import 'package:dabe_student_planner/data/in_memory_subject_repository.dart';
import 'package:dabe_student_planner/features/tasks/tasks_controller.dart';
import 'package:dabe_student_planner/features/tasks/tasks_screen.dart';

class FakeTasks extends InMemoryTaskRepository {
  factory FakeTasks() => FakeTasks._({}, {});

  FakeTasks._(this.rows, this.deleted) : super.shared('user-a', rows, deleted);

  final Map<(String, String), TaskItem> rows;
  final Set<(String, String)> deleted;
  final patches = <(int, TaskPatch)>[];
  final statusWrites = <(int, bool)>[];
  final deletes = <int>[];
  bool failLoad = false;
  bool failWrite = false;
  bool losePatchReceipt = false;
  Completer<void>? waitForPatch;
  int reads = 0;

  List<TaskItem> get items => [
        for (final entry in rows.entries)
          if (!deleted.contains(entry.key)) entry.value,
      ];

  void seed(TaskItem task) => rows[(task.userId, task.id)] = task;

  @override
  Future<List<TaskItem>> getTasks() async {
    reads++;
    if (failLoad) throw StateError('private failure');
    return super.getTasks();
  }

  @override
  Future<TaskItem> patchTask(String id, int revision, TaskPatch patch) async {
    patches.add((revision, patch));
    if (failWrite) throw StateError('private failure');
    await waitForPatch?.future;
    final saved = await super.patchTask(id, revision, patch);
    if (losePatchReceipt) throw StateError('private failure after commit');
    return saved;
  }

  @override
  Future<TaskItem> setTaskCompleted(String id, int revision, bool done) async {
    statusWrites.add((revision, done));
    if (failWrite) throw StateError('private failure');
    return super.setTaskCompleted(id, revision, done);
  }

  @override
  Future<void> softDeleteTask(String id, int revision) async {
    deletes.add(revision);
    return super.softDeleteTask(id, revision);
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
    bool Function()? isSessionCurrent,
  }) async {
    final controller =
        TasksController(repo, isSessionCurrent: isSessionCurrent);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: CampusTheme.light,
        home: Scaffold(
          body: TasksScreen(
            controller: controller,
            userId: 'user-a',
            isSessionCurrent: isSessionCurrent,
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
    final repo = FakeTasks()..seed(sample());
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
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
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

  testWidgets(
      'edita, completa y reabre con saldo cero y elimina con confirmación',
      (tester) async {
    final repo = FakeTasks()..seed(sample().copyWith(remainingMinutes: 0));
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
    expect(repo.patches.single.$2.toJson(), {'title': 'Informe final'});
    expect(repo.items.single.remainingMinutes, 0);
    await _tap(tester, find.byTooltip('Acciones de la tarea'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Completar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.isCompleted, isTrue);
    expect(repo.items.single.remainingMinutes, 0);
    await _tap(tester, find.byTooltip('Acciones de la tarea'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Reabrir'));
    await tester.pumpAndSettle();
    expect(repo.items.single.isCompleted, isFalse);
    expect(repo.items.single.remainingMinutes, 0);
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
    expect(repo.deletes, [4]);
    expect(repo.rows.values.single.revision, 5);
  });

  testWidgets(
      'un error de escritura conserva la tarea y oculta el detalle técnico',
      (tester) async {
    final repo = FakeTasks()
      ..seed(sample())
      ..failWrite = true;
    await mount(tester, repo);
    await _tap(tester, find.byTooltip('Acciones de la tarea'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Completar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.isCompleted, isFalse);
    expect(
      find.text(taskIssueMessage(TaskIssue.persistence)),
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
    repo.seed(sample().copyWith(subjectId: subject.id));
    repo.seed(
      sample().copyWith(id: 'done', title: 'Ejercicios', status: 'done'),
    );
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
    final repo = FakeTasks()..seed(sample());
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
      find.text(taskIssueMessage(TaskIssue.persistence)),
      findsOneWidget,
    );
    expect(repo.items.single.title, 'Informe');
    repo.failWrite = false;
    await _tap(tester, find.text('Revisar estado actual'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.items.single.title, 'Informe revisado');
  });

  Future<void> edit(WidgetTester tester) async {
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
    await _tap(tester, find.text('Editar'));
    await tester.pumpAndSettle();
  }

  Finder field(String key) => find.byKey(ValueKey(key));

  Future<void> save(WidgetTester tester) async {
    await _tap(tester, find.text('Guardar'));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'cambia solo materia, fecha, prioridad y divisibilidad; desvincula',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1050);
    addTearDown(tester.view.reset);
    final repo = FakeTasks()..seed(sample());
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
    await edit(tester);
    await _tap(tester, find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('MAT101 · A · Matemática').last);
    await tester.pumpAndSettle();
    await _tap(tester, find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('1 · Baja').last);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Se puede dividir'));
    await _tap(tester, find.textContaining('Entrega:'));
    await tester.pumpAndSettle();
    await tester.enterText(field('campus-local-date'), '02/11/2026');
    await tester.enterText(field('campus-local-time'), '16:00');
    await _tap(tester, find.text('Confirmar fecha y hora'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(repo.patches.single.$2.toJson(), {
      'subject_id': subject.id,
      'due_at': DateTime(2026, 11, 2, 16).toUtc().toIso8601String(),
      'priority': 1,
      'divisible': false,
    });
    expect(repo.items.single.remainingMinutes, 40);
    await edit(tester);
    await _tap(tester, find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Sin materia').last);
    await tester.pumpAndSettle();
    await save(tester);
    expect(repo.patches.last.$2.toJson(), {'subject_id': null});
    expect(repo.items.single.subjectId, isNull);
  });

  testWidgets(
      'el estimado conserva el saldo; reducirlo exige un ajuste explícito',
      (tester) async {
    final repo = FakeTasks()..seed(sample());
    await mount(tester, repo);
    await edit(tester);
    await tester.enterText(field('task-estimated'), '80');
    await tester.enterText(field('task-remaining'), '25');
    await tester.enterText(field('task-remaining'), '40');
    await save(tester);
    expect(repo.patches.single.$2.toJson(), {'estimated_minutes': 80});
    expect(repo.items.single.remainingMinutes, 40);

    await edit(tester);
    await tester.enterText(field('task-estimated'), '55');
    await save(tester);
    expect(repo.patches.last.$2.toJson(), {'estimated_minutes': 55});
    expect(repo.items.single.remainingMinutes, 40);

    await edit(tester);
    await tester.enterText(field('task-estimated'), '30');
    await save(tester);
    expect(
      find.text(taskIssueMessage(TaskIssue.remainingAdjustmentRequired)),
      findsOneWidget,
    );
    expect(repo.patches, hasLength(2));
    await tester.enterText(field('task-remaining'), '25');
    await save(tester);
    expect(repo.patches.last.$2.toJson(), {
      'estimated_minutes': 30,
      'remaining_minutes': 25,
    });
    expect(repo.items.single.remainingMinutes, 25);
  });

  testWidgets(
      'guardar sin cambios no envía un parche ni confirma una escritura',
      (tester) async {
    final repo = FakeTasks()..seed(sample());
    await mount(tester, repo);
    await edit(tester);
    await tester.enterText(field('task-remaining'), '35');
    await tester.enterText(field('task-remaining'), '040');
    await save(tester);
    expect(repo.patches, isEmpty);
    expect(find.text('Editar tarea'), findsNothing);
    expect(find.text('Tarea actualizada.'), findsNothing);
  });

  testWidgets(
      'conflicto recarga, conserva el borrador y exige una decisión nueva',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repo = FakeTasks()..seed(sample());
    await mount(tester, repo);
    await edit(tester);
    final title = field('task-title');
    await tester.enterText(title, 'Borrador de título');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    final estimated = tester.widget<TextFormField>(field('task-estimated'));
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is EditableText &&
            widget.controller == estimated.controller &&
            widget.focusNode.hasFocus,
      ),
      findsOneWidget,
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    repo.seed(
      sample()
          .copyWith(title: 'Título vigente', remainingMinutes: 30, revision: 2),
    );
    repo.failLoad = true;
    await save(tester);
    expect(repo.patches.single.$1, 1);
    expect(
      find.text(taskIssueMessage(TaskIssue.staleRevision)),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Guardar'))
          .onPressed,
      isNull,
    );
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(find.text('Borrador de título'), findsOneWidget);
    await _tap(tester, find.text('Revisar estado actual'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo recuperar'), findsOneWidget);
    repo.failLoad = false;
    await _tap(tester, find.text('Revisar estado actual'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Título actual: Título vigente'),
      findsOneWidget,
    );
    expect(find.text('Borrador de título'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(field('task-remaining')).controller!.text,
      '30',
    );
    expect(repo.patches, hasLength(1));
    await save(tester);
    expect(repo.patches.last.$1, 2);
    expect(repo.patches.last.$2.toJson(), {'title': 'Borrador de título'});
    expect(repo.items.single.remainingMinutes, 30);
    expect(tester.takeException(), isNull);
  });

  for (final action in ['Completar', 'Reabrir', 'Eliminar']) {
    testWidgets('conflicto al elegir $action exige volver a decidir',
        (tester) async {
      final task =
          sample().copyWith(status: action == 'Reabrir' ? 'done' : 'pending');
      final repo = FakeTasks()..seed(task);
      await mount(tester, repo);
      await _tap(tester, find.byTooltip('Acciones de la tarea'));
      await tester.pumpAndSettle();
      repo.seed(task.copyWith(remainingMinutes: 30, revision: 2));
      await _tap(tester, find.text(action));
      await tester.pumpAndSettle();
      if (action == 'Eliminar') {
        expect(repo.deletes, isEmpty);
        await _tap(tester, find.text('Eliminar'));
        await tester.pumpAndSettle();
      }
      expect(
        find.text(taskIssueMessage(TaskIssue.staleRevision)),
        findsOneWidget,
      );
      expect(repo.items.single.revision, 2);
      expect(repo.items.single.status, task.status);
      expect(repo.statusWrites.length + repo.deletes.length, 1);
      await _tap(tester, find.byTooltip('Acciones de la tarea'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text(action));
      await tester.pumpAndSettle();
      if (action == 'Eliminar') {
        expect(repo.deletes, [1]);
        await _tap(tester, find.text('Eliminar'));
        await tester.pumpAndSettle();
        expect(repo.deletes, [1, 2]);
        expect(repo.items, isEmpty);
      } else {
        expect(repo.statusWrites.last, (2, action == 'Completar'));
        expect(repo.items.single.remainingMinutes, 30);
      }
    });
  }

  testWidgets('un recibo perdido recarga sin confirmar ni repetir el parche',
      (tester) async {
    final repo = FakeTasks()
      ..seed(sample())
      ..losePatchReceipt = true;
    await mount(tester, repo);
    await edit(tester);
    await tester.enterText(field('task-title'), 'Informe guardado');
    await save(tester);
    expect(repo.items.single.title, 'Informe guardado');
    expect(find.text(taskIssueMessage(TaskIssue.persistence)), findsOneWidget);
    expect(find.text('Tarea actualizada.'), findsNothing);
    await _tap(tester, find.text('Revisar estado actual'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(repo.patches, hasLength(1));
  });

  testWidgets(
      'bloquea el envío doble y descarta respuestas tras cambiar de cuenta',
      (tester) async {
    var authenticated = true;
    final repo = FakeTasks()
      ..seed(sample())
      ..waitForPatch = Completer<void>();
    final controller =
        await mount(tester, repo, isSessionCurrent: () => authenticated);
    await edit(tester);
    await tester.enterText(field('task-title'), 'Borrador');
    await _tap(tester, find.text('Guardar'));
    await tester.pump();
    expect(repo.patches, hasLength(1));
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardando…'),
          )
          .onPressed,
      isNull,
    );
    authenticated = false;
    await tester.pumpWidget(const SizedBox());
    repo.waitForPatch!.complete();
    await tester.pumpAndSettle();
    expect(repo.reads, 1);
    expect(controller.tasks.single.title, 'Informe');
    expect(find.text('Tarea actualizada.'), findsNothing);
    expect(tester.takeException(), isNull);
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
      final repo = FakeTasks()..seed(sample());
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
