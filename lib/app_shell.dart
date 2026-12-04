import 'package:flutter/material.dart';

import 'data/in_memory_task_repository.dart';
import 'data/in_memory_subject_repository.dart';
import 'data/in_memory_study_preferences_repository.dart';
import 'domain/auth_repository.dart';
import 'domain/recommendation_service.dart';
import 'domain/repositories/recommendation_interaction_repositories.dart';
import 'domain/repositories/task_repository.dart';
import 'domain/repositories/subject_repository.dart';
import 'domain/repositories/study_preferences_repository.dart';
import 'features/auth/auth_gate.dart';
import 'features/tasks/tasks_controller.dart';
import 'features/tasks/tasks_screen.dart';
import 'features/subjects/subjects_controller.dart';
import 'features/subjects/subjects_screen.dart';
import 'features/study_preferences/study_preferences_screen.dart';
import 'features/recommendations/recommendation_decisions_controller.dart';
import 'features/recommendations/recommendations_screen.dart';

class StudentPlannerApp extends StatelessWidget {
  final AuthRepository repository;
  final TaskRepository Function(String userId)? taskRepositoryFactory;
  final SubjectRepository Function(String userId, TaskRepository tasks)?
      subjectRepositoryFactory;
  final StudyPreferencesRepository Function(String userId)?
      studyPreferencesRepositoryFactory;
  final WidgetBuilder scheduleBuilder;
  final WidgetBuilder? agendaBuilder;
  final RecommendationService Function(
    String userId,
    TaskRepository tasks,
    StudyPreferencesRepository preferences,
  )? recommendationServiceFactory;
  final RecommendationDecisionRepository Function(String userId)?
      recommendationDecisionRepositoryFactory;
  final DateTime Function()? clock;
  const StudentPlannerApp({
    super.key,
    required this.repository,
    required this.scheduleBuilder,
    this.agendaBuilder,
    this.recommendationServiceFactory,
    this.recommendationDecisionRepositoryFactory,
    this.clock,
    this.taskRepositoryFactory,
    this.subjectRepositoryFactory,
    this.studyPreferencesRepositoryFactory,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DABE · Organizador universitario',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF2563EB),
      ),
      home: AuthGate(
        repository: repository,
        signedInBuilder: (_) {
          final userId = repository.currentUser!.id;
          final tasks = (taskRepositoryFactory ?? InMemoryTaskRepository.new)(
            userId,
          );
          final preferences = (studyPreferencesRepositoryFactory ??
              (_) => InMemoryStudyPreferencesRepository())(userId);
          return StarterHome(
            key: ValueKey(userId),
            userId: userId,
            authRepository: repository,
            scheduleBuilder: scheduleBuilder,
            agendaBuilder: agendaBuilder,
            recommendationService: recommendationServiceFactory?.call(
              userId,
              tasks,
              preferences,
            ),
            recommendationDecisionRepositoryFactory:
                recommendationDecisionRepositoryFactory,
            clock: clock,
            taskRepository: tasks,
            subjectRepository: (subjectRepositoryFactory ??
                (String id, TaskRepository tasks) =>
                    InMemorySubjectRepository(id, tasks))(userId, tasks),
            studyPreferencesRepository: preferences,
          );
        },
      ),
    );
  }
}

class StarterHome extends StatefulWidget {
  final String userId;
  final AuthRepository authRepository;
  final TaskRepository taskRepository;
  final SubjectRepository subjectRepository;
  final StudyPreferencesRepository studyPreferencesRepository;
  final WidgetBuilder scheduleBuilder;
  final WidgetBuilder? agendaBuilder;
  final RecommendationService? recommendationService;
  final RecommendationDecisionRepository Function(String userId)?
      recommendationDecisionRepositoryFactory;
  final DateTime Function()? clock;
  const StarterHome({
    super.key,
    required this.userId,
    required this.authRepository,
    required this.taskRepository,
    required this.subjectRepository,
    required this.studyPreferencesRepository,
    required this.scheduleBuilder,
    this.agendaBuilder,
    this.recommendationService,
    this.recommendationDecisionRepositoryFactory,
    this.clock,
  });

  @override
  State<StarterHome> createState() => _StarterHomeState();
}

class _StarterHomeState extends State<StarterHome> {
  int selectedIndex = 0;
  RecommendationDecisionsController? _decisions;
  late final TasksController _tasks = TasksController(widget.taskRepository);
  late final SubjectsController _subjects = SubjectsController(
    widget.subjectRepository,
  );

  @override
  void initState() {
    super.initState();
    final repo =
        widget.recommendationDecisionRepositoryFactory?.call(widget.userId);
    if (repo != null) {
      final userId = widget.userId;
      _decisions = RecommendationDecisionsController(
        repo,
        isSessionCurrent: () => widget.authRepository.currentUser?.id == userId,
      );
    }
  }

  @override
  void dispose() {
    _decisions?.dispose();
    _tasks.dispose();
    _subjects.dispose();
    super.dispose();
  }

  Future<void> _configurePreferences() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudyPreferencesScreen(
          repository: widget.studyPreferencesRepository,
          authRepository: widget.authRepository,
          userId: widget.userId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('DABE · Student Planner')),
      body: selectedIndex == 4
          ? (widget.agendaBuilder?.call(context) ??
              const Center(child: Text('Agenda no disponible.')))
          : selectedIndex == 3
              ? widget.scheduleBuilder(context)
              : selectedIndex == 2
                  ? SubjectsScreen(controller: _subjects, userId: widget.userId)
                  : selectedIndex == 1
                      ? TasksScreen(
                          controller: _tasks,
                          userId: widget.userId,
                          subjectRepository: widget.subjectRepository,
                        )
                      : widget.recommendationService == null
                          ? Center(
                              child: TextButton.icon(
                                onPressed: _configurePreferences,
                                icon: const Icon(Icons.tune),
                                label: const Text(
                                  'Configurar preferencias de estudio',
                                ),
                              ),
                            )
                          : RecommendationsScreen(
                              service: widget.recommendationService!,
                              decisions: _decisions,
                              clock: widget.clock ?? DateTime.now,
                              onOpenTasks: () =>
                                  setState(() => selectedIndex = 1),
                              onOpenAgenda: () =>
                                  setState(() => selectedIndex = 4),
                              onConfigurePreferences: _configurePreferences,
                            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) => setState(() => selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today_outlined), label: 'Hoy'),
          NavigationDestination(icon: Icon(Icons.checklist), label: 'Tareas'),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            label: 'Materias',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            label: 'Horario',
          ),
          NavigationDestination(
            icon: Icon(Icons.view_week_outlined),
            label: 'Agenda',
          ),
        ],
      ),
    );
  }
}
