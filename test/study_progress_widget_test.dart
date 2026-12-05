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

Finder _taskMenu(String title) => find.descendant(
      of: find.widgetWithText(ListTile, title),
      matching: find.byType(PopupMenuButton<String>),
    );

Future<void> tapVisible(WidgetTester tester, Finder control) async {
  await tester.ensureVisible(control);
  await tester.pump();
  await tester.tap(control);
  await tester.pump();
}

Future<void> openTask(WidgetTester tester, String title) async {
  await navigate(tester, 'Tareas');
  await tapVisible(tester, _taskMenu(title));
  await tester.pumpAndSettle();
  await tapVisible(tester, find.text('Registrar avance'));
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
    await openTask(tester, task.title);
    expect(find.text('Minutos estimados: 45'), findsOneWidget);
    expect(find.text('Minutos pendientes: 30'), findsOneWidget);

    await enter(tester, '0');
    await tapVisible(tester, find.text('Registrar avance'));
    expect(
      find.text('Ingresa una cantidad entera mayor a cero.'),
      findsOneWidget,
    );
    await enter(tester, '31');
    await tapVisible(tester, find.text('Registrar avance'));
    expect(find.text('El máximo disponible es de 30 minutos.'), findsOneWidget);
    expect(sessions.requests, isEmpty);

    await enter(tester, '30');
    await tapVisible(tester, find.text('Registrar avance'));
    await tester.pumpAndSettle();
    expect(sessions.requests.single.recommendationDecisionId, isNull);
    expect(find.text('Avance registrado: 30 min.'), findsOneWidget);
    expect(find.text('Minutos pendientes: 0'), findsOneWidget);
    expect(
      find.textContaining('completar la tarea manualmente'),
      findsOneWidget,
    );
    await navigate(tester, 'Tareas');
    expect(find.textContaining('0 min restantes'), findsOneWidget);
    expect(find.textContaining('· Completada'), findsNothing);
    await tapVisible(tester, _taskMenu(task.title));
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
    await tapVisible(tester, find.text('Registrar avance'));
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
    await openTask(tester, task.title);
    await enter(tester, '8');
    await tapVisible(tester, find.text('Registrar avance'));
    expect(find.text('Guardando avance…'), findsOneWidget);
    expect(find.textContaining('Avance registrado:'), findsNothing);
    await tapVisible(tester, find.text('Registrar avance'));
    expect(sessions.requests, hasLength(1));
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Hoy'),
      ),
    );
    await tester.pump();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pump();
    expect(find.byType(NavigationRail), findsOneWidget);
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
    final auth = await mount(tester, fixture, sessions, anotherUser: other);
    await openTask(tester, task.title);
    await enter(tester, '8');
    await tapVisible(tester, find.text('Registrar avance'));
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

  testWidgets('Tareas no ofrece registro para tareas completadas',
      (tester) async {
    final task = studyTask(completed: true);
    final fixture = StudyProgressFixture([task]);
    await mount(tester, fixture, SessionSpy(fixture.data));
    await navigate(tester, 'Tareas');
    await tapVisible(tester, _taskMenu(task.title));
    await tester.pumpAndSettle();
    expect(find.text('Reabrir'), findsOneWidget);
    expect(find.text('Registrar avance'), findsNothing);
  });
}
