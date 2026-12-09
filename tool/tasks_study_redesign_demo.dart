import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_personal_block_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/data/in_memory_subject_repository.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:dabe_student_planner/domain/models.dart'
    show ScheduleBlock, StudyPreferences;
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:dabe_student_planner/features/recommendations/today_dashboard_service.dart';
import 'package:flutter/material.dart';

const _user = 'demo-tareas';
final _today = DateTime(2026, 12, 4, 10);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final rows = <(String, String), TaskItem>{};
  final deleted = <(String, String)>{};
  final tasks = InMemoryTaskRepository.shared(_user, rows, deleted);
  final subjects = InMemorySubjectRepository(_user, tasks);

  Future<Subject> subject(String code, String name) => subjects.createSubject(
        Subject(
          id: '',
          userId: _user,
          courseCode: code,
          groupCode: 'A',
          name: name,
        ),
      );
  final design = await subject('DIS201', 'Diseño de interfaces');
  final maths = await subject('MAT202', 'Álgebra aplicada');

  Future<TaskItem> task({
    required String title,
    required Subject subject,
    required int days,
    required int estimate,
    required int remaining,
    int priority = 2,
    String status = 'pending',
  }) =>
      tasks.createTask(
        TaskItem(
          id: '',
          userId: _user,
          subjectId: subject.id,
          title: title,
          dueAt: _today.add(Duration(days: days)),
          priority: priority,
          estimatedMinutes: estimate,
          remainingMinutes: remaining,
          status: status,
        ),
      );

  await task(
    title: 'Preparar la presentación del proyecto',
    subject: design,
    days: 1,
    estimate: 90,
    remaining: 45,
    priority: 3,
  );
  await task(
    title: 'Resolver la guía de ejercicios',
    subject: maths,
    days: 2,
    estimate: 60,
    remaining: 25,
  );
  await task(
    title: 'Entregar el boceto de la portada',
    subject: design,
    days: 3,
    estimate: 45,
    remaining: 0,
    priority: 1,
  );
  await task(
    title: 'Repasar sistemas de ecuaciones',
    subject: maths,
    days: 4,
    estimate: 30,
    remaining: 0,
    status: 'done',
  );
  final sessions =
      InMemoryStudyInteractions.sharedTasks(rows, deleted).forUser(_user);
  runApp(
    StudentPlannerApp(
      repository: const _DemoAuth(),
      clock: () => _today,
      taskRepositoryFactory: (_) => tasks,
      subjectRepositoryFactory: (_, __) => subjects,
      studySessionRepositoryFactory: (_) => sessions,
      studyPreferencesRepositoryFactory: (_) =>
          InMemoryStudyPreferencesRepository(
        const StudyPreferences(startMinute: 8 * 60, endMinute: 13 * 60),
      ),
      recommendationServiceFactory: (_, tasks, preferences) =>
          TodayDashboardService(
        tasks: tasks,
        subjects: subjects,
        availability: AvailabilityService(
          preferences: preferences,
          classes: const _DemoSchedule(),
          personalBlocks: InMemoryPersonalBlockRepository(),
        ),
      ),
      scheduleBuilder: (_) =>
          const Center(child: Text('Demo de Tareas · Datos sintéticos')),
    ),
  );
}

class _DemoAuth implements AuthRepository {
  const _DemoAuth();

  @override
  AuthUser get currentUser => const AuthUser(_user);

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
  const _DemoSchedule();

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async => [];

  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {
    throw UnsupportedError('Importación fuera de esta demostración.');
  }
}
