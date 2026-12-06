import 'dart:async';

import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/design_system/campus_components.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/recommendation_service.dart';
import 'package:dabe_student_planner/domain/repositories/study_preferences_repository.dart';
import 'package:dabe_student_planner/features/profile/profile_screen.dart';
import 'package:dabe_student_planner/features/study_preferences/study_preferences_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/support/agenda_fixture.dart';
import 'widget_test.dart' show FakeAuth;

const _profilePreferences = ValueKey('profile-preferences');
const _signOut = ValueKey('profile-sign-out');
const _save = ValueKey('save-study-preferences');

Future<void> _tap(WidgetTester tester, Finder item) async {
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void _viewport(WidgetTester tester, Size size, {double scale = 1}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

class _DelayedPreferences extends InMemoryStudyPreferencesRepository {
  _DelayedPreferences([super.preferences]);

  Future<StudyPreferences?>? pendingRead;
  Future<StudyPreferences>? pendingWrite;

  @override
  Future<StudyPreferences?> getStudyPreferences() =>
      pendingRead ?? super.getStudyPreferences();

  @override
  Future<StudyPreferences> saveStudyPreferences(StudyPreferences preferences) =>
      pendingWrite ?? super.saveStudyPreferences(preferences);
}

void main() {
  testWidgets('Perfil conserva el destino y permite cerrar sesión al 200 %',
      (tester) async {
    _viewport(tester, const Size(320, 720), scale: 2);
    final auth = FakeAuth(const AuthUser('cuenta-interna-a'));
    addTearDown(auth.changes.close);
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        studyPreferencesRepositoryFactory: (_) =>
            InMemoryStudyPreferencesRepository(const StudyPreferences()),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Tareas'));
    await _tap(tester, find.text('Perfil'));
    expect(find.text('Tu vida universitaria, a tu ritmo.'), findsOneWidget);
    expect(find.text('cuenta-interna-a'), findsNothing);
    await _tap(tester, find.byKey(_profilePreferences));
    expect(find.byType(StudyPreferencesScreen), findsOneWidget);
    final heading = find.text('Horario disponible para estudiar');
    final start = find.byKey(const ValueKey('study-start'));
    expect(tester.getTopLeft(heading).dx, tester.getTopLeft(start).dx);
    await _tap(tester, find.byKey(_save));
    final saved = find.text('Preferencias guardadas.');
    final notice =
        find.ancestor(of: saved, matching: find.byType(CampusNotice));
    expect(tester.getTopLeft(saved).dx - tester.getTopLeft(notice).dx, 16);

    await _back(tester);
    expect(find.byType(ProfileScreen), findsOneWidget);
    await _back(tester);
    expect(find.text('Nueva tarea'), findsOneWidget);

    await _tap(tester, find.text('Perfil'));
    final scroll = find.descendant(
      of: find.byType(ProfileScreen),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(_signOut),
      160,
      scrollable: scroll,
    );
    expect(find.text('Sesión iniciada'), findsOneWidget);
    await _tap(tester, find.byKey(_signOut));
    expect(find.text('Inicia sesión'), findsOneWidget);
    expect(find.byType(ProfileScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cambiar de cuenta retira Perfil y descarta una carga pendiente',
      (tester) async {
    final auth = FakeAuth(const AuthUser('user-a'));
    addTearDown(auth.changes.close);
    final pending = Completer<StudyPreferences?>();
    final old = _DelayedPreferences()..pendingRead = pending.future;
    final current = InMemoryStudyPreferencesRepository(
      const StudyPreferences(
        startMinute: 780,
        endMinute: 1260,
        bufferMinutes: 9,
      ),
    );
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        studyPreferencesRepositoryFactory: (id) =>
            id == 'user-a' ? old : current,
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Perfil'));
    await tester.tap(find.byKey(_profilePreferences));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Cargando preferencias…'), findsOneWidget);

    auth.user = const AuthUser('user-b');
    auth.changes.add(auth.user);
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsNothing);
    expect(find.byType(StudyPreferencesScreen), findsNothing);
    pending.complete(const StudyPreferences(startMinute: 510, endMinute: 930));
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Perfil'));
    await _tap(tester, find.byKey(_profilePreferences));
    final start =
        tester.widget<TextFormField>(find.byKey(const ValueKey('study-start')));
    expect(start.controller!.text, '13:00');
    expect(find.text('08:30'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'al cerrar sesión se descarta la confirmación de un guardado tardío',
      (tester) async {
    final auth = FakeAuth(const AuthUser('user-a'));
    addTearDown(auth.changes.close);
    final pending = Completer<StudyPreferences>();
    final preferences = _DelayedPreferences(const StudyPreferences())
      ..pendingWrite = pending.future;
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        studyPreferencesRepositoryFactory: (_) => preferences,
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Configurar preferencias de estudio'));
    final button = find.byKey(_save);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
    expect(find.text('Guardando…'), findsOneWidget);
    await auth.signOut();
    await tester.pumpAndSettle();
    pending.complete(const StudyPreferences());
    await tester.pumpAndSettle();
    expect(find.text('Inicia sesión'), findsOneWidget);
    expect(find.text('Preferencias guardadas.'), findsNothing);
    expect(find.byType(StudyPreferencesScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'guardar desde Perfil actualiza la disponibilidad y la recomendación',
      (tester) async {
    _viewport(tester, const Size(390, 844));
    final auth = FakeAuth(const AuthUser('user-a'));
    addTearDown(auth.changes.close);
    final data = AgendaFixture('user-a');
    await data.seed();
    await data.preferences.saveStudyPreferences(
      const StudyPreferences(
        startMinute: 600,
        endMinute: 750,
        bufferMinutes: 0,
      ),
    );
    await data.tasks.createTask(
      TaskItem(
        id: '',
        userId: data.user,
        title: 'Preparar una práctica',
        dueAt: data.now.add(const Duration(days: 1)),
        estimatedMinutes: 45,
        remainingMinutes: 45,
      ),
    );
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        clock: () => data.now,
        taskRepositoryFactory: (_) => data.tasks,
        subjectRepositoryFactory: (_, __) => data.subjects,
        studyPreferencesRepositoryFactory: (_) => data.preferences,
        agendaSources: data.sources(),
        recommendationServiceFactory: (_, tasks, __) => RecommendationService(
          tasks: tasks,
          availability: data.availability,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Preparar una práctica'), findsOneWidget);
    await _tap(tester, find.text('Agenda'));
    expect(find.text('1 h 30 min disponibles para estudiar'), findsOneWidget);

    await _tap(tester, find.text('Perfil'));
    await _tap(tester, find.byKey(_profilePreferences));
    final end = find.byKey(const ValueKey('study-end'));
    await tester.enterText(end, '11:15');
    await tester.pumpAndSettle();
    expect((await data.preferences.getStudyPreferences())!.endMinute, 750);
    await _tap(tester, find.byKey(_save));
    expect(find.text('Preferencias guardadas.'), findsOneWidget);
    await _back(tester);
    await _back(tester);
    expect(find.text('0 min disponibles para estudiar'), findsOneWidget);
    await _tap(tester, find.text('Hoy'));
    expect(find.text('Preparar una práctica'), findsNothing);
    expect(find.textContaining('No hay espacios disponibles'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
