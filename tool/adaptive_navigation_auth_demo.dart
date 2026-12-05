import 'dart:async';

import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_manual_class_repository.dart';
import 'package:dabe_student_planner/data/in_memory_personal_block_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/data/in_memory_subject_repository.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:dabe_student_planner/domain/models.dart'
    show ScheduleBlock, StudyPreferences;
import 'package:dabe_student_planner/domain/models/manual_class_block.dart';
import 'package:dabe_student_planner/domain/models/personal_block.dart';
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/recommendation_service.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:dabe_student_planner/features/agenda/weekly_agenda_screen.dart';
import 'package:dabe_student_planner/features/schedule/schedule_screen.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  const userId = 'demo-campusflow';
  final today = DateTime(2026, 12, 4, 9, 30);
  final start = DateTime(2026, 11, 30);
  final end = DateTime(2026, 12, 18);
  final taskStore = InMemoryTaskRepository(userId);
  final subjectStore = InMemorySubjectRepository(userId, taskStore);
  final subject = await subjectStore.createSubject(
    Subject(
      id: '',
      userId: userId,
      courseCode: 'IS101',
      groupCode: 'A',
      name: 'Ingeniería de Software',
    ),
  );
  await taskStore.createTask(
    TaskItem(
      id: '',
      userId: userId,
      title: 'Preparar la presentación',
      subjectId: subject.id,
      dueAt: today.add(const Duration(days: 1)),
      priority: 3,
      estimatedMinutes: 90,
      remainingMinutes: 60,
    ),
  );

  final manual = InMemoryManualClassRepository();
  final savedClass = await manual.createManualClass(
    ManualClassBlock(
      subjectId: subject.id,
      weekday: today.weekday,
      startMinute: 11 * 60,
      endMinute: 12 * 60 + 30,
      room: 'E-101',
      validFrom: start,
      validUntil: end,
    ),
  );
  subjectStore.scheduleSubjectIds.add(savedClass.subjectId);

  final personal = InMemoryPersonalBlockRepository();
  await personal.createPersonalBlock(
    PersonalBlock(
      title: 'Entrenamiento',
      weekday: today.weekday,
      startMinute: 15 * 60,
      endMinute: 16 * 60,
      validFrom: start,
      validUntil: end,
    ),
  );
  final prefs = InMemoryStudyPreferencesRepository(
    const StudyPreferences(startMinute: 8 * 60, endMinute: 18 * 60),
  );
  final schedule = _DemoSchedule(manual, subjectStore);
  final availability = AvailabilityService(
    preferences: prefs,
    classes: schedule,
    personalBlocks: personal,
  );

  runApp(
    StudentPlannerApp(
      repository: _DemoAuth(userId),
      clock: () => today,
      taskRepositoryFactory: (_) => taskStore,
      subjectRepositoryFactory: (_, __) => subjectStore,
      studyPreferencesRepositoryFactory: (_) => prefs,
      recommendationServiceFactory: (_, tasks, __) =>
          RecommendationService(tasks: tasks, availability: availability),
      agendaBuilder: (_) => WeeklyAgendaScreen(
        repository: schedule,
        personalBlockRepository: personal,
        availabilityService: availability,
        today: today,
      ),
      scheduleBuilder: (_) => ScheduleScreen(
        repository: schedule,
        loadSavedBlocks: schedule.savedBlocks,
        manualClassRepository: manual,
        personalBlockRepository: personal,
        subjectRepository: subjectStore,
      ),
    ),
  );
}

class _DemoAuth implements AuthRepository {
  _DemoAuth(this.userId);

  final String userId;
  final _changes = StreamController<AuthUser?>.broadcast();
  AuthUser? _user;

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> get userChanges => _changes.stream;

  @override
  Future<void> signIn(String email, String password) async {
    _user = AuthUser(userId);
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

class _DemoSchedule implements ScheduleRepository {
  _DemoSchedule(this.manual, this.subjects);

  final InMemoryManualClassRepository manual;
  final InMemorySubjectRepository subjects;
  List<ScheduleBlock> _imports = [];
  List<Map<String, Object?>> _summary = [];

  Future<List<Map<String, Object?>>> savedBlocks() async => _summary;

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async {
    final subjectCodes = {
      for (final subject in await subjects.getSubjects())
        subject.id: subject.courseCode,
    };
    return [
      ..._imports,
      for (final block in await manual.getManualClasses())
        ScheduleBlock(
          id: block.id,
          subjectCode: subjectCodes[block.subjectId] ?? '',
          weekday: block.weekday,
          startMinute: block.startMinute,
          endMinute: block.endMinute,
          validFrom: block.validFrom,
          validUntil: block.validUntil,
        ),
    ];
  }

  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {
    final names = {for (final subject in subjects) subject.key: subject.name};
    _summary = [
      for (final block in blocks)
        {
          'source': 'pdf_upsa',
          'subjects': <String, dynamic>{
            'name': names[block.subjectKey] ?? block.code,
          },
          'weekday': block.weekday,
          'start_minute': block.startMinute,
          'end_minute': block.endMinute,
          'room': block.room,
        },
    ];
    _imports = [
      for (final (index, block) in blocks.indexed)
        ScheduleBlock(
          id: 'pdf-demo-$index',
          subjectCode: block.code,
          weekday: block.weekday,
          startMinute: block.startMinute,
          endMinute: block.endMinute,
          validFrom: validFrom,
          validUntil: validUntil,
        ),
    ];
  }
}
