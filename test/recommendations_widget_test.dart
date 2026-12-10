import 'dart:async';

import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_personal_block_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:dabe_student_planner/domain/models.dart' as engine;
import 'package:dabe_student_planner/domain/models/task_item.dart' as stored;
import 'package:dabe_student_planner/domain/models/personal_block.dart';
import 'package:dabe_student_planner/domain/models/interaction_failure.dart';
import 'package:dabe_student_planner/domain/models/recommendation_interaction.dart';
import 'package:dabe_student_planner/domain/recommendation_service.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:dabe_student_planner/features/recommendations/recommendation_decisions_controller.dart';
import 'package:dabe_student_planner/features/recommendations/recommendations_screen.dart';
import 'package:dabe_student_planner/features/recommendations/recommendations_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/decision_repository_spy.dart';

final testNow = DateTime(2026, 11, 30, 10);

class MemorySchedule implements ScheduleRepository {
  final blocks = <engine.ScheduleBlock>[];
  @override
  Future<List<engine.ScheduleBlock>> listForWeek(
    DateTime referenceDate,
  ) async =>
      blocks;
  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {}
}

class ResultService extends RecommendationService {
  ResultService()
      : super(
          tasks: InMemoryTaskRepository('test'),
          availability: AvailabilityService(
            preferences: InMemoryStudyPreferencesRepository(),
            classes: MemorySchedule(),
            personalBlocks: InMemoryPersonalBlockRepository(),
          ),
        );
  final pending = <Completer<RecommendationResult>>[];
  int calls = 0;
  DateTime? receivedNow;
  DateTime? receivedDay;
  @override
  Future<RecommendationResult> nextForDay({
    required DateTime day,
    required DateTime now,
  }) {
    calls++;
    receivedNow = now;
    receivedDay = day;
    final request = Completer<RecommendationResult>();
    pending.add(request);
    return request.future;
  }
}

engine.Recommendation sample({
  int slotEnd = 705,
  int minutes = 60,
  DateTime? dueAt,
  String id = 'persistent-1',
  String title = 'Ensayo sintético',
}) =>
    engine.Recommendation(
      task: engine.TaskItem(
        id: id,
        title: title,
        dueAt: dueAt ?? DateTime(2026, 12, 1, 18),
        remainingMinutes: 120,
        priority: 3,
      ),
      slot: engine.FreeSlot(testNow, 615, slotEnd),
      suggestedMinutes: minutes,
      reason: 'Prioridad alta. Puedes avanzar hoy.',
    );

Widget screen(
  RecommendationService service, {
  DateTime Function()? clock,
  RecommendationDecisionsController? decisions,
}) =>
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(
        body: RecommendationsScreen(
          service: service,
          decisions: decisions,
          clock: clock ?? () => testNow,
          onOpenTasks: () {},
          onOpenAgenda: () {},
          onConfigurePreferences: () async {},
        ),
      ),
    );

class TestAuth implements AuthRepository {
  AuthUser? user = const AuthUser('a');
  final changes = StreamController<AuthUser?>.broadcast();
  @override
  AuthUser? get currentUser => user;
  @override
  Stream<AuthUser?> get userChanges => changes.stream;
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

Finder decisionControl(String action) =>
    find.byKey(ValueKey('$action-recommendation'));

ButtonStyleButton decisionButton(WidgetTester tester, String action) =>
    tester.widget<ButtonStyleButton>(decisionControl(action));

Future<void> tapDecisionControl(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

void main() {
  testWidgets('muestra carga, tarea, hueco completo y sesión más corta',
      (tester) async {
    final service = ResultService();
    final fixedClock = () => testNow;
    final page = screen(service, clock: fixedClock);
    await tester.pumpWidget(page);
    expect(find.text('Buscando una recomendación…'), findsOneWidget);
    service.pending.removeAt(0).complete(RecommendationReady(sample()));
    await tester.pumpAndSettle();
    expect(find.text('Ensayo sintético'), findsOneWidget);
    expect(find.text('10:15–11:15 · 60 minutos'), findsOneWidget);
    expect(
      find.text('Intervalo disponible: 10:15–11:45 (90 minutos)'),
      findsOneWidget,
    );
    expect(find.text('Prioridad alta. Puedes avanzar hoy.'), findsOneWidget);
    expect(find.text('Minutos pendientes: 120'), findsOneWidget);
    expect(find.text('Fecha límite: 01/12/2026 18:00'), findsOneWidget);
    await tester.pumpWidget(page);
    expect(service.calls, 1); // rebuild sin consulta
  });

  testWidgets('muestra el vencimiento UTC como la hora local equivalente',
      (tester) async {
    final service = ResultService();
    final localDue = DateTime(2026, 12, 1, 18);
    await tester.pumpWidget(screen(service));
    service.pending.removeAt(0).complete(
          RecommendationReady(sample(dueAt: localDue.toUtc())),
        );
    await tester.pumpAndSettle();
    expect(find.text('Fecha límite: 01/12/2026 18:00'), findsOneWidget);
  });

  testWidgets('seis resultados tipados y reintento sin datos viejos',
      (tester) async {
    final cases = <(RecommendationResult, String)>[
      (const RecommendationNoTasks(), 'No hay tareas pendientes elegibles'),
      (const RecommendationNoFreeSlots(), 'No hay espacios disponibles'),
      (const RecommendationNoViableTask(), 'Ninguna tarea pendiente cabe'),
      (const RecommendationNeedsPreferences(), 'Configura primero'),
      (
        RecommendationLoadFailed(
          RecommendationSource.tasks,
          StateError('secreto'),
        ),
        'No se pudo cargar'
      ),
    ];
    for (final (result, text) in cases) {
      final service = ResultService();
      await tester.pumpWidget(screen(service));
      service.pending.removeAt(0).complete(result);
      await tester.pumpAndSettle();
      expect(find.textContaining(text), findsWidgets);
      expect(find.textContaining('secreto'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
    final service = ResultService();
    await tester.pumpWidget(screen(service));
    service.pending.removeAt(0).complete(RecommendationReady(sample()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Actualizar recomendación'));
    await tester.pump();
    expect(find.text('Ensayo sintético'), findsNothing);
    service.pending.removeAt(0).complete(
          RecommendationLoadFailed(
            RecommendationSource.classes,
            Exception('privado'),
          ),
        );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    expect(find.text('Buscando una recomendación…'), findsOneWidget);
  });

  testWidgets('respuesta tardía, cambio de fecha y salida durante carga',
      (tester) async {
    final service = ResultService();
    var now = testNow;
    final clock = () => now;
    final page = screen(service, clock: clock);
    await tester.pumpWidget(page);
    service.pending.removeAt(0).complete(RecommendationReady(sample()));
    await tester.pumpAndSettle();
    now = DateTime(2026, 12, 1, 9);
    await tester.pumpWidget(screen(service, clock: clock));
    expect(find.text('Ensayo sintético'), findsNothing);
    await tester.pump();
    final nextDay = service.pending.removeAt(0);
    nextDay.complete(const RecommendationNoTasks());
    await tester.pumpAndSettle();
    expect(find.text('Ensayo sintético'), findsNothing);
    await tester.tap(find.text('Actualizar recomendación'));
    await tester.pump();
    final closing = service.pending.removeAt(0);
    await tester.pumpWidget(const SizedBox.shrink());
    closing.complete(RecommendationReady(sample()));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  test('el controlador descarta la respuesta anterior', () async {
    final service = ResultService();
    final controller = RecommendationsController(service, clock: () => testNow);
    final first = controller.load();
    final older = service.pending.removeAt(0);
    final second = controller.load();
    final newer = service.pending.removeAt(0);
    newer.complete(const RecommendationNoTasks());
    await second;
    older.complete(RecommendationReady(sample()));
    await first;
    expect(controller.result, isA<RecommendationNoTasks>());
    controller.dispose();
  });

  test('el controlador convierte un reloj UTC a día y hora locales', () async {
    final service = ResultService();
    final local = DateTime(2026, 11, 30, 10, 30);
    final controller =
        RecommendationsController(service, clock: () => local.toUtc());
    final load = controller.load();
    expect(service.receivedNow!.isUtc, isFalse);
    expect(service.receivedNow!.isAtSameMomentAs(local), isTrue);
    expect(service.receivedDay, DateTime(2026, 11, 30));
    service.pending.removeAt(0).complete(const RecommendationNoTasks());
    await load;
    controller.dispose();
  });

  testWidgets('al terminar la sesión se invalida con una sola recarga',
      (tester) async {
    final service = ResultService();
    var now = testNow;
    await tester.pumpWidget(screen(service, clock: () => now));
    service.pending.removeAt(0).complete(RecommendationReady(sample()));
    await tester.pumpAndSettle();
    expect(service.calls, 1);
    expect(find.text('Ensayo sintético'), findsOneWidget);

    now = DateTime(2026, 11, 30, 11, 15);
    await tester.pump(const Duration(minutes: 75));
    expect(service.calls, 2);
    expect(find.text('Ensayo sintético'), findsNothing);
    service.pending.removeAt(0).complete(const RecommendationNoTasks());
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No hay tareas pendientes elegibles'),
      findsOneWidget,
    );
    await tester.pump(const Duration(minutes: 1));
    expect(service.calls, 2);
  });

  testWidgets('medianoche invalida el día sin polling', (tester) async {
    final service = ResultService();
    var now = DateTime(2026, 11, 30, 23, 59);
    await tester.pumpWidget(screen(service, clock: () => now));
    service.pending.removeAt(0).complete(const RecommendationNoTasks());
    await tester.pumpAndSettle();
    expect(find.text('Lunes, 30 de noviembre'), findsOneWidget);
    now = DateTime(2026, 12, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(service.calls, 2);
    expect(find.text('Martes, 1 de diciembre'), findsOneWidget);
    service.pending.removeAt(0).complete(const RecommendationNoTasks());
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 2));
    expect(service.calls, 2);
  });

  testWidgets('recuperar foco solo recarga si la sesión terminó',
      (tester) async {
    final service = ResultService();
    var now = testNow;
    await tester.pumpWidget(screen(service, clock: () => now));
    service.pending.removeAt(0).complete(RecommendationReady(sample()));
    await tester.pumpAndSettle();
    now = DateTime(2026, 11, 30, 10, 30);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(service.calls, 1);
    now = DateTime(2026, 11, 30, 11, 16);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(service.calls, 2);
    expect(find.text('Ensayo sintético'), findsNothing);
    service.pending.removeAt(0).complete(const RecommendationNoTasks());
    await tester.pumpAndSettle();
  });

  testWidgets('respuesta ya vencida se oculta sin repetir consultas',
      (tester) async {
    final service = ResultService();
    final now = DateTime(2026, 11, 30, 11, 16);
    await tester.pumpWidget(screen(service, clock: () => now));
    service.pending.removeAt(0).complete(RecommendationReady(sample()));
    await tester.pumpAndSettle();
    expect(find.text('Ensayo sintético'), findsNothing);
    expect(find.textContaining('ya no está vigente'), findsOneWidget);
    expect(service.calls, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(service.calls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'servicio real, tareas persistidas y recarga tras volver de Tareas',
      (tester) async {
    final auth = TestAuth();
    addTearDown(auth.changes.close);
    final tasks = InMemoryTaskRepository('a');
    final prefs = InMemoryStudyPreferencesRepository(
      const engine.StudyPreferences(
        startMinute: 615,
        endMinute: 705,
        minSessionMinutes: 20,
        bufferMinutes: 0,
      ),
    );
    final classes = MemorySchedule();
    final availability = AvailabilityService(
      preferences: prefs,
      classes: classes,
      personalBlocks: InMemoryPersonalBlockRepository(),
    );
    await tasks.createTask(
      stored.TaskItem(
        id: '',
        userId: 'a',
        title: 'Tarea real',
        dueAt: DateTime(2026, 12, 1),
        estimatedMinutes: 120,
        remainingMinutes: 120,
        priority: 3,
      ),
    );
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        scheduleBuilder: (_) => const SizedBox.shrink(),
        taskRepositoryFactory: (_) => tasks,
        studyPreferencesRepositoryFactory: (_) => prefs,
        recommendationServiceFactory: (_, repo, __) =>
            RecommendationService(tasks: repo, availability: availability),
        clock: () => testNow,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tarea real'), findsOneWidget);
    expect(find.text('10:15–11:45 · 90 minutos'), findsOneWidget);
    final original = (await tasks.getTasks()).single;
    expect(original.remainingMinutes, 120);
    await tester.tap(find.text('Tareas').last);
    await tester.pumpAndSettle();
    await tasks.setTaskCompleted(original.id, original.revision, true);
    await tester.tap(find.text('Hoy').last);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No hay tareas pendientes elegibles'),
      findsOneWidget,
    );
    expect((await tasks.getTasks()).single.remainingMinutes, 120);
  });

  testWidgets('preferencias pendientes se configuran y Hoy recalcula',
      (tester) async {
    final auth = TestAuth();
    addTearDown(auth.changes.close);
    final tasks = InMemoryTaskRepository('a');
    final prefs = InMemoryStudyPreferencesRepository();
    await tasks.createTask(
      stored.TaskItem(
        id: '',
        userId: 'a',
        title: 'Proyecto sintético',
        dueAt: DateTime(2026, 12, 2),
        estimatedMinutes: 45,
        remainingMinutes: 45,
      ),
    );
    final availability = AvailabilityService(
      preferences: prefs,
      classes: MemorySchedule(),
      personalBlocks: InMemoryPersonalBlockRepository(),
    );
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        scheduleBuilder: (_) => const SizedBox.shrink(),
        taskRepositoryFactory: (_) => tasks,
        studyPreferencesRepositoryFactory: (_) => prefs,
        recommendationServiceFactory: (_, repo, __) =>
            RecommendationService(tasks: repo, availability: availability),
        clock: () => testNow,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Configura primero'), findsOneWidget);
    await tapDecisionControl(tester, find.text('Configurar preferencias'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '10:00');
    await tester.enterText(fields.at(1), '12:00');
    await tester.enterText(fields.at(2), '20');
    await tester.enterText(fields.at(3), '0');
    await tester.ensureVisible(find.text('Guardar preferencias'));
    await tester.tap(find.text('Guardar preferencias'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Proyecto sintético'), findsOneWidget);

    await tester.tap(find.text('Preferencias'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(1), '10:10');
    await tester.ensureVisible(find.text('Guardar preferencias'));
    await tester.tap(find.text('Guardar preferencias'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Proyecto sintético'), findsNothing);
    expect(find.textContaining('No hay espacios disponibles'), findsOneWidget);
  });

  testWidgets(
      'Hoy recalcula al volver de Horario y Agenda tras clases y bloqueos',
      (tester) async {
    final auth = TestAuth();
    addTearDown(auth.changes.close);
    final tasks = InMemoryTaskRepository('a');
    await tasks.createTask(
      stored.TaskItem(
        id: '',
        userId: 'a',
        title: 'Lectura sintética',
        dueAt: DateTime(2026, 12, 2),
        estimatedMinutes: 45,
        remainingMinutes: 45,
      ),
    );
    final prefs = InMemoryStudyPreferencesRepository(
      const engine.StudyPreferences(
        startMinute: 600,
        endMinute: 720,
        minSessionMinutes: 20,
        bufferMinutes: 0,
      ),
    );
    final classes = MemorySchedule();
    final blocks = InMemoryPersonalBlockRepository();
    final availability = AvailabilityService(
      preferences: prefs,
      classes: classes,
      personalBlocks: blocks,
    );
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        scheduleBuilder: (_) => const Text('Horario sintético'),
        agendaBuilder: (_) => const Text('Agenda sintética'),
        taskRepositoryFactory: (_) => tasks,
        studyPreferencesRepositoryFactory: (_) => prefs,
        recommendationServiceFactory: (_, repo, __) =>
            RecommendationService(tasks: repo, availability: availability),
        clock: () => testNow,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lectura sintética'), findsOneWidget);

    await tester.tap(find.text('Agenda').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Horario semanal'));
    await tester.pumpAndSettle();
    classes.blocks.add(
      engine.ScheduleBlock(
        id: 'class',
        subjectCode: 'SYN',
        weekday: testNow.weekday,
        startMinute: 600,
        endMinute: 720,
      ),
    );
    await tester.tap(find.text('Hoy').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('No hay espacios disponibles'), findsOneWidget);

    await tester.tap(find.text('Agenda').last);
    await tester.pumpAndSettle();
    classes.blocks.clear();
    await tester.tap(find.text('Hoy').last);
    await tester.pumpAndSettle();
    expect(find.text('Lectura sintética'), findsOneWidget);

    await tester.tap(find.text('Agenda').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mi día'));
    await tester.pumpAndSettle();
    await blocks.createPersonalBlock(
      PersonalBlock(
        title: 'Bloqueo sintético',
        weekday: testNow.weekday,
        startMinute: 600,
        endMinute: 720,
        validFrom: DateTime(2026, 11, 1),
        validUntil: DateTime(2026, 12, 31),
      ),
    );
    await tester.tap(find.text('Hoy').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('No hay espacios disponibles'), findsOneWidget);
  });

  testWidgets('viewport móvil y fin de intervalo a 24:00', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = ResultService();
    await tester.pumpWidget(screen(service));
    service.pending
        .removeAt(0)
        .complete(RecommendationReady(sample(slotEnd: 1440)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('Intervalo disponible:'));
    expect(
      find.text('Intervalo disponible: 10:15–24:00 (825 minutos)'),
      findsOneWidget,
    );
    expect(find.text('10:15–11:15 · 60 minutos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cambio de usuario descarta la recomendación privada',
      (tester) async {
    final auth = TestAuth();
    addTearDown(auth.changes.close);
    final ownTasks = InMemoryTaskRepository('a');
    await ownTasks.createTask(
      stored.TaskItem(
        id: '',
        userId: 'a',
        title: 'Solo de A',
        dueAt: DateTime(2026, 12, 2),
        estimatedMinutes: 40,
        remainingMinutes: 40,
      ),
    );
    final ownPrefs = InMemoryStudyPreferencesRepository(
      const engine.StudyPreferences(
        startMinute: 600,
        endMinute: 720,
        minSessionMinutes: 20,
        bufferMinutes: 0,
      ),
    );
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        scheduleBuilder: (_) => const SizedBox.shrink(),
        taskRepositoryFactory: (id) =>
            id == 'a' ? ownTasks : InMemoryTaskRepository(id),
        studyPreferencesRepositoryFactory: (id) =>
            id == 'a' ? ownPrefs : InMemoryStudyPreferencesRepository(),
        recommendationServiceFactory: (_, tasks, prefs) =>
            RecommendationService(
          tasks: tasks,
          availability: AvailabilityService(
            preferences: prefs,
            classes: MemorySchedule(),
            personalBlocks: InMemoryPersonalBlockRepository(),
          ),
        ),
        clock: () => testNow,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Solo de A'), findsOneWidget);
    auth.user = const AuthUser('b');
    auth.changes.add(auth.user);
    await tester.pumpAndSettle();
    expect(find.text('Solo de A'), findsNothing);
    expect(
      find.textContaining('No hay tareas pendientes elegibles'),
      findsOneWidget,
    );
  });

  testWidgets('consulta existente y cambia la decisión en una tarjeta móvil',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 660);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = ResultService();
    final fake =
        InMemoryStudyInteractions([syntheticDecisionTask()]).forUser('a');
    final recommendation = sample();
    final prior = await fake.recordDecision(
      RecordRecommendationDecision(
        operationId: 'previous-op',
        identity: RecommendationIdentity.fromRecommendation(recommendation),
        value: RecommendationDecisionValue.rejected,
      ),
    );
    final readGate = Completer<void>();
    final repo = DecisionRepositorySpy(fake)
      ..beforeFind = (_) => readGate.future;
    final decisions = RecommendationDecisionsController(repo);
    addTearDown(decisions.dispose);
    await tester.pumpWidget(screen(service, decisions: decisions));
    service.pending.single.complete(RecommendationReady(recommendation));
    await tester.pump();
    expect(find.text('Consultando decisión…'), findsOneWidget);
    expect(decisionButton(tester, 'accept').onPressed, isNull);
    readGate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Recomendación rechazada'), findsOneWidget);

    await tapDecisionControl(tester, decisionControl('accept'));
    await tester.pumpAndSettle();
    expect(find.text('Recomendación aceptada'), findsOneWidget);
    expect(decisions.decision!.id, prior.id);
    expect(service.calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reintenta lectura y bloquea ambas acciones durante guardado',
      (tester) async {
    final service = ResultService();
    final response = Completer<void>();
    var holdWrite = false;
    final fake = InMemoryStudyInteractions([syntheticDecisionTask()]).forUser(
      'a',
      afterOperation: () async {
        if (holdWrite) await response.future;
      },
    );
    final repo = DecisionRepositorySpy(fake)
      ..beforeFind = (_) async {
        throw const InteractionFailure(InteractionIssue.persistence);
      };
    final decisions = RecommendationDecisionsController(repo);
    addTearDown(decisions.dispose);
    await tester.pumpWidget(screen(service, decisions: decisions));
    service.pending.single.complete(RecommendationReady(sample()));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo consultar la decisión.'), findsOneWidget);
    expect(decisionButton(tester, 'accept').onPressed, isNull);
    repo.beforeFind = null;
    await tapDecisionControl(tester, find.text('Reintentar consulta'));
    await tester.pumpAndSettle();
    expect(find.text('Sin decisión'), findsOneWidget);

    holdWrite = true;
    await tapDecisionControl(tester, decisionControl('reject'));
    expect(find.text('Guardando decisión…'), findsOneWidget);
    expect(find.text('Recomendación rechazada'), findsNothing);
    expect(decisionButton(tester, 'accept').onPressed, isNull);
    expect(decisionButton(tester, 'reject').onPressed, isNull);
    await tapDecisionControl(tester, decisionControl('reject'));
    expect(repo.writes, hasLength(1));
    response.complete();
    await tester.pumpAndSettle();
    expect(find.text('Recomendación rechazada'), findsOneWidget);
    expect(decisionButton(tester, 'accept').onPressed, isNotNull);
    expect(service.calls, 1);
  });

  testWidgets('recupera una escritura incierta aunque cambie la recomendación',
      (tester) async {
    final service = ResultService();
    final response = Completer<void>();
    var loseFirstWrite = false;
    final fake = InMemoryStudyInteractions([
      syntheticDecisionTask(),
      syntheticDecisionTask(id: 'second-task'),
    ]).forUser(
      'a',
      afterOperation: () async {
        if (!loseFirstWrite) return;
        loseFirstWrite = false;
        await response.future;
        throw const InteractionFailure(InteractionIssue.persistence);
      },
    );
    final repo = DecisionRepositorySpy(fake);
    final decisions = RecommendationDecisionsController(repo);
    addTearDown(decisions.dispose);
    await tester.pumpWidget(screen(service, decisions: decisions));
    final first = sample();
    service.pending.single.complete(RecommendationReady(first));
    await tester.pumpAndSettle();
    loseFirstWrite = true;
    await tapDecisionControl(tester, decisionControl('accept'));
    final request = repo.writes.single;
    expect(find.text('Recomendación aceptada'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Actualizar recomendación'),
      -240,
    );
    await tapDecisionControl(tester, find.text('Actualizar recomendación'));
    final second = sample(id: 'second-task', title: 'Otra tarea sintética');
    service.pending.last.complete(RecommendationReady(second));
    await tester.pump();
    response.complete();
    await tester.pumpAndSettle();
    expect(find.text('Otra tarea sintética'), findsOneWidget);
    expect(find.text('Decisión pendiente'), findsOneWidget);
    expect(find.text('No se pudo confirmar el guardado.'), findsOneWidget);

    await tapDecisionControl(tester, find.text('Reintentar guardado'));
    await tester.pumpAndSettle();
    expect(repo.writes.last, same(request));
    expect(repo.reads.last, request.identity);
    expect(find.text('Decisión pendiente'), findsNothing);
    expect(find.text('Recomendación aceptada'), findsNothing);
    expect(find.text('Sin decisión'), findsOneWidget);
    expect(service.calls, 2);
  });

  testWidgets(
      'frena un clic vencido y conserva recuperación fuera de la tarjeta',
      (tester) async {
    var now = testNow;
    final service = ResultService();
    var loseWrite = false;
    final fake = InMemoryStudyInteractions([syntheticDecisionTask()]).forUser(
      'a',
      afterOperation: () async {
        if (!loseWrite) return;
        loseWrite = false;
        throw const InteractionFailure(InteractionIssue.persistence);
      },
    );
    final repo = DecisionRepositorySpy(fake);
    final decisions = RecommendationDecisionsController(repo);
    addTearDown(decisions.dispose);
    await tester
        .pumpWidget(screen(service, clock: () => now, decisions: decisions));
    service.pending.single.complete(RecommendationReady(sample(minutes: 20)));
    await tester.pumpAndSettle();

    final staleClick = decisionButton(tester, 'reject').onPressed!;
    now = DateTime(2026, 11, 30, 10, 35);
    staleClick();
    expect(repo.writes, isEmpty);
    now = testNow;
    loseWrite = true;
    await tapDecisionControl(tester, decisionControl('accept'));
    await tester.pumpAndSettle();
    expect(find.text('Reintentar guardado'), findsOneWidget);
    final original = repo.writes.single;

    now = DateTime(2026, 11, 30, 10, 35);
    await tester.pump(const Duration(minutes: 35));
    expect(service.calls, 2);
    service.pending.last.complete(const RecommendationNoFreeSlots());
    await tester.pumpAndSettle();
    expect(decisionControl('accept'), findsNothing);
    expect(find.text('Decisión pendiente'), findsOneWidget);
    await tapDecisionControl(tester, find.text('Reintentar guardado'));
    await tester.pumpAndSettle();
    expect(repo.writes.last, same(original));
    expect(find.text('Decisión pendiente'), findsNothing);
    expect(
      find.text('No hay espacios disponibles para estudiar hoy.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'conserva un envío al volver a Hoy y lo descarta al cambiar usuario',
      (tester) async {
    final auth = TestAuth();
    addTearDown(auth.changes.close);
    final serviceA = ResultService();
    final serviceB = ResultService();
    final sameSuggestion = sample();
    final response = Completer<void>();
    var holdWrite = false;
    final store = InMemoryStudyInteractions([
      syntheticDecisionTask(),
      syntheticDecisionTask(userId: 'b'),
    ]);
    final repoA = DecisionRepositorySpy(
      store.forUser(
        'a',
        afterOperation: () async {
          if (holdWrite) await response.future;
        },
      ),
    );
    final repoB = DecisionRepositorySpy(store.forUser('b'));
    final factoryCalls = <String>[];
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        recommendationServiceFactory: (user, _, __) =>
            user == 'a' ? serviceA : serviceB,
        recommendationDecisionRepositoryFactory: (user) {
          factoryCalls.add(user);
          return user == 'a' ? repoA : repoB;
        },
        clock: () => testNow,
        scheduleBuilder: (_) => const SizedBox.shrink(),
        agendaBuilder: (_) => const Text('Agenda de prueba'),
      ),
    );
    serviceA.pending.single.complete(RecommendationReady(sameSuggestion));
    await tester.pumpAndSettle();
    holdWrite = true;
    await tapDecisionControl(tester, decisionControl('accept'));

    await tester.tap(find.text('Agenda'));
    await tester.pump();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pump();
    expect(find.byType(NavigationRail), findsOneWidget);
    await tester.tap(find.text('Hoy'));
    await tester.pump();
    expect(serviceA.calls, 2);
    serviceA.pending.last.complete(RecommendationReady(sameSuggestion));
    await tester.pump();
    expect(find.text('Guardando decisión…'), findsOneWidget);
    expect(factoryCalls, ['a']);

    auth.user = const AuthUser('b');
    auth.changes.add(auth.user);
    await tester.pump();
    serviceB.pending.single.complete(RecommendationReady(sameSuggestion));
    await tester.pumpAndSettle();
    response.complete();
    await tester.pumpAndSettle();
    expect(factoryCalls, ['a', 'b']);
    expect(repoB.writes, isEmpty);
    expect(find.text('Sin decisión'), findsOneWidget);
    expect(find.text('Recomendación aceptada'), findsNothing);
    expect(find.text('Decisión pendiente'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
