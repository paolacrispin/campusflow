import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/features/recommendations/today_dashboard_service.dart';
import 'package:flutter/material.dart';

import 'support/agenda_fixture.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final fixture = AgendaFixture('demo-agenda');
  await fixture.seed();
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
  const _DemoAuth(this.user);
  final String user;

  @override
  AuthUser get currentUser => AuthUser(user);

  @override
  Stream<AuthUser?> get userChanges => const Stream.empty();

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<bool> signUp(String email, String password) async => false;

  @override
  Future<void> signOut() async {}
}
