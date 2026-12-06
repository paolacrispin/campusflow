import 'dart:async';

import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_personal_block_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:dabe_student_planner/domain/models.dart'
    show ScheduleBlock, StudyPreferences;
import 'package:dabe_student_planner/domain/models/interaction_failure.dart';
import 'package:dabe_student_planner/domain/models/recommendation_interaction.dart';
import 'package:dabe_student_planner/domain/recommendation_service.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/study_progress_harness.dart';

class _Auth implements AuthRepository {
  AuthUser? user = const AuthUser('a');
  final changes = StreamController<AuthUser?>.broadcast();

  @override
  AuthUser? get currentUser => user;

  @override
  Stream<AuthUser?> get userChanges => changes.stream;

  void switchTo(String id) {
    user = AuthUser(id);
    changes.add(user);
  }

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<bool> signUp(String email, String password) async => false;

  @override
  Future<void> signOut() async {
    user = null;
    changes.add(null);
  }
}

class _Schedule implements ScheduleRepository {
  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async => [];

  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {}
}

Future<_Auth> mount(
  WidgetTester tester,
  StudyProgressFixture fixture,
  SessionSpy sessions, {
  StudyProgressFixture? anotherUser,
}) async {
  final auth = _Auth();
  addTearDown(auth.changes.close);
  StudyProgressFixture forUser(String user) =>
      user == 'a' ? fixture : anotherUser!;
  await tester.pumpWidget(
    StudentPlannerApp(
      repository: auth,
      clock: () => studyNow,
      taskRepositoryFactory: (user) => forUser(user).tasks,
      recommendationDecisionRepositoryFactory: (user) => forUser(user).data,
      studySessionRepositoryFactory: (user) =>
          user == 'a' ? sessions : anotherUser!.data,
      studyPreferencesRepositoryFactory: (_) =>
          InMemoryStudyPreferencesRepository(
        const StudyPreferences(startMinute: 8 * 60, endMinute: 12 * 60),
      ),
      recommendationServiceFactory: (_, tasks, preferences) =>
          RecommendationService(
        tasks: tasks,
        availability: AvailabilityService(
          preferences: preferences,
          classes: _Schedule(),
          personalBlocks: InMemoryPersonalBlockRepository(),
        ),
      ),
      scheduleBuilder: (_) => const Center(child: Text('Horario de prueba')),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Future<void> navigate(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _onTask(String id, Finder control) => find.descendant(
      of: find.byKey(ValueKey('task-card-$id')),
      matching: control,
    );

Future<void> tapVisible(WidgetTester tester, Finder control) async {
  await tester.ensureVisible(control);
  await tester.pump();
  await tester.tap(control);
  await tester.pump();
}

Future<void> openTask(WidgetTester tester, String id) async {
  await navigate(tester, 'Tareas');
  await tapVisible(tester, _onTask(id, find.text('Registrar avance')));
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String value) async {
  final input = find.byKey(const ValueKey('study-minutes'));
  await tester.ensureVisible(input);
  await tester.enterText(input, value);
  await tester.pump();
}

void main() {
  testWidgets('valida en móvil, registra desde Tareas y deja cero pendiente',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final task = studyTask();
    final fixture = StudyProgressFixture([task]);
    final sessions = SessionSpy(fixture.data);
    await mount(tester, fixture, sessions);
    await openTask(tester, task.id);
    expect(find.text('Minutos estimados: 45'), findsOneWidget);
    expect(find.text('Minutos pendientes: 30'), findsOneWidget);

    await enter(tester, '0');
    await tapVisible(tester, find.text('Guardar avance'));
    expect(
      find.text('Ingresa una cantidad entera mayor a cero.'),
      findsOneWidget,
    );
    await enter(tester, '31');
    await tapVisible(tester, find.text('Guardar avance'));
    expect(find.text('El máximo disponible es de 30 minutos.'), findsOneWidget);
    expect(sessions.requests, isEmpty);

    await enter(tester, '30');
    await tapVisible(tester, find.text('Guardar avance'));
    await tester.pumpAndSettle();
    expect(sessions.requests.single.recommendationDecisionId, isNull);
    expect(find.text('Avance registrado: 30 min.'), findsOneWidget);
    expect(find.text('Minutos pendientes: 0'), findsOneWidget);
    expect(
      find.textContaining('completar la tarea manualmente'),
      findsOneWidget,
    );
    await navigate(tester, 'Tareas');
    expect(find.text('Sin minutos pendientes'), findsOneWidget);
    expect(
      _onTask(task.id, find.textContaining('Completada', findRichText: true)),
      findsNothing,
    );
    await tapVisible(
      tester,
      _onTask(task.id, find.byTooltip('Acciones de la tarea')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Completar'), findsOneWidget);
    expect(find.text('Registrar avance'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Hoy registra solo después de aceptar y envía el ID confirmado',
      (tester) async {
    final task = studyTask();
    final fixture = StudyProgressFixture([task]);
    final sessions = SessionSpy(fixture.data);
    await mount(tester, fixture, sessions);
    expect(find.text('Registrar avance'), findsNothing);
    await tapVisible(
      tester,
      find.byKey(const ValueKey('reject-recommendation')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Recomendación rechazada'), findsOneWidget);
    expect(find.text('Registrar avance'), findsNothing);

    await tapVisible(
      tester,
      find.byKey(const ValueKey('accept-recommendation')),
    );
    await tester.pumpAndSettle();
    final choice = await fixture.data.findDecision(
      RecommendationIdentity(
        taskId: task.id,
        suggestedStartAt: studyNow,
        suggestedMinutes: 30,
      ),
    );
    expect(choice?.value, RecommendationDecisionValue.accepted);
    expect((await fixture.tasks.getTasks()).single.remainingMinutes, 30);

    await tapVisible(tester, find.text('Registrar avance'));
    await tester.pumpAndSettle();
    expect(find.text('Vinculado a la recomendación aceptada'), findsOneWidget);
    await enter(tester, '12');
    await tapVisible(tester, find.text('Guardar avance'));
    await tester.pumpAndSettle();
    expect(sessions.requests.single.recommendationDecisionId, choice!.id);
    expect(find.text('Minutos pendientes: 18'), findsOneWidget);
    await navigate(tester, 'Tareas');
    expect(find.textContaining('18 min restantes'), findsOneWidget);
    await navigate(tester, 'Hoy');
    expect(find.text('Minutos pendientes: 18'), findsOneWidget);
  });

  testWidgets('recupera el envío tras navegar y bloquea pulsaciones duplicadas',
      (tester) async {
    final task = studyTask();
    final fixture = StudyProgressFixture([task]);
    final gate = Completer<void>();
    var lose = true;
    final sessions = SessionSpy(
      fixture.store.forUser(
        'a',
        afterOperation: () async {
          if (!lose) return;
          lose = false;
          await gate.future;
          throw const InteractionFailure(InteractionIssue.persistence);
        },
      ),
    );
    await mount(tester, fixture, sessions);
    await openTask(tester, task.id);
    await enter(tester, '8');
    await tapVisible(tester, find.text('Guardar avance'));
    expect(find.text('Guardando avance…'), findsOneWidget);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    await tester.pump();
    expect(find.text('Guardando avance…'), findsOneWidget);
    expect(sessions.requests, hasLength(1));
    expect(find.textContaining('Avance registrado:'), findsNothing);
    await tapVisible(tester, find.text('Guardar avance'));
    expect(sessions.requests, hasLength(1));
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Hoy'),
      ),
    );
    await tester.pump();
    expect(find.text('Ver registro de estudio'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Ver registro de estudio'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Reintentar guardado'));
    await tester.pumpAndSettle();
    expect(sessions.requests.last, same(sessions.requests.first));
    expect(find.text('Avance registrado: 8 min.'), findsOneWidget);
    expect(find.text('Minutos pendientes: 22'), findsOneWidget);
    expect(await fixture.data.listSessions(task.id), hasLength(1));
  });

  testWidgets(
      'un cambio de usuario retira el registro y las respuestas tardías',
      (tester) async {
    final task = studyTask();
    final fixture = StudyProgressFixture([task]);
    final other = StudyProgressFixture(
      [
        studyTask(user: 'b', title: 'Tarea privada B', remaining: 20),
      ],
      user: 'b',
    );
    final gate = Completer<void>();
    final sessions = SessionSpy(
      fixture.store.forUser('a', afterOperation: () => gate.future),
    );
    final auth = await mount(
      tester,
      fixture,
      sessions,
      anotherUser: other,
    );
    await openTask(tester, task.id);
    await enter(tester, '8');
    await tapVisible(tester, find.text('Guardar avance'));
    expect(find.text('Guardando avance…'), findsOneWidget);
    auth.switchTo('b');
    await tester.pumpAndSettle();
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Tarea privada B'), findsOneWidget);
    expect(find.text('Minutos pendientes: 20'), findsOneWidget);
    expect(find.text(task.title), findsNothing);
    expect(find.text('Ver avance registrado'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'permite editar el intervalo con teclado a 320 px y texto al 200 %',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final task = studyTask();
    final fixture = StudyProgressFixture([task]);
    final sessions = SessionSpy(fixture.data);
    await mount(tester, fixture, sessions);
    await navigate(tester, 'Tareas');
    final record = _onTask(task.id, find.text('Registrar avance'));
    await tester.scrollUntilVisible(
      record,
      140,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('tasks-page-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapVisible(tester, record);
    await tester.pumpAndSettle();
    await enter(tester, '12');
    tester.view.viewInsets = const FakeViewPadding(bottom: 275);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Cambiar inicio'));
    await tester.pumpAndSettle();
    final date = find.byKey(const ValueKey('campus-local-date'));
    final time = find.byKey(const ValueKey('campus-local-time'));
    await tester.ensureVisible(date);
    await tester.enterText(date, '29/11/2026');
    await tester.ensureVisible(time);
    await tester.enterText(time, '23:55');
    await tester.pumpAndSettle();
    final confirm = find.text('Confirmar fecha y hora');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    expect(confirm.hitTestable(), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('Inicio: 29/11/2026'), findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Guardar avance'));
    await tester.pumpAndSettle();
    expect(
      sessions.requests.single.startedAt,
      DateTime(2026, 11, 29, 23, 55).toUtc(),
    );
    expect(sessions.requests.single.endedAt, studyNow.toUtc());
    expect(sessions.requests.single.minutesWorked, 12);
    expect(find.text('Minutos estimados: 45'), findsOneWidget);
    expect(find.text('Minutos pendientes: 18'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'conserva el borrador entre móvil y escritorio y envía una sola vez',
    (tester) async {
      const mobile = Size(390, 844);
      const desktop = Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = mobile;
      addTearDown(tester.view.reset);

      final task = studyTask();
      final fixture = StudyProgressFixture([task]);
      final sessions = SessionSpy(fixture.data);
      await mount(tester, fixture, sessions);
      await openTask(tester, task.id);
      await enter(tester, '12');

      Future<void> setEndpoint(String label, String date, String time) async {
        await tapVisible(tester, find.text(label));
        await tester.pumpAndSettle();
        final dateField = find.byKey(const ValueKey('campus-local-date'));
        final timeField = find.byKey(const ValueKey('campus-local-time'));
        await tester.ensureVisible(dateField);
        await tester.enterText(dateField, date);
        await tester.ensureVisible(timeField);
        await tester.enterText(timeField, time);
        await tester.pumpAndSettle();
        await tapVisible(tester, find.text('Confirmar fecha y hora'));
        await tester.pumpAndSettle();
      }

      await setEndpoint('Cambiar inicio', '03/12/2026', '23:55');
      await setEndpoint('Cambiar fin', '04/12/2026', '00:20');

      final minutes = find.descendant(
        of: find.byKey(const ValueKey('study-minutes')),
        matching: find.byType(EditableText),
      );
      final summary = find.text('Minutos estimados: 45');
      final start = find.text('Inicio: 03/12/2026 · 23:55');
      final end = find.text('Fin: 04/12/2026 · 00:20');

      void expectDraft() {
        expect(tester.widget<EditableText>(minutes).controller.text, '12');
        expect(start, findsOneWidget);
        expect(end, findsOneWidget);
        expect(sessions.requests, isEmpty);
      }

      expectDraft();
      expect(
        tester.getTopLeft(minutes).dy,
        greaterThan(tester.getTopLeft(summary).dy),
      );

      tester.view.physicalSize = desktop;
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(minutes).dx,
        greaterThan(tester.getTopLeft(summary).dx),
      );
      expectDraft();

      tester.view.physicalSize = mobile;
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(minutes).dy,
        greaterThan(tester.getTopLeft(summary).dy),
      );
      expectDraft();

      await tapVisible(tester, find.text('Guardar avance'));
      await tester.pumpAndSettle();
      expect(sessions.requests, hasLength(1));
      final request = sessions.requests.single;
      expect(request.minutesWorked, 12);
      expect(request.startedAt, DateTime(2026, 12, 3, 23, 55).toUtc());
      expect(request.endedAt, DateTime(2026, 12, 4, 0, 20).toUtc());
      expect(await fixture.data.listSessions(task.id), hasLength(1));
      expect(find.text('Avance registrado: 12 min.'), findsOneWidget);
      expect(tester.widget<EditableText>(minutes).controller.text, isEmpty);
      expect(start, findsNothing);
      expect(end, findsNothing);
    },
  );

  testWidgets('un guardado confirmado recupera el saldo solo con otra lectura',
      (tester) async {
    final task = studyTask();
    final fixture = StudyProgressFixture([task]);
    final sessions = SessionSpy(
      fixture.store.forUser(
        'a',
        afterOperation: () async {
          fixture.tasks.beforeRead =
              () async => throw StateError('lectura fallida');
        },
      ),
    );
    await mount(tester, fixture, sessions);
    await openTask(tester, task.id);
    await enter(tester, '12');
    await tapVisible(tester, find.text('Guardar avance'));
    await tester.pumpAndSettle();
    expect(find.text('Avance registrado: 12 min.'), findsOneWidget);
    expect(find.textContaining('Minutos pendientes:'), findsNothing);
    expect(find.text('Reintentar guardado'), findsNothing);
    fixture.tasks.beforeRead = null;
    await tapVisible(tester, find.text('Reintentar consulta'));
    await tester.pumpAndSettle();
    expect(sessions.requests, hasLength(1));
    expect(find.text('Minutos pendientes: 18'), findsOneWidget);
  });

  testWidgets('el cambio de cuenta cierra la edición y su calendario',
      (tester) async {
    final task = studyTask();
    final fixture = StudyProgressFixture([task]);
    final other = StudyProgressFixture([studyTask(user: 'b')], user: 'b');
    final auth = await mount(
      tester,
      fixture,
      SessionSpy(fixture.data),
      anotherUser: other,
    );
    await navigate(tester, 'Tareas');
    await tapVisible(
      tester,
      _onTask(task.id, find.byTooltip('Acciones de la tarea')),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-title')),
      'Borrador privado',
    );
    await tapVisible(tester, find.textContaining('Entrega:'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);

    auth.switchTo('b');
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(find.text('Borrador privado'), findsNothing);
    expect(find.text('Editar tarea'), findsNothing);
    expect((await fixture.tasks.getTasks()).single.title, task.title);
  });

  testWidgets('Tareas no ofrece registro para tareas completadas',
      (tester) async {
    final task = studyTask(completed: true);
    final fixture = StudyProgressFixture([task]);
    await mount(tester, fixture, SessionSpy(fixture.data));
    await navigate(tester, 'Tareas');
    await tapVisible(
      tester,
      _onTask(task.id, find.byTooltip('Acciones de la tarea')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Reabrir'), findsOneWidget);
    expect(find.text('Registrar avance'), findsNothing);
  });
}
