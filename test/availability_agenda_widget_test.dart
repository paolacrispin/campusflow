import 'dart:async';

import 'package:dabe_student_planner/data/in_memory_personal_block_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:dabe_student_planner/domain/models.dart';
import 'package:dabe_student_planner/domain/repositories/personal_block_repository.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:dabe_student_planner/features/agenda/weekly_agenda_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryClasses implements ScheduleRepository {
  List<ScheduleBlock> blocks = [];
  bool fail = false;
  bool failFirstOnly = false;
  Completer<List<ScheduleBlock>>? pending;
  Future<List<ScheduleBlock>> Function(DateTime)? loadOverride;
  int calls = 0;

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime day) {
    calls++;
    if (fail || failFirstOnly && calls == 1) {
      throw StateError('synthetic classes error');
    }
    if (loadOverride != null) return loadOverride!(day);
    return pending?.future ?? Future.value(blocks);
  }

  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {}
}

class MemoryBlocks extends InMemoryPersonalBlockRepository {
  bool fail = false;
  bool failFirstOnly = false;
  int calls = 0;
  @override
  Future<List<PersonalBlock>> getPersonalBlocks() {
    calls++;
    if (fail || failFirstOnly && calls == 1) {
      throw StateError('synthetic blocks error');
    }
    return super.getPersonalBlocks();
  }
}

class MemoryPreferences extends InMemoryStudyPreferencesRepository {
  MemoryPreferences(super.value);
  bool fail = false;
  int calls = 0;
  @override
  Future<StudyPreferences?> getStudyPreferences() {
    calls++;
    if (fail) throw StateError('synthetic preferences error');
    return super.getStudyPreferences();
  }
}

class MemoryAuth implements AuthRepository {
  MemoryAuth(this.user);
  AuthUser? user;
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

ScheduleBlock academic(
  String id,
  int start,
  int end, {
  DateTime? from,
  DateTime? until,
}) =>
    ScheduleBlock(
      id: id,
      subjectCode: 'MAT101',
      subjectName: 'Matemática sintética',
      groupCode: 'A',
      room: 'A-1',
      weekday: 1,
      startMinute: start,
      endMinute: end,
      validFrom: from,
      validUntil: until,
    );

PersonalBlock personal(
  String id,
  String title,
  int start,
  int end, {
  DateTime? from,
  DateTime? until,
}) =>
    PersonalBlock(
      id: id,
      title: title,
      weekday: 1,
      startMinute: start,
      endMinute: end,
      validFrom: from ?? DateTime(2026, 11, 30),
      validUntil: until ?? DateTime(2026, 12, 31),
    );

void main() {
  final monday = DateTime(2026, 11, 30);
  const study = StudyPreferences(
    startMinute: 480,
    endMinute: 1440,
    minSessionMinutes: 20,
    bufferMinutes: 5,
  );

  Future<void> mount(
    WidgetTester tester,
    MemoryClasses classes,
    MemoryBlocks blocks,
    MemoryPreferences preferences, {
    DateTime? now,
    Future<void> Function(BuildContext)? configure,
    Key? key,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeeklyAgendaScreen(
            key: key,
            repository: classes,
            personalBlockRepository: blocks,
            availabilityService: AvailabilityService(
              preferences: preferences,
              classes: classes,
              personalBlocks: blocks,
            ),
            clock: () => now ?? DateTime(2026, 11, 30, 7),
            onConfigurePreferences: configure,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
      'mezcla clases, bloqueo vigente y huecos con buffer, mínimo y 24:00',
      (tester) async {
    final classes = MemoryClasses()
      ..blocks = [
        academic('pdf', 540, 600),
        academic('manual', 660, 720),
      ];
    final blocks = MemoryBlocks();
    await blocks.createPersonalBlock(personal('x', 'Deporte', 630, 690));
    await blocks.createPersonalBlock(
      personal(
        'x',
        'Expirado',
        500,
        520,
        from: DateTime(2026, 11, 1),
        until: DateTime(2026, 11, 29),
      ),
    );
    await blocks.createPersonalBlock(
      personal('x', 'Futuro', 500, 520, from: DateTime(2026, 12, 7)),
    );
    await mount(tester, classes, blocks, MemoryPreferences(study));

    expect(find.byKey(const ValueKey('agenda-class-pdf')), findsOneWidget);
    expect(find.byKey(const ValueKey('agenda-class-manual')), findsOneWidget);
    expect(find.text('Matemática sintética'), findsNWidgets(2));
    expect(find.textContaining('Actividad personal · Deporte'), findsOneWidget);
    expect(find.textContaining('Expirado'), findsNothing);
    expect(find.textContaining('Futuro'), findsNothing);
    expect(find.text('790 minutos disponibles para estudiar'), findsOneWidget);
    expect(find.textContaining('08:00–08:55 · 55 minutos'), findsOneWidget);
    expect(find.textContaining('12:05–24:00 · 715 minutos'), findsOneWidget);
    expect(find.textContaining('10:05–10:25 · 20 minutos'), findsOneWidget);
  });

  testWidgets(
      'semana sin clases tiene huecos; hoy empieza en el minuto siguiente',
      (tester) async {
    await mount(
      tester,
      MemoryClasses(),
      MemoryBlocks(),
      MemoryPreferences(study),
      now: DateTime(2026, 11, 30, 8, 10, 15),
    );
    expect(find.text('No tienes clases esta semana.'), findsOneWidget);
    expect(find.textContaining('08:11–24:00 · 949 minutos'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('previous-week')));
    await tester.pumpAndSettle();
    expect(
      find.text('Día pasado · sin disponibilidad futura'),
      findsNWidgets(7),
    );
    expect(find.text('Espacio disponible para estudiar'), findsNothing);
  });

  testWidgets('día ocupado no presenta espacios como disponibles',
      (tester) async {
    final classes = MemoryClasses()..blocks = [academic('all-day', 480, 1440)];
    await mount(tester, classes, MemoryBlocks(), MemoryPreferences(study));
    expect(find.text('Sin espacios disponibles para estudiar'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('agenda-free-2026-11-30-480')),
      findsNothing,
    );
  });

  testWidgets('cambio rápido de semana descarta la respuesta anterior',
      (tester) async {
    final firstWeek = Completer<List<ScheduleBlock>>();
    final classes = MemoryClasses()
      ..loadOverride = (day) => day.isBefore(DateTime(2026, 12, 7))
          ? firstWeek.future
          : Future.value([]);
    final blocks = MemoryBlocks();
    final preferences = MemoryPreferences(study);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeeklyAgendaScreen(
            repository: classes,
            personalBlockRepository: blocks,
            availabilityService: AvailabilityService(
              preferences: preferences,
              classes: classes,
              personalBlocks: blocks,
            ),
            clock: () => monday,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('next-week')));
    await tester.pumpAndSettle();
    expect(find.text('07/12 – 13/12 · 2026'), findsOneWidget);
    firstWeek.complete([academic('stale', 480, 540)]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda-class-stale')), findsNothing);
    expect(find.text('07/12 – 13/12 · 2026'), findsOneWidget);
  });

  testWidgets('sin preferencias ofrece configuración y recarga al regresar',
      (tester) async {
    final preferences = MemoryPreferences(null);
    await mount(
      tester,
      MemoryClasses(),
      MemoryBlocks(),
      preferences,
      configure: (_) async {
        await preferences.saveStudyPreferences(study);
      },
    );
    expect(find.textContaining('Configura tus preferencias'), findsOneWidget);
    expect(find.text('Espacio disponible para estudiar'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('previous-week')));
    await tester.pumpAndSettle();
    expect(
      find.text('Día pasado · sin disponibilidad futura'),
      findsNWidgets(7),
    );
    await tester.tap(find.byKey(const ValueKey('next-week')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('configure-study-preferences')));
    await tester.pumpAndSettle();
    expect(find.textContaining('08:00–24:00 · 960 minutos'), findsWidgets);
  });

  testWidgets('errores de cada repositorio no fabrican espacios',
      (tester) async {
    for (final source in ['preferences', 'classes', 'blocks']) {
      final classes = MemoryClasses()..blocks = [academic('visible', 540, 600)];
      final blocks = MemoryBlocks();
      await blocks.createPersonalBlock(personal('x', 'Visible', 660, 720));
      final preferences = MemoryPreferences(study);
      if (source == 'preferences') preferences.fail = true;
      if (source == 'classes') classes.fail = true;
      if (source == 'blocks') blocks.fail = true;
      await mount(tester, classes, blocks, preferences);
      expect(find.text('Espacio disponible para estudiar'), findsNothing);
      expect(find.textContaining('Disponibilidad no calculada.'), findsWidgets);
      if (source == 'preferences') {
        expect(
          find.byKey(const ValueKey('retry-availability')),
          findsOneWidget,
        );
      }
      if (source != 'classes') {
        expect(
          find.byKey(const ValueKey('agenda-class-visible')),
          findsOneWidget,
        );
      }
      if (source != 'blocks') {
        expect(find.text('Actividad personal · Visible'), findsOneWidget);
      }
    }
  });

  testWidgets('fallo parcial de vista bloquea huecos aunque servicio lea bien',
      (tester) async {
    for (final source in ['classes', 'blocks']) {
      final classes = MemoryClasses()..blocks = [academic('present', 540, 600)];
      final blocks = MemoryBlocks();
      await blocks.createPersonalBlock(personal('x', 'Ocupado', 660, 720));
      if (source == 'classes') classes.failFirstOnly = true;
      if (source == 'blocks') blocks.failFirstOnly = true;
      await mount(tester, classes, blocks, MemoryPreferences(study));
      expect(find.text('Espacio disponible para estudiar'), findsNothing);
      expect(find.textContaining('Disponibilidad no calculada.'), findsWidgets);
      if (source == 'classes') {
        expect(find.text('Actividad personal · Ocupado'), findsOneWidget);
      } else {
        expect(
          find.byKey(const ValueKey('agenda-class-present')),
          findsOneWidget,
        );
      }
    }
  });

  testWidgets('respuesta tardía y salida no actualizan otra sesión',
      (tester) async {
    final old = MemoryClasses()..pending = Completer<List<ScheduleBlock>>();
    final blocks = MemoryBlocks();
    final preferences = MemoryPreferences(study);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeeklyAgendaScreen(
            key: const ValueKey('old'),
            repository: old,
            personalBlockRepository: blocks,
            availabilityService: AvailabilityService(
              preferences: preferences,
              classes: old,
              personalBlocks: blocks,
            ),
            clock: () => monday,
          ),
        ),
      ),
    );
    await tester.pump();
    final fresh = MemoryClasses();
    await mount(tester, fresh, blocks, preferences, key: const ValueKey('new'));
    old.pending!.complete([academic('old', 480, 540)]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda-class-old')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('recarga usa reloj nuevo y actualiza intervalos y total',
      (tester) async {
    var now = DateTime(2026, 11, 30, 8);
    final classes = MemoryClasses();
    final blocks = MemoryBlocks();
    final preferences = MemoryPreferences(study);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeeklyAgendaScreen(
            repository: classes,
            personalBlockRepository: blocks,
            availabilityService: AvailabilityService(
              preferences: preferences,
              classes: classes,
              personalBlocks: blocks,
            ),
            clock: () => now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('960 minutos disponibles para estudiar'), findsWidgets);
    now = DateTime(2026, 11, 30, 8, 30, 1);
    await tester.tap(find.byKey(const ValueKey('refresh-agenda')));
    await tester.pumpAndSettle();
    expect(find.text('929 minutos disponibles para estudiar'), findsOneWidget);
    expect(find.textContaining('08:31–24:00 · 929 minutos'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('agenda-free-2026-11-30-480')),
      findsNothing,
    );
  });

  testWidgets('una reconstrucción no repite las 23 lecturas semanales',
      (tester) async {
    final classes = MemoryClasses();
    final blocks = MemoryBlocks();
    final preferences = MemoryPreferences(study);
    final service = AvailabilityService(
      preferences: preferences,
      classes: classes,
      personalBlocks: blocks,
    );
    final rebuild = ValueNotifier<int>(0);
    addTearDown(rebuild.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<int>(
            valueListenable: rebuild,
            builder: (_, __, ___) => WeeklyAgendaScreen(
              repository: classes,
              personalBlockRepository: blocks,
              availabilityService: service,
              clock: () => monday,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect((preferences.calls, classes.calls, blocks.calls), (7, 8, 8));
    rebuild.value++;
    await tester.pumpAndSettle();
    expect((preferences.calls, classes.calls, blocks.calls), (7, 8, 8));
  });

  testWidgets('regresar de Horario recarga clases y bloqueos modificados',
      (tester) async {
    final auth = MemoryAuth(const AuthUser('user-a'));
    addTearDown(auth.changes.close);
    final classes = MemoryClasses();
    final blocks = MemoryBlocks();
    final preferences = MemoryPreferences(study);
    final service = AvailabilityService(
      preferences: preferences,
      classes: classes,
      personalBlocks: blocks,
    );
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        scheduleBuilder: (_) => Center(
          child: FilledButton(
            onPressed: () async {
              classes.blocks = [academic('changed', 540, 600)];
              await blocks
                  .createPersonalBlock(personal('x', 'Cambio', 660, 720));
            },
            child: const Text('Modificar horario'),
          ),
        ),
        agendaBuilder: (_) => WeeklyAgendaScreen(
          repository: classes,
          personalBlockRepository: blocks,
          availabilityService: service,
          clock: () => monday,
        ),
      ),
    );
    await tester.tap(find.text('Agenda'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda-class-changed')), findsNothing);
    await tester.tap(find.text('Horario semanal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modificar horario'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mi día'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda-class-changed')), findsOneWidget);
    expect(find.text('Actividad personal · Cambio'), findsOneWidget);
    expect(find.text('820 minutos disponibles para estudiar'), findsOneWidget);
  });

  testWidgets('cambio real de usuario descarta una carga pendiente',
      (tester) async {
    final auth = MemoryAuth(const AuthUser('user-a'));
    addTearDown(auth.changes.close);
    final first = MemoryClasses()..pending = Completer<List<ScheduleBlock>>();
    final second = MemoryClasses()..blocks = [academic('second', 540, 600)];
    final blocks = MemoryBlocks();
    final preferences = MemoryPreferences(study);
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        scheduleBuilder: (_) => const SizedBox.shrink(),
        agendaBuilder: (_) {
          final classes = auth.currentUser?.id == 'user-a' ? first : second;
          return WeeklyAgendaScreen(
            repository: classes,
            personalBlockRepository: blocks,
            availabilityService: AvailabilityService(
              preferences: preferences,
              classes: classes,
              personalBlocks: blocks,
            ),
            clock: () => monday,
          );
        },
      ),
    );
    await tester.tap(find.text('Agenda'));
    await tester.pump();
    auth.user = const AuthUser('user-b');
    auth.changes.add(auth.user);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agenda'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda-class-second')), findsOneWidget);
    first.pending!.complete([academic('first', 480, 540)]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda-class-first')), findsNothing);
    expect(find.byKey(const ValueKey('agenda-class-second')), findsOneWidget);
  });

  testWidgets('viewport móvil permite navegar sin desbordar', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(
      tester,
      MemoryClasses(),
      MemoryBlocks(),
      MemoryPreferences(study),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('next-week')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
