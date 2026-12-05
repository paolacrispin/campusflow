import 'package:flutter/material.dart';

import 'data/in_memory_task_repository.dart';
import 'data/in_memory_subject_repository.dart';
import 'data/in_memory_study_preferences_repository.dart';
import 'domain/auth_repository.dart';
import 'domain/recommendation_service.dart';
import 'domain/models/recommendation_interaction.dart';
import 'domain/models/task_item.dart';
import 'domain/repositories/study_session_repository.dart';
import 'domain/repositories/recommendation_interaction_repositories.dart';
import 'domain/repositories/task_repository.dart';
import 'domain/repositories/subject_repository.dart';
import 'domain/repositories/study_preferences_repository.dart';
import 'features/auth/auth_gate.dart';
import 'features/study_progress/study_progress_controller.dart';
import 'features/study_progress/study_progress_screen.dart';
import 'features/tasks/tasks_controller.dart';
import 'features/tasks/tasks_screen.dart';
import 'features/subjects/subjects_controller.dart';
import 'features/subjects/subjects_screen.dart';
import 'features/study_preferences/study_preferences_screen.dart';
import 'features/recommendations/recommendation_decisions_controller.dart';
import 'features/recommendations/recommendation_feedback_controller.dart';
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
  final StudySessionRepository Function(String userId)?
      studySessionRepositoryFactory;
  final RecommendationFeedbackRepository Function(String userId)?
      recommendationFeedbackRepositoryFactory;
  final DateTime Function()? clock;
  const StudentPlannerApp({
    super.key,
    required this.repository,
    required this.scheduleBuilder,
    this.agendaBuilder,
    this.recommendationServiceFactory,
    this.recommendationDecisionRepositoryFactory,
    this.studySessionRepositoryFactory,
    this.recommendationFeedbackRepositoryFactory,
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
            studySessionRepositoryFactory: studySessionRepositoryFactory,
            recommendationFeedbackRepositoryFactory:
                recommendationFeedbackRepositoryFactory,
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
  final RecommendationFeedbackRepository Function(String userId)?
      recommendationFeedbackRepositoryFactory;
  final StudySessionRepository Function(String userId)?
      studySessionRepositoryFactory;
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
    this.studySessionRepositoryFactory,
    this.recommendationFeedbackRepositoryFactory,
    this.clock,
  });

  @override
  State<StarterHome> createState() => _StarterHomeState();
}

class _StarterHomeState extends State<StarterHome> {
  int selectedIndex = 0;
  RecommendationDecisionsController? _decisions;
  RecommendationFeedbackController? _feedback;
  StudyProgressController? _study;
  bool _showStudy = false;
  late final TasksController _tasks = TasksController(widget.taskRepository);
  late final SubjectsController _subjects = SubjectsController(
    widget.subjectRepository,
  );

  @override
  void initState() {
    super.initState();
    final userId = widget.userId;
    bool isSessionCurrent() => widget.authRepository.currentUser?.id == userId;
    final feedback =
        widget.recommendationFeedbackRepositoryFactory?.call(userId);
    if (feedback != null) {
      _feedback = RecommendationFeedbackController(
        feedback,
        isSessionCurrent: isSessionCurrent,
      );
    }
    final sessions = widget.studySessionRepositoryFactory?.call(userId);
    if (sessions != null) {
      _study = StudyProgressController(
        tasks: widget.taskRepository,
        sessions: sessions,
        userId: userId,
        isSessionCurrent: isSessionCurrent,
      );
    }
    final repo =
        widget.recommendationDecisionRepositoryFactory?.call(widget.userId);
    if (repo != null) {
      _decisions = RecommendationDecisionsController(
        repo,
        isSessionCurrent: isSessionCurrent,
      );
    }
  }

  @override
  void dispose() {
    _study?.dispose();
    _decisions?.dispose();
    _feedback?.dispose();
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

  void _openTaskStudy(TaskItem task) {
    final study = _study;
    if (study?.canOpen != true ||
        task.isCompleted ||
        task.remainingMinutes == 0) {
      return;
    }
    study!.openTask(task);
    setState(() => _showStudy = true);
  }

  void _openLinkedStudy(RecommendationDecision decision, String title) {
    final study = _study;
    if (study?.canOpen != true ||
        decision.value != RecommendationDecisionValue.accepted) {
      return;
    }
    study!.openRecommendation(decision, title);
    setState(() => _showStudy = true);
  }

  @override
  Widget build(BuildContext context) {
    final study = _study;
    if (study == null) return _buildHome(context);
    return ListenableBuilder(
      listenable: study,
      builder: (context, _) => _buildHome(context),
    );
  }

  Widget _buildHome(BuildContext context) {
    final study = _study;
    final page = _tabBody(context, study);
    return Scaffold(
      appBar: AppBar(title: const Text('DABE · Student Planner')),
      body: _showStudy && study != null
          ? StudyProgressScreen(
              controller: study,
              clock: widget.clock ?? DateTime.now,
              onBack: () {
                study.clearResolved();
                setState(() => _showStudy = false);
              },
            )
          : study != null && (study.hasUnresolvedWrite || study.receipt != null)
              ? Column(
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(() => _showStudy = true),
                      icon: const Icon(Icons.history),
                      label: Text(
                        study.hasUnresolvedWrite
                            ? 'Ver registro de estudio'
                            : 'Ver avance registrado',
                      ),
                    ),
                    Expanded(child: page),
                  ],
                )
              : page,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) => setState(() {
          _showStudy = false;
          selectedIndex = index;
        }),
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

  Widget _tabBody(BuildContext context, StudyProgressController? study) =>
      selectedIndex == 4
          ? (widget.agendaBuilder?.call(context) ??
              const Center(child: Text('Agenda no disponible.')))
          : selectedIndex == 3
              ? widget.scheduleBuilder(context)
              : selectedIndex == 2
                  ? SubjectsScreen(controller: _subjects, userId: widget.userId)
                  : selectedIndex == 1
                      ? TasksScreen(
                          controller: _tasks,
                          refreshVersion: study?.taskRefreshVersion ?? 0,
                          onRecordStudy:
                              study?.canOpen == true ? _openTaskStudy : null,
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
                              key: ValueKey(study?.taskRefreshVersion ?? 0),
                              service: widget.recommendationService!,
                              onRecordStudy: study?.canOpen == true
                                  ? _openLinkedStudy
                                  : null,
                              decisions: _decisions,
                              feedback: _feedback,
                              clock: widget.clock ?? DateTime.now,
                              onOpenTasks: () =>
                                  setState(() => selectedIndex = 1),
                              onOpenAgenda: () =>
                                  setState(() => selectedIndex = 4),
                              onConfigurePreferences: _configurePreferences,
                            );
}
