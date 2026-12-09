import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_personal_block_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/data/in_memory_subject_repository.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:dabe_student_planner/domain/models.dart'
    show ScheduleBlock, StudyPreferences;
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/recommendation_service.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:dabe_student_planner/features/recommendations/today_dashboard_service.dart';
import 'package:flutter/material.dart';

import 'package:dabe_student_planner/data/in_memory_task_repository.dart';

void main() => runStudyInteractionsDemo();

Future<void> runStudyInteractionsDemo({
  bool enableFeedback = false,
  bool showTodayDashboard = false,
}) async {
  final user = enableFeedback ? 'demo-hu12' : 'demo-hu11';
  final now = DateTime(2026, 12, 4, 10);
  final fixture = [
    TaskItem(
      id: 'demo-presentation',
      userId: user,
      subjectId: showTodayDashboard ? 'local-subject-1' : null,
      title: showTodayDashboard
          ? 'Preparar la presentación del proyecto'
          : 'Ejemplo: preparar presentación',
      dueAt: now.add(const Duration(days: 1)),
      priority: 3,
      estimatedMinutes: enableFeedback ? 140 : 90,
      remainingMinutes: enableFeedback ? 120 : 60,
    ),
    TaskItem(
      id: 'demo-reading',
      userId: user,
      title: showTodayDashboard
          ? 'Repasar lecturas de la semana'
          : 'Ejemplo: repasar lecturas',
      dueAt: now.add(const Duration(days: 3)),
      estimatedMinutes: 45,
      remainingMinutes: 25,
    ),
    if (showTodayDashboard)
      TaskItem(
        id: 'demo-exercises',
        userId: user,
        title: 'Resolver la guía de ejercicios',
        dueAt: now.add(const Duration(days: 2)),
        priority: 1,
        estimatedMinutes: 75,
        remainingMinutes: 50,
      ),
  ];
  final rows = {for (final task in fixture) (task.userId, task.id): task};
  final deleted = <(String, String)>{};
  final tasks = InMemoryTaskRepository.shared(user, rows, deleted);
  final interactions =
      InMemoryStudyInteractions.sharedTasks(rows, deleted).forUser(user);
  final subjects = InMemorySubjectRepository(user, tasks);
  if (showTodayDashboard) {
    WidgetsFlutterBinding.ensureInitialized();
    await subjects.createSubject(
      Subject(
        id: '',
        userId: user,
        courseCode: 'IS101',
        groupCode: 'A',
        name: 'Ingeniería de Software',
      ),
    );
  }
  runApp(
    StudentPlannerApp(
      repository: _DemoAuth(user),
      clock: () => now,
      taskRepositoryFactory: (_) => tasks,
      subjectRepositoryFactory: (_, __) => subjects,
      recommendationDecisionRepositoryFactory: (_) => interactions,
      studySessionRepositoryFactory: (_) => interactions,
      recommendationFeedbackRepositoryFactory:
          enableFeedback ? (_) => interactions : null,
      studyPreferencesRepositoryFactory: (_) =>
          InMemoryStudyPreferencesRepository(
        StudyPreferences(
          startMinute: 8 * 60,
          endMinute: (showTodayDashboard ? 13 : 12) * 60,
        ),
      ),
      recommendationServiceFactory: (_, tasks, preferences) {
        final availability = AvailabilityService(
          preferences: preferences,
          classes: _DemoSchedule(
            showTodayDashboard
                ? [
                    ScheduleBlock(
                      id: 'demo-class',
                      subjectCode: 'IS101',
                      weekday: now.weekday,
                      startMinute: 11 * 60 + 35,
                      endMinute: 11 * 60 + 45,
                    ),
                  ]
                : [],
          ),
          personalBlocks: InMemoryPersonalBlockRepository(),
        );
        return showTodayDashboard
            ? TodayDashboardService(
                tasks: tasks,
                availability: availability,
                subjects: subjects,
              )
            : RecommendationService(tasks: tasks, availability: availability);
      },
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
  const _DemoSchedule(this.blocks);

  final List<ScheduleBlock> blocks;

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async =>
      blocks;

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
