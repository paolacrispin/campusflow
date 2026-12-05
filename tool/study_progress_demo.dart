import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_personal_block_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:dabe_student_planner/domain/models.dart'
    show ScheduleBlock, StudyPreferences;
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/recommendation_service.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:flutter/material.dart';

import 'support/study_progress_fixture.dart';

void main() => runStudyInteractionsDemo();

void runStudyInteractionsDemo({bool enableFeedback = false}) {
  final user = enableFeedback ? 'demo-hu12' : 'demo-hu11';
  final now = DateTime(2026, 12, 4, 10);
  final fixture = [
    TaskItem(
      id: 'demo-presentation',
      userId: user,
      title: 'Ejemplo: preparar presentación',
      dueAt: now.add(const Duration(days: 1)),
      priority: 3,
      estimatedMinutes: enableFeedback ? 140 : 90,
      remainingMinutes: enableFeedback ? 120 : 60,
    ),
    TaskItem(
      id: 'demo-reading',
      userId: user,
      title: 'Ejemplo: repasar lecturas',
      dueAt: now.add(const Duration(days: 3)),
      estimatedMinutes: 45,
      remainingMinutes: 25,
    ),
  ];
  final interactions = InMemoryStudyInteractions(fixture).forUser(user);
  final tasks =
      FixtureStudyTasks(interactions, fixture.map((task) => task.id).toList());
  runApp(
    StudentPlannerApp(
      repository: _DemoAuth(user),
      clock: () => now,
      taskRepositoryFactory: (_) => tasks,
      recommendationDecisionRepositoryFactory: (_) => interactions,
      studySessionRepositoryFactory: (_) => interactions,
      recommendationFeedbackRepositoryFactory:
          enableFeedback ? (_) => interactions : null,
      studyPreferencesRepositoryFactory: (_) =>
          InMemoryStudyPreferencesRepository(
        const StudyPreferences(startMinute: 8 * 60, endMinute: 12 * 60),
      ),
      recommendationServiceFactory: (_, tasks, preferences) =>
          RecommendationService(
        tasks: tasks,
        availability: AvailabilityService(
          preferences: preferences,
          classes: _DemoSchedule(),
          personalBlocks: InMemoryPersonalBlockRepository(),
        ),
      ),
      scheduleBuilder: (_) => Center(
        child: Text(
          'Demostración ${enableFeedback ? 'HU-12' : 'HU-11'} · Datos sintéticos en memoria',
        ),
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

class _DemoSchedule implements ScheduleRepository {
  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async => [];

  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {
    throw UnsupportedError('Demostración de estudio');
  }
}
