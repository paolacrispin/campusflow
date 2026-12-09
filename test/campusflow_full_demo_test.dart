import 'package:dabe_student_planner/domain/models/interaction_failure.dart';
import 'package:dabe_student_planner/domain/models/recommendation_interaction.dart';
import 'package:dabe_student_planner/domain/models/study_session.dart';
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/models/task_failure.dart';
import 'package:dabe_student_planner/domain/models/task_patch.dart';
import 'package:dabe_student_planner/domain/recommendation_service.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/campusflow_full_demo.dart';
import '../tool/support/full_demo_fixture.dart';

Finder field(String key) => find.byKey(ValueKey(key));

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> fill(WidgetTester tester, Finder target, String value) async {
  await tester.ensureVisible(target);
  await tester.enterText(target, value);
  await tester.pumpAndSettle();
}

Future<void> signIn(
  WidgetTester tester, [
  String email = FullDemoFixture.firstEmail,
]) async {
  await fill(tester, find.byType(TextFormField).at(0), email);
  await fill(
    tester,
    find.byType(TextFormField).at(1),
    FullDemoFixture.password,
  );
  await tap(tester, find.text('Ingresar'));
}

Future<void> go(WidgetTester tester, String destination) async {
  final bar = find.byType(NavigationBar);
  final navigation = bar.evaluate().isEmpty ? find.byType(NavigationRail) : bar;
  await tap(
    tester,
    find.descendant(of: navigation, matching: find.text(destination)),
  );
}

Future<void> mount(
  WidgetTester tester,
  FullDemoFixture fixture, {
  Size size = const Size(390, 844),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  addTearDown(fixture.auth.dispose);
  await tester.pumpWidget(CampusFlowFullDemo(fixture: fixture));
  await tester.pumpAndSettle();
}

Future<void> addToAgenda(WidgetTester tester, String action) async {
  await tap(tester, find.text('Añadir'));
  await tap(tester, find.widgetWithText(MenuItemButton, action));
}

Future<int> minutes(DemoAccount account) async {
  final now = account.agenda.now;
  final result =
      await account.agenda.availability.freeSlotsForDay(day: now, now: now);
  return (result as AvailabilityReady)
      .slots
      .fold<int>(0, (total, slot) => total + slot.minutes);
}

void main() {
  testWidgets('A · accede, corrige el PDF y lo consulta en Materias y Agenda',
      (tester) async {
    final fixture = await FullDemoFixture.create();
    await mount(tester, fixture);
    await signIn(tester);
    await go(tester, 'Agenda');
    await addToAgenda(tester, 'Importar horario UPSA');
    await tap(tester, field('pick-pdf'));
    await tap(tester, field('review-pdf'));
    final name = find.byWidgetPredicate(
      (widget) =>
          widget is TextFormField &&
          widget.key.toString().contains('subject-name-'),
    );
    await fill(tester, name, 'Proyecto revisado en demo');
    tester.view.physicalSize = const Size(1024, 768);
    await tester.pumpAndSettle();
    expect(find.text('Proyecto revisado en demo'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tap(tester, field('confirm-button'));
    await tap(tester, find.text('Sí, importar'));
    for (final date in ['04/12/2026', '31/12/2026']) {
      await fill(tester, field('campus-local-date'), date);
      await tap(tester, find.text('Confirmar fecha'));
    }
    await go(tester, 'Materias');
    final subjects = await fixture.first.agenda.subjects.getSubjects();
    expect(
      subjects.map((subject) => subject.name),
      contains('Proyecto revisado en demo'),
    );
    await tester.scrollUntilVisible(
      find.text('Proyecto revisado en demo'),
      150,
      scrollable: find
          .descendant(
            of: field('subjects-scroll'),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await go(tester, 'Agenda');
    final entry = find.text('Proyecto revisado en demo');
    final agenda = find
        .descendant(
          of: field('unified-agenda'),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(entry, 140, scrollable: agenda);
    expect(entry, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'B y D · una actividad y preferencias explícitas actualizan Hoy y Agenda',
      (tester) async {
    final fixture = await FullDemoFixture.create();
    await mount(tester, fixture, size: const Size(980, 1100));
    await signIn(tester);
    final initial = await minutes(fixture.first);
    await go(tester, 'Agenda');
    await addToAgenda(tester, 'Actividad personal');
    await fill(tester, field('block-title'), 'Tutoría de la demo');
    await tap(tester, field('block-day'));
    await tap(tester, find.text('Viernes').last);
    for (final (key, value) in [
      ('block-start', '16:30'),
      ('block-end', '17:30'),
      ('block-from', '2026-12-04'),
      ('block-until', '2026-12-31'),
    ]) {
      await fill(tester, field(key), value);
    }
    await tap(tester, field('save-personal-block'));
    expect(await minutes(fixture.first), lessThan(initial));
    expect(find.text('5 h 40 min disponibles para estudiar'), findsOneWidget);
    await go(tester, 'Hoy');
    expect(find.text('5 h 40 min'), findsOneWidget);
    await tap(tester, find.text('Perfil'));
    await tap(tester, field('profile-preferences'));
    await fill(tester, field('study-end'), '08:10');
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('08:10'), findsOneWidget);
    expect(
      (await fixture.first.agenda.preferences.getStudyPreferences())!.endMinute,
      19 * 60,
    );
    await tap(tester, field('save-study-preferences'));
    expect(find.text('Preferencias guardadas.'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('No hay espacios disponibles'), findsOneWidget);
    await go(tester, 'Agenda');
    expect(find.text('0 min disponibles para estudiar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'C, E y G · pasa de tarea a recomendación y recupera un recibo sin duplicados',
      (tester) async {
    final fixture = await FullDemoFixture.create(fault: 'recibo');
    await mount(tester, fixture);
    await signIn(tester);
    await go(tester, 'Tareas');
    await tap(tester, find.text('Nueva tarea'));
    await fill(tester, field('task-title'), 'Practicar para la prueba');
    await fill(tester, field('task-estimated'), '40');
    await fill(tester, field('task-remaining'), '40');
    await tap(tester, find.byType(DropdownButtonFormField<int>));
    await tap(tester, find.text('3 · Alta').last);
    await tap(tester, find.text('Elegir fecha y hora límite'));
    await fill(tester, field('campus-local-date'), '04/12/2026');
    await fill(tester, field('campus-local-time'), '18:30');
    await tap(tester, find.text('Confirmar fecha y hora'));
    await tap(tester, find.text('Guardar'));
    final id = (await fixture.first.tasks.getTasks())
        .singleWhere((task) => task.title == 'Practicar para la prueba')
        .id;
    await go(tester, 'Hoy');
    expect(find.text('Practicar para la prueba'), findsOneWidget);
    await tap(tester, field('reject-recommendation'));
    expect(find.text('Recomendación rechazada'), findsOneWidget);
    await tap(tester, field('accept-recommendation'));
    await tap(tester, find.text('Registrar avance'));
    await fill(tester, field('study-minutes'), '10');
    await tap(tester, find.text('Guardar avance'));
    await tap(tester, find.text('Reintentar guardado'));
    expect(await fixture.first.sessions.listSessions(id), hasLength(1));
    expect(find.text('Minutos pendientes: 30'), findsOneWidget);
    await go(tester, 'Hoy');
    await tap(tester, field('useful-recommendation'));
    expect(find.text('Valoración guardada: útil'), findsOneWidget);
    await go(tester, 'Tareas');
    final menu = find.descendant(
      of: field('task-card-$id'),
      matching: find.byTooltip('Acciones de la tarea'),
    );
    for (final action in ['Completar', 'Reabrir', 'Editar', 'Eliminar']) {
      await tap(tester, menu);
      await tap(tester, find.text(action));
      if (action == 'Editar') {
        await fill(tester, field('task-title'), 'Práctica revisada');
        await tap(tester, find.text('Guardar'));
        expect(find.text('Práctica revisada'), findsOneWidget);
      }
      if (action == 'Eliminar') await tap(tester, find.text('Eliminar'));
    }
    expect(
      (await fixture.first.tasks.getTasks()).any((task) => task.id == id),
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'avance concurrente, borrador y eliminación se reflejan en Hoy y Materias',
      (tester) async {
    final fixture = await FullDemoFixture.create();
    final account = fixture.first;
    final now = account.agenda.now;
    final subject = await account.agenda.subjects.createSubject(
      Subject(
        id: '',
        userId: account.id,
        courseCode: 'DEM103',
        groupCode: 'C',
        name: 'Materia de prueba',
      ),
    );
    final original = await account.tasks.createTask(
      TaskItem(
        id: '',
        userId: account.id,
        subjectId: subject.id,
        title: 'Preparar exposición',
        dueAt: now.add(const Duration(hours: 6)),
        priority: 3,
        estimatedMinutes: 45,
        remainingMinutes: 45,
      ),
    );
    final taskId = original.id;
    final identity = RecommendationIdentity(
      taskId: taskId,
      suggestedStartAt: now.toUtc(),
      suggestedMinutes: 20,
    );
    final decisionRequest = RecordRecommendationDecision(
      operationId: 'decidir',
      identity: identity,
      value: RecommendationDecisionValue.accepted,
    );
    final decision = await account.interactions.recordDecision(decisionRequest);
    final rating = RateRecommendation(
      operationId: 'valorar',
      decisionId: decision.id,
      useful: true,
    );
    await account.interactions.rateRecommendation(rating);
    final record = RecordStudySession(
      operationId: 'avance',
      taskId: taskId,
      startedAt: now.toUtc(),
      endedAt: now.toUtc().add(const Duration(minutes: 10)),
      minutesWorked: 10,
      recommendationDecisionId: decision.id,
    );

    await mount(tester, fixture, size: const Size(1140, 1000));
    await signIn(tester);
    expect(find.text(original.title), findsOneWidget);
    await go(tester, 'Materias');
    final pending = field('subject-pending-${subject.id}');
    expect(tester.widget<Text>(pending).data, '1 tarea pendiente');
    await go(tester, 'Tareas');
    final taskMenu = find.descendant(
      of: field('task-card-$taskId'),
      matching: find.byTooltip('Acciones de la tarea'),
    );
    await tap(tester, taskMenu);
    await tap(tester, find.text('Editar'));
    await fill(tester, field('task-title'), 'Preparar exposición revisada');

    final receipt = await account.sessions.recordSession(record);
    expect(receipt.remainingMinutes, 35);
    expect((await account.interactions.getTaskSnapshot(taskId)).revision, 2);
    await tap(tester, find.text('Guardar'));
    expect(
      find.textContaining('La tarea cambió desde que la abriste'),
      findsOneWidget,
    );
    expect(
      (await account.interactions.getTaskSnapshot(taskId)).title,
      original.title,
    );
    await tap(tester, find.text('Revisar estado actual'));
    expect(find.text('Preparar exposición revisada'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(field('task-remaining')).controller!.text,
      '35',
    );
    await tap(tester, find.text('Guardar'));
    expect((await account.interactions.getTaskSnapshot(taskId)).revision, 3);
    expect(
      (await account.interactions.getTaskSnapshot(taskId)).remainingMinutes,
      35,
    );

    await go(tester, 'Hoy');
    expect(find.text('Preparar exposición revisada'), findsOneWidget);
    await go(tester, 'Tareas');
    await tap(tester, taskMenu);
    await tap(tester, find.text('Eliminar'));
    await tap(tester, find.text('Eliminar'));
    expect(find.text('Preparar exposición revisada'), findsNothing);
    await go(tester, 'Hoy');
    expect(find.text('Preparar exposición revisada'), findsNothing);
    final refreshed = await account.dashboard.loadDashboard(
      day: now,
      now: now,
      isCurrent: () => true,
    );
    expect(refreshed.pendingCount, 3);
    expect(
      (refreshed.recommendation as RecommendationReady).recommendation.task.id,
      isNot(taskId),
    );
    expect(refreshed.upcoming.every((task) => task.id != taskId), isTrue);
    await go(tester, 'Materias');
    expect(tester.widget<Text>(pending).data, '0 tareas pendientes');
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
        .clearSnackBars();
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Acciones de Materia de prueba, grupo C'));
    await tap(tester, find.text('Eliminar'));
    await tap(tester, find.text('Eliminar'));
    expect(
      find.textContaining(
        'Las tareas eliminadas también conservan su vínculo',
      ),
      findsOneWidget,
    );
    expect(
      (await account.agenda.subjects.getSubjects())
          .any((s) => s.id == subject.id),
      isTrue,
    );

    final missing = throwsA(
      isA<InteractionFailure>().having(
        (failure) => failure.issue,
        'issue',
        InteractionIssue.notFound,
      ),
    );
    expect(await account.interactions.findDecision(identity), isNull);
    await expectLater(account.interactions.getFeedback(decision.id), missing);
    await expectLater(account.sessions.listSessions(taskId), missing);
    await expectLater(
      account.sessions.recordSession(
        RecordStudySession(
          operationId: 'avance-nuevo',
          taskId: taskId,
          startedAt: record.startedAt,
          endedAt: record.endedAt,
          minutesWorked: record.minutesWorked,
        ),
      ),
      missing,
    );
    await expectLater(
      account.interactions.recordDecision(
        RecordRecommendationDecision(
          operationId: 'decisión-nueva',
          identity: identity,
          value: RecommendationDecisionValue.rejected,
        ),
      ),
      missing,
    );
    await expectLater(
      account.interactions.rateRecommendation(
        RateRecommendation(
          operationId: 'valoración-nueva',
          decisionId: decision.id,
          useful: false,
        ),
      ),
      missing,
    );
    expect(
      (await account.sessions.recordSession(record)).session.id,
      receipt.session.id,
    );
    expect(
      (await account.interactions.recordDecision(decisionRequest)).id,
      decision.id,
    );
    expect(
      (await account.interactions.rateRecommendation(rating)).useful,
      isTrue,
    );
    await expectLater(
      account.tasks.patchTask(taskId, 3, TaskPatch(title: 'No se restaura')),
      throwsA(
        isA<TaskFailure>().having(
          (failure) => failure.issue,
          'issue',
          TaskIssue.notFound,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('F y G · recupera la lectura y cambia a una cuenta vacía',
      (tester) async {
    final fixture = await FullDemoFixture.create(fault: 'lectura');
    await mount(tester, fixture);
    await signIn(tester);
    await tap(tester, find.text('Reintentar'));
    expect(find.text('Preparar práctica de Matemáticas II'), findsOneWidget);
    await tap(tester, field('accept-recommendation'));
    await tap(tester, find.text('Registrar avance'));
    fixture.first.sessions.loseNextReceipt = true;
    await fill(tester, field('study-minutes'), '10');
    await tap(tester, find.text('Guardar avance'));
    expect(find.text('Reintentar guardado'), findsOneWidget);
    await go(tester, 'Hoy');
    await tap(tester, find.text('Perfil'));
    await tap(tester, field('profile-sign-out'));
    await signIn(tester, FullDemoFixture.secondEmail);
    expect(find.text('Preparar práctica de Matemáticas II'), findsNothing);
    expect(find.text('Ver registro de estudio'), findsNothing);
    expect(find.text('Reintentar guardado'), findsNothing);
    await go(tester, 'Agenda');
    expect(find.text('Gimnasio'), findsNothing);
    await go(tester, 'Materias');
    expect(find.text('Matemáticas II'), findsNothing);
    expect(await fixture.second.tasks.getTasks(), isEmpty);
    expect(tester.takeException(), isNull);
  });
}
