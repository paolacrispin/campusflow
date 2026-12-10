import 'dart:async';
import 'package:dabe_student_planner/domain/models/task_patch.dart';

import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/design_system/campus_form_editor.dart';
import 'package:dabe_student_planner/design_system/campus_theme.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dabe_student_planner/data/in_memory_subject_repository.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/repositories/subject_repository.dart';
import 'package:dabe_student_planner/features/subjects/subjects_controller.dart';
import 'package:dabe_student_planner/features/subjects/subjects_screen.dart';

import 'widget_test.dart' show FakeAuth;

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

class CountingTasks extends InMemoryTaskRepository {
  CountingTasks(super.userId);

  int reads = 0;
  bool fail = false;
  Future<List<TaskItem>>? delayed;

  @override
  Future<List<TaskItem>> getTasks() {
    reads++;
    if (fail) throw StateError('private task failure');
    return delayed ?? super.getTasks();
  }
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Finder _card(Subject subject) =>
    find.byKey(ValueKey('subject-card-${subject.id}'));

Finder _count(Subject subject) =>
    find.byKey(ValueKey('subject-pending-${subject.id}'));

Finder _menu([Subject? subject]) => subject == null
    ? find.byWidgetPredicate((widget) => widget is PopupMenuButton)
    : find.descendant(
        of: _card(subject),
        matching: find.byWidgetPredicate((widget) => widget is PopupMenuButton),
      );

Future<Subject> _subject(
  InMemorySubjectRepository repository, {
  String name = 'Matemáticas II',
  String code = 'MAT205',
  String group = 'A',
  String? instructor,
}) =>
    repository.createSubject(
      Subject(
        id: '',
        userId: repository.userId,
        courseCode: code,
        groupCode: group,
        name: name,
        instructor: instructor,
      ),
    );

Future<TaskItem> _task(
  InMemoryTaskRepository repository,
  Subject? subject, {
  String status = 'pending',
  int remaining = 30,
}) =>
    repository.createTask(
      TaskItem(
        id: '',
        userId: repository.userId,
        subjectId: subject?.id,
        title: 'Práctica',
        dueAt: DateTime.utc(2020),
        estimatedMinutes: 30,
        remainingMinutes: remaining,
        status: status,
      ),
    );

void main() {
  Future<SubjectsController> mount(
    WidgetTester tester,
    SubjectRepository repository, {
    InMemoryTaskRepository? tasks,
    Size? size,
    double scale = 1,
  }) async {
    if (size != null) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
    }
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = SubjectsController(
      repository,
      tasks: tasks ?? InMemoryTaskRepository('user-a'),
      isSessionCurrent: () => true,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: CampusTheme.light,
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
    await mount(tester, repo, tasks: tasks);
    await _tap(tester, find.text('Nueva materia'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Guardar'));
    await tester.pump();
    expect(find.text('Campo obligatorio.'), findsNWidgets(3));
    await tester.enterText(find.byType(TextFormField).at(0), 'MAT101');
    await tester.enterText(find.byType(TextFormField).at(1), 'A');
    await tester.enterText(find.byType(TextFormField).at(2), 'Matemática');
    await _tap(tester, find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Matemática'), findsOneWidget);

    await tester.tap(find.text('Nueva materia'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'MAT101');
    await tester.enterText(find.byType(TextFormField).at(1), 'A');
    await tester.enterText(find.byType(TextFormField).at(2), 'Duplicada');
    await _tap(tester, find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(
      find.text('Ya existe una materia con ese código y grupo.'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Cancelar'));
    await tester.pumpAndSettle();

    await tester.tap(_menu());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(2), 'Matemática I');
    await _tap(tester, find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Matemática I'), findsOneWidget);

    await tester.tap(_menu());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect((await repo.getSubjects()), hasLength(1));
    await tester.tap(_menu());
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
    await mount(tester, repo, tasks: tasks);
    Future<void> tryDelete() async {
      await tester.tap(_menu());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar').last);
      await tester.pumpAndSettle();
    }

    await tryDelete();
    expect(
      find.textContaining(
        'Esta materia tiene tareas o bloques de horario vinculados.',
      ),
      findsOneWidget,
    );
    expect((await repo.getSubjects()), hasLength(1));
    final linked = (await tasks.getTasks()).single;
    final detached = await tasks.patchTask(
      linked.id,
      linked.revision,
      TaskPatch(clearSubject: true),
    );
    await tasks.softDeleteTask(detached.id, detached.revision);
    links.add(subject.id);
    await tryDelete();
    expect((await repo.getSubjects()), hasLength(1));
  });

  testWidgets('busca por nombre, código y grupo sin mezclar los conteos',
      (tester) async {
    final tasks = CountingTasks('user-a');
    final repo = InMemorySubjectRepository('user-a', tasks);
    final first = await _subject(
      repo,
      name: 'Álgebra aplicada',
      instructor: 'Equipo de prueba',
    );
    final second = await _subject(repo, name: 'Álgebra aplicada', group: 'B');
    final other = await _subject(repo, name: 'Física', code: 'FIS100');
    await _task(tasks, first);
    await _task(tasks, first, remaining: 0);
    await _task(tasks, first, status: 'done');
    await _task(tasks, second);
    await _task(tasks, null);
    await mount(tester, repo, tasks: tasks);

    expect(find.text('3 materias registradas'), findsOneWidget);
    expect(find.text('Docente: Equipo de prueba'), findsOneWidget);
    expect(tester.widget<Text>(_count(first)).data, '2 tareas pendientes');
    expect(tester.widget<Text>(_count(second)).data, '1 tarea pendiente');
    expect(tester.widget<Text>(_count(other)).data, '0 tareas pendientes');
    const key = ValueKey('search-subjects');
    final search = find.byKey(key);
    Object color(Subject subject) => tester
        .widget<DecoratedBox>(
          find.byKey(ValueKey('subject-color-${subject.id}')),
        )
        .decoration;
    final firstColor = color(first);

    await tester.enterText(search, '  ALGEBRA  ');
    await tester.pumpAndSettle();
    expect(_card(first), findsOneWidget);
    expect(_card(second), findsOneWidget);
    expect(_card(other), findsNothing);
    await tester.enterText(search, 'MAT205 grupo B');
    await tester.pumpAndSettle();
    expect(_card(first), findsNothing);
    expect(_card(second), findsOneWidget);
    expect(find.text('3 materias registradas'), findsOneWidget);
    await tester.enterText(search, 'SINCOINCIDENCIAS');
    await tester.pumpAndSettle();
    expect(find.text('No hay materias que coincidan.'), findsOneWidget);
    await _tap(tester, find.byTooltip('Limpiar búsqueda'));
    expect(_card(first), findsOneWidget);
    expect(color(first), firstColor);
    expect(tasks.reads, 1);
  });

  testWidgets('una lectura fallida de tareas conserva las tarjetas sin conteos',
      (tester) async {
    final tasks = CountingTasks('user-a')..fail = true;
    final repo = InMemorySubjectRepository('user-a', tasks);
    final subject = await _subject(repo);
    await _task(tasks, subject);
    await mount(tester, repo, tasks: tasks);
    expect(find.text('1 materia registrada'), findsOneWidget);
    expect(_card(subject), findsOneWidget);
    expect(_count(subject), findsNothing);
    expect(find.text('private task failure'), findsNothing);
    expect(
      find.text('No se pudieron cargar las tareas pendientes.'),
      findsOneWidget,
    );
    tasks.fail = false;
    await _tap(tester, find.text('Reintentar conteos'));
    expect(tester.widget<Text>(_count(subject)).data, '1 tarea pendiente');
    expect(tasks.reads, 2);
  });

  testWidgets('una relectura prevalece sobre conteos pendientes anteriores',
      (tester) async {
    final tasks = CountingTasks('user-a');
    final repo = InMemorySubjectRepository('user-a', tasks);
    final subject = await _subject(repo);
    final first = await _task(tasks, subject);
    final controller = await mount(tester, repo, tasks: tasks);
    final previous = Completer<List<TaskItem>>();
    tasks.delayed = previous.future;
    final loading = controller.load();
    await tester.pump();
    expect(_count(subject), findsNothing);
    expect(find.bySemanticsLabel('Cargando tareas pendientes'), findsOneWidget);

    tasks.delayed = null;
    await tasks.setTaskCompleted(first.id, first.revision, true);
    await controller.load();
    await tester.pumpAndSettle();
    previous.complete([first]);
    await loading;
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(_count(subject)).data, '0 tareas pendientes');
  });

  testWidgets('al volver desde Tareas se actualizan materias y conteos',
      (tester) async {
    final tasks = CountingTasks('user-a');
    final repo = InMemorySubjectRepository('user-a', tasks);
    final subject = await _subject(repo);
    final task = await _task(tasks, subject);
    final auth = FakeAuth(const AuthUser('user-a'));
    addTearDown(auth.changes.close);
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        taskRepositoryFactory: (_) => tasks,
        subjectRepositoryFactory: (_, __) => repo,
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Materias'));
    expect(tester.widget<Text>(_count(subject)).data, '1 tarea pendiente');
    await _tap(tester, find.text('Tareas'));
    await tasks.setTaskCompleted(task.id, task.revision, true);
    final added = await _subject(repo, name: 'Diseño', code: 'DIS110');
    await _tap(tester, find.text('Materias'));
    expect(find.text('2 materias registradas'), findsOneWidget);
    expect(_card(added), findsOneWidget);
    expect(tester.widget<Text>(_count(subject)).data, '0 tareas pendientes');
  });

  testWidgets(
      'el cambio de cuenta retira el editor y descarta lecturas tardías',
      (tester) async {
    final tasksA = CountingTasks('user-a');
    final repoA = InMemorySubjectRepository('user-a', tasksA);
    final subjectA = await _subject(repoA, name: 'Materia cuenta A');
    final taskA = await _task(tasksA, subjectA);
    final reading = Completer<List<TaskItem>>();
    tasksA.delayed = reading.future;
    final tasksB = CountingTasks('user-b');
    final repoB = InMemorySubjectRepository('user-b', tasksB);
    final subjectB = await _subject(repoB, name: 'Materia cuenta B');
    expect(subjectA.id, subjectB.id);
    final auth = FakeAuth(const AuthUser('user-a'));
    addTearDown(auth.changes.close);
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        taskRepositoryFactory: (id) => id == 'user-a' ? tasksA : tasksB,
        subjectRepositoryFactory: (id, _) => id == 'user-a' ? repoA : repoB,
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Materias'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(_menu(subjectA));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Editar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(SubjectFormDialog), findsOneWidget);

    auth.user = const AuthUser('user-b');
    auth.changes.add(auth.user);
    await tester.pumpAndSettle();
    expect(find.byType(SubjectFormDialog), findsNothing);
    await _tap(tester, find.text('Materias'));
    reading.complete([taskA]);
    await tester.pumpAndSettle();
    expect(find.text('Materia cuenta A'), findsNothing);
    expect(find.text('Materia cuenta B'), findsOneWidget);
    expect(tester.widget<Text>(_count(subjectB)).data, '0 tareas pendientes');
    expect(tester.takeException(), isNull);
  });

  testWidgets('registro y edición se desplazan con teclado y texto al 200 %',
      (tester) async {
    final tasks = InMemoryTaskRepository('user-a');
    final repo = InMemorySubjectRepository('user-a', tasks);
    await mount(
      tester,
      repo,
      tasks: tasks,
      size: const Size(320, 720),
      scale: 2,
    );
    addTearDown(tester.view.resetViewInsets);
    await _tap(tester, find.text('Nueva materia'));
    final save = find.byKey(const ValueKey('save-subject'));

    for (final editing in [false, true]) {
      if (editing) {
        final created = (await repo.getSubjects()).single;
        await _tap(tester, _menu(created));
        await _tap(tester, find.text('Editar'));
        final name = find.byKey(const ValueKey('subject-name'));
        expect(
          tester.widget<TextFormField>(name).controller!.text,
          'Física experimental',
        );
      }
      final modal = find.byType(SubjectFormDialog);
      final fields = find.descendant(
        of: modal,
        matching: find.byType(CampusFormField),
      );
      expect(fields, findsNWidgets(4));
      expect(
        tester.getTopLeft(fields.at(1)).dy -
            tester.getBottomLeft(fields.at(0)).dy,
        closeTo(16, 0.1),
      );
      for (final (key, value) in [
        ('subject-code', 'FIS202'),
        ('subject-group', 'C'),
        ('subject-name', editing ? 'Física avanzada' : 'Física experimental'),
      ]) {
        final field = find.byKey(ValueKey(key));
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
      }
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(save.hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(save).dy, lessThanOrEqualTo(420));
      await _tap(tester, save);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect((await repo.getSubjects()).single.name, 'Física avanzada');
  });

  for (final (size, scale, singleColumn) in [
    (const Size(320, 720), 1.0, true),
    (const Size(360, 740), 1.0, true),
    (const Size(390, 844), 1.0, true),
    (const Size(430, 932), 1.0, true),
    (const Size(768, 1024), 1.0, false),
    (const Size(1024, 768), 1.0, false),
    (const Size(1440, 900), 1.0, false),
    (const Size(844, 390), 1.0, false),
    (const Size(844, 390), 2.0, true),
    (const Size(1440, 900), 2.0, false),
  ]) {
    testWidgets('la lista se adapta a $size con escala $scale', (tester) async {
      final tasks = InMemoryTaskRepository('user-a');
      final repo = InMemorySubjectRepository('user-a', tasks);
      final first =
          await _subject(repo, name: 'Análisis de Sistemas Complejos');
      final second = await _subject(repo, name: 'Investigación', group: 'B');
      await mount(tester, repo, tasks: tasks, size: size, scale: scale);
      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('subjects-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(_card(second), 120, scrollable: scroll);
      final firstLeft = tester.getTopLeft(_card(first)).dx;
      final secondLeft = tester.getTopLeft(_card(second)).dx;
      if (singleColumn) {
        expect(firstLeft, secondLeft);
      } else {
        expect(secondLeft, greaterThan(firstLeft));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
