import 'dart:async';

import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_personal_block_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/data/in_memory_subject_repository.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/design_system/campus_theme.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:dabe_student_planner/domain/models.dart' as engine;
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/repositories/task_repository.dart';
import 'package:dabe_student_planner/features/recommendations/recommendations_screen.dart';
import 'package:dabe_student_planner/features/recommendations/today_dashboard_service.dart';
import 'package:dabe_student_planner/features/tasks/tasks_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/support/study_progress_fixture.dart';
import 'recommendations_widget_test.dart' show MemorySchedule, TestAuth;

final _now = DateTime(2026, 12, 4, 10);

TaskItem _task(
  String id,
  int days, {
  int priority = 2,
  int remaining = 45,
  String? subject,
  String status = 'pending',
}) =>
    TaskItem(
      id: id,
      userId: 'a',
      subjectId: subject,
      title: id,
      dueAt: _now.add(Duration(days: days)),
      priority: priority,
      estimatedMinutes: 150,
      remainingMinutes: remaining,
      status: status,
    );

class _TaskReads extends InMemoryTaskRepository {
  _TaskReads() : super('a');

  List<TaskItem> values = [];
  Future<List<TaskItem>>? response;
  int reads = 0;

  @override
  Future<List<TaskItem>> getTasks() async {
    reads++;
    if (response case final pending?) return pending;
    return values;
  }
}

class _ScheduleReads extends MemorySchedule {
  int reads = 0;
  bool fails = false;

  @override
  Future<List<engine.ScheduleBlock>> listForWeek(DateTime reference) async {
    reads++;
    if (fails) throw StateError('horario privado');
    return blocks;
  }
}

class _Subjects extends InMemorySubjectRepository {
  _Subjects(TaskRepository tasks) : super('a', tasks);

  int reads = 0;
  bool fails = false;

  @override
  Future<List<Subject>> getSubjects() {
    reads++;
    if (fails) throw StateError('materia privada');
    return super.getSubjects();
  }
}

class _Sources {
  _Sources({this.tasks, this.configure = true});

  final TaskRepository? tasks;
  final bool configure;
  final taskReads = _TaskReads();
  final schedule = _ScheduleReads()
    ..blocks.add(
      engine.ScheduleBlock(
        id: 'class',
        subjectCode: 'LAB',
        weekday: _now.weekday,
        startMinute: 11 * 60 + 35,
        endMinute: 11 * 60 + 45,
      ),
    );
  late final subjects = _Subjects(tasks ?? taskReads);
  late final service = TodayDashboardService(
    tasks: tasks ?? taskReads,
    subjects: subjects,
    availability: AvailabilityService(
      classes: schedule,
      personalBlocks: InMemoryPersonalBlockRepository(),
      preferences: InMemoryStudyPreferencesRepository(
        configure
            ? const engine.StudyPreferences(
                startMinute: 8 * 60,
                endMinute: 13 * 60,
              )
            : null,
      ),
    ),
  );

  Future<String> addSubject() async {
    final subject = await subjects.createSubject(
      Subject(
        id: '',
        userId: 'a',
        courseCode: 'LAB',
        groupCode: 'A',
        name: 'Laboratorio',
      ),
    );
    return subject.id;
  }
}

Widget _screen(
  _Sources sources, {
  DateTime Function()? clock,
}) =>
    MaterialApp(
      theme: CampusTheme.light,
      home: Scaffold(
        body: RecommendationsScreen(
          service: sources.service,
          clock: clock ?? () => _now,
          onOpenTasks: () {},
          onOpenAgenda: () {},
          onConfigurePreferences: () async {},
        ),
      ),
    );

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('resume datos reales y comparte lecturas por actualización',
      (tester) async {
    final sources = _Sources();
    final subject = await sources.addSubject();
    sources.taskReads.values = [
      _task('Cuarto vencimiento', 4),
      _task('Al día', 1, status: 'done'),
      _task('Vencida', -1),
      _task(
        'Preparar informe',
        1,
        priority: 3,
        remaining: 120,
        subject: subject,
      ),
      _task('Segundo vencimiento', 2, remaining: 0),
      _task('Tercer vencimiento Z', 3),
      _task('Tercer vencimiento B', 3),
    ];
    var now = _now;
    final page = _screen(sources, clock: () => now);
    await tester.pumpWidget(page);
    expect(find.text('Cargando…'), findsOneWidget);
    expect(find.text('Calculando…'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Viernes, 4 de diciembre'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('2 h 40 min'), findsOneWidget);
    expect(find.text('Laboratorio'), findsOneWidget);
    expect(find.text('Preparar informe'), findsOneWidget);
    expect(find.text('10:00–11:30 · 90 minutos'), findsOneWidget);
    expect(find.text('Minutos pendientes: 120'), findsOneWidget);
    expect(find.text('0 min pendientes'), findsOneWidget);
    expect(find.text('Al día'), findsNothing);
    expect(find.text('Vencida'), findsNothing);
    expect(find.text('Cuarto vencimiento'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Segundo vencimiento')).dy,
      lessThan(tester.getTopLeft(find.text('Tercer vencimiento B')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Tercer vencimiento B')).dy,
      lessThan(tester.getTopLeft(find.text('Tercer vencimiento Z')).dy),
    );
    expect(sources.taskReads.reads, 1);
    expect(sources.schedule.reads, 1);
    expect(sources.subjects.reads, 1);
    await tester.pumpWidget(page);
    expect(sources.taskReads.reads, 1);
    expect(sources.schedule.reads, 1);

    now = _now.add(const Duration(minutes: 10));
    sources.taskReads.values = [];
    await _tap(tester, find.text('Actualizar recomendación'));
    expect(find.text('0'), findsOneWidget);
    expect(find.text('2 h 30 min'), findsOneWidget);
    expect(
      find.textContaining('No hay tareas pendientes elegibles'),
      findsOneWidget,
    );
    expect(sources.taskReads.reads, 2);
    expect(sources.schedule.reads, 2);
    expect(sources.subjects.reads, 1);
  });

  testWidgets('distingue carga, tareas fallidas, disponibilidad fallida y cero',
      (tester) async {
    final sources = _Sources();
    final failed = Completer<List<TaskItem>>();
    sources.taskReads.response = failed.future;
    var now = _now;
    await tester.pumpWidget(_screen(sources, clock: () => now));
    expect(find.text('Cargando…'), findsOneWidget);
    failed.completeError(StateError('tareas privadas'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo cargar'), findsOneWidget);
    expect(find.text('2 h 40 min'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(find.textContaining('privad'), findsNothing);

    sources.taskReads.response = null;
    sources.taskReads.values = [_task('Vencimiento visible', 1)];
    sources.schedule.fails = true;
    await _tap(tester, find.text('Actualizar recomendación'));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('No se pudo calcular'), findsOneWidget);
    expect(find.text('Vencimiento visible'), findsOneWidget);
    expect(find.text('Tu próximo paso'), findsNothing);

    sources.schedule.fails = false;
    now = _now.add(const Duration(hours: 3));
    await _tap(tester, find.text('Actualizar recomendación'));
    expect(find.text('0 min'), findsOneWidget);
    expect(
      find.text('No hay espacios disponibles para estudiar hoy.'),
      findsOneWidget,
    );
  });

  testWidgets('conserva tareas sin preferencias y recomendación sin materias', (
    tester,
  ) async {
    final needsPreferences = _Sources(configure: false);
    needsPreferences.taskReads.values = [_task('Tarea con vencimiento', 1)];
    await tester.pumpWidget(_screen(needsPreferences));
    await tester.pumpAndSettle();
    expect(find.text('Configura tus preferencias'), findsOneWidget);
    expect(find.text('Tarea con vencimiento'), findsOneWidget);
    expect(needsPreferences.schedule.reads, 0);

    final withoutSubject = _Sources();
    withoutSubject.taskReads.values = [
      _task(
        'Informe sin nombre de materia',
        1,
        subject: await withoutSubject.addSubject(),
      ),
    ];
    withoutSubject.subjects.fails = true;
    await tester.pumpWidget(_screen(withoutSubject));
    await tester.pumpAndSettle();
    expect(find.text('Tu próximo paso'), findsOneWidget);
    expect(find.text('Informe sin nombre de materia'), findsOneWidget);
    expect(find.text('Laboratorio'), findsNothing);
    expect(find.textContaining('privada'), findsNothing);
  });

  testWidgets('descarta métricas y materias de una sesión anterior',
      (tester) async {
    final auth = TestAuth();
    addTearDown(auth.changes.close);
    final sourcesA = _Sources();
    final first = Completer<List<TaskItem>>();
    sourcesA.taskReads.response = first.future;
    final subject = await sourcesA.addSubject();
    final sourcesB = _Sources();
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        clock: () => _now,
        taskRepositoryFactory: (user) =>
            user == 'a' ? sourcesA.taskReads : sourcesB.taskReads,
        recommendationServiceFactory: (user, _, __) =>
            user == 'a' ? sourcesA.service : sourcesB.service,
        scheduleBuilder: (_) => const SizedBox(),
      ),
    );
    auth.user = const AuthUser('b');
    auth.changes.add(auth.user);
    await tester.pumpAndSettle();
    first.complete([_task('Tarea privada de A', 1, subject: subject)]);
    await tester.pumpAndSettle();
    expect(sourcesA.subjects.reads, 0);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('Tarea privada de A'), findsNothing);
    expect(find.text('Laboratorio'), findsNothing);
  });

  testWidgets(
      'mantiene decisión y valoración al registrar avance y abre Tareas',
      (tester) async {
    final auth = TestAuth();
    addTearDown(auth.changes.close);
    final fixture = [
      _task('Proyecto', 1, priority: 3, remaining: 120),
      _task('Lectura', 2),
    ];
    final store = InMemoryStudyInteractions(fixture).forUser('a');
    final tasks =
        FixtureStudyTasks(store, fixture.map((task) => task.id).toList());
    final sources = _Sources(tasks: tasks);
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        clock: () => _now,
        taskRepositoryFactory: (_) => tasks,
        subjectRepositoryFactory: (_, __) => sources.subjects,
        recommendationServiceFactory: (_, __, ___) => sources.service,
        recommendationDecisionRepositoryFactory: (_) => store,
        recommendationFeedbackRepositoryFactory: (_) => store,
        studySessionRepositoryFactory: (_) => store,
        scheduleBuilder: (_) => const SizedBox(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('¿Te pareció útil esta recomendación?'), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('accept-recommendation')));
    expect(find.text('Minutos pendientes: 120'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('useful-recommendation')));
    await _tap(tester, find.byKey(const ValueKey('reject-recommendation')));
    expect(find.text('Valoración guardada: útil'), findsOneWidget);
    expect(find.text('Registrar avance'), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('not-useful-recommendation')));
    expect(find.text('Recomendación rechazada'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('accept-recommendation')));
    await _tap(tester, find.text('Registrar avance'));
    final minutes = find.byType(TextFormField);
    await tester.ensureVisible(minutes);
    await tester.enterText(minutes, '15');
    await _tap(tester, find.text('Guardar avance'));
    expect(find.text('Avance registrado: 15 min.'), findsOneWidget);
    await tester.tap(find.text('Hoy').last);
    await tester.pumpAndSettle();
    expect(find.text('Minutos pendientes: 105'), findsOneWidget);
    expect(find.text('Recomendación aceptada'), findsOneWidget);
    expect(find.text('Valoración guardada: no fue útil'), findsOneWidget);
    await _tap(tester, find.text('Ver todas las tareas'));
    expect(find.text('Proyecto'), findsOneWidget);
    expect(find.textContaining('105 min restantes'), findsOneWidget);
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
    testWidgets('Hoy es navegable a ${width}×$height, escala $scale',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, height);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final auth = TestAuth();
      addTearDown(auth.changes.close);
      final fixture = [
        _task('Preparar la presentación del proyecto', 1, priority: 3),
        _task('Repasar lecturas para el examen', 2),
      ];
      final store = InMemoryStudyInteractions(fixture).forUser('a');
      final tasks =
          FixtureStudyTasks(store, fixture.map((task) => task.id).toList());
      final sources = _Sources(tasks: tasks);
      await tester.pumpWidget(
        StudentPlannerApp(
          repository: auth,
          clock: () => _now,
          taskRepositoryFactory: (_) => tasks,
          recommendationServiceFactory: (_, __, ___) => sources.service,
          recommendationDecisionRepositoryFactory: (_) => store,
          recommendationFeedbackRepositoryFactory: (_) => store,
          scheduleBuilder: (_) => const SizedBox(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('¡Hola!'), findsOneWidget);
      expect(find.text('Tu próximo paso'), findsOneWidget);
      expect(find.text('Repasar lecturas para el examen'), findsOneWidget);
      final feature = tester.getTopLeft(find.text('Tu próximo paso'));
      final upcoming = tester.getTopLeft(find.text('Próximas tareas'));
      if (width >= 1024 && scale == 1) {
        expect(upcoming.dx, greaterThan(feature.dx));
      } else {
        expect(upcoming.dy, greaterThan(feature.dy));
      }
      await _tap(tester, find.byKey(const ValueKey('accept-recommendation')));
      await _tap(tester, find.byKey(const ValueKey('useful-recommendation')));
      expect(find.text('Valoración guardada: útil'), findsOneWidget);
      final openTasks = find.text('Ver todas las tareas');
      await tester.ensureVisible(openTasks);
      await tester.pump();
      expect(openTasks.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, openTasks);
      expect(find.byType(TasksScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
