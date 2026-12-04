import 'package:dabe_student_planner/data/in_memory_personal_block_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:dabe_student_planner/domain/models.dart' show ScheduleBlock;
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/recommendation_service.dart';
import 'package:dabe_student_planner/domain/repositories/study_preferences_repository.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:dabe_student_planner/features/recommendations/recommendation_decisions_controller.dart';
import 'package:dabe_student_planner/features/recommendations/recommendations_screen.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  const user = 'demo-synthetic';
  final now = DateTime(2026, 12, 4, 10);
  final tasks = InMemoryTaskRepository(user);
  final task = await tasks.createTask(
    TaskItem(
      id: '',
      userId: user,
      title: 'Preparar presentación de ejemplo',
      dueAt: DateTime(2026, 12, 5, 18),
      priority: 3,
      estimatedMinutes: 60,
      remainingMinutes: 60,
    ),
  );
  runApp(
    _Demo(
      service: RecommendationService(
        tasks: tasks,
        availability: AvailabilityService(
          preferences: InMemoryStudyPreferencesRepository(
            const StudyPreferences(
              startMinute: 8 * 60,
              endMinute: 12 * 60,
              minSessionMinutes: 20,
              bufferMinutes: 5,
            ),
          ),
          classes: _EmptySchedule(),
          personalBlocks: InMemoryPersonalBlockRepository(),
        ),
      ),
      decisions: RecommendationDecisionsController(
        InMemoryStudyInteractions([task]).forUser(user),
      ),
      clock: () => now,
    ),
  );
}

class _Demo extends StatefulWidget {
  const _Demo({
    required this.service,
    required this.decisions,
    required this.clock,
  });

  final RecommendationService service;
  final RecommendationDecisionsController decisions;
  final DateTime Function() clock;

  @override
  State<_Demo> createState() => _DemoState();
}

class _DemoState extends State<_Demo> {
  @override
  void dispose() {
    widget.decisions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'CampusFlow · Demostración',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: const Color(0xFF2563EB),
        ),
        home: Scaffold(
          appBar: AppBar(title: const Text('CampusFlow · Demostración')),
          body: RecommendationsScreen(
            service: widget.service,
            decisions: widget.decisions,
            clock: widget.clock,
            onOpenTasks: () {},
            onOpenAgenda: () {},
            onConfigurePreferences: () async {},
          ),
          bottomNavigationBar: const SafeArea(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Datos sintéticos. Las decisiones se guardan solo en memoria.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
}

class _EmptySchedule implements ScheduleRepository {
  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async => [];

  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {
    throw UnsupportedError('Demostración de decisiones');
  }
}
