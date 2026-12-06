import 'dart:async';

import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/features/recommendations/today_dashboard_service.dart';
import 'package:flutter/material.dart';

import 'support/agenda_fixture.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final fixture = AgendaFixture('demo-perfil');
  await fixture.seed();
  await fixture.tasks.createTask(
    TaskItem(
      id: '',
      userId: fixture.user,
      title: 'Preparar práctica de Matemáticas II',
      dueAt: fixture.now.add(const Duration(days: 2)),
      estimatedMinutes: 45,
      remainingMinutes: 45,
    ),
  );

  runApp(
    StudentPlannerApp(
      repository: _DemoAuth(fixture.user),
      clock: () => fixture.now,
      taskRepositoryFactory: (_) => fixture.tasks,
      subjectRepositoryFactory: (_, __) => fixture.subjects,
      studyPreferencesRepositoryFactory: (_) => fixture.preferences,
      agendaSources: fixture.sources(),
      recommendationServiceFactory: (_, tasks, __) => TodayDashboardService(
        tasks: tasks,
        availability: fixture.availability,
        subjects: fixture.subjects,
      ),
    ),
  );
}

class _DemoAuth implements AuthRepository {
  _DemoAuth(String id)
      : _demo = AuthUser(id),
        _user = AuthUser(id);

  final AuthUser _demo;
  final _changes = StreamController<AuthUser?>.broadcast();
  AuthUser? _user;

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> get userChanges => _changes.stream;

  @override
  Future<void> signIn(String email, String password) async {
    _user = _demo;
    _changes.add(_user);
  }

  @override
  Future<bool> signUp(String email, String password) async {
    await signIn(email, password);
    return false;
  }

  @override
  Future<void> signOut() async {
    _user = null;
    _changes.add(null);
  }
}
