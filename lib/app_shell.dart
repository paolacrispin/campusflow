import 'package:flutter/material.dart';

import 'data/in_memory_task_repository.dart';
import 'data/in_memory_subject_repository.dart';
import 'data/in_memory_study_preferences_repository.dart';
import 'design_system/campus_theme.dart';
import 'design_system/campus_tokens.dart';
import 'domain/auth_repository.dart';
import 'domain/recommendation_service.dart';
import 'domain/models/recommendation_interaction.dart';
import 'domain/models/task_item.dart';
import 'domain/repositories/study_session_repository.dart';
import 'domain/repositories/recommendation_interaction_repositories.dart';
import 'domain/repositories/task_repository.dart';
import 'domain/repositories/subject_repository.dart';
import 'domain/repositories/study_preferences_repository.dart';
import 'features/agenda/unified_agenda_screen.dart';
import 'features/auth/auth_gate.dart';
import 'features/navigation/campus_navigation.dart';
import 'features/profile/profile_screen.dart';
import 'features/schedule/schedule_visibility.dart';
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
  final WidgetBuilder? scheduleBuilder;
  final WidgetBuilder? agendaBuilder;
  final AgendaSources? agendaSources;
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
    this.scheduleBuilder,
    this.agendaBuilder,
    this.agendaSources,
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
      title: 'CampusFlow',
      debugShowCheckedModeBanner: false,
      theme: CampusTheme.light,
      home: AuthGate(
        repository: repository,
        signedInBuilder: (_, user, onSignOut) {
          final userId = user.id;
          final tasks = (taskRepositoryFactory ?? InMemoryTaskRepository.new)(
            userId,
          );
          final preferences = (studyPreferencesRepositoryFactory ??
              (_) => InMemoryStudyPreferencesRepository())(userId);
          return StarterHome(
            userId: userId,
            onSignOut: onSignOut,
            authRepository: repository,
            scheduleBuilder: scheduleBuilder,
            agendaBuilder: agendaBuilder,
            agendaSources: agendaSources,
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
  final VoidCallback? onSignOut;
  final TaskRepository taskRepository;
  final SubjectRepository subjectRepository;
  final StudyPreferencesRepository studyPreferencesRepository;
  final WidgetBuilder? scheduleBuilder;
  final WidgetBuilder? agendaBuilder;
  final AgendaSources? agendaSources;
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
    required this.onSignOut,
    required this.taskRepository,
    required this.subjectRepository,
    required this.studyPreferencesRepository,
    this.scheduleBuilder,
    this.agendaBuilder,
    this.agendaSources,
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
  var _destination = CampusDestination.today;
  var _agendaView = AgendaView.day;
  final _history = <(CampusDestination, AgendaView)>[];
  bool _scheduleOpened = false;
  bool _unifiedAgendaOpened = false;
  int _preferencesRevision = 0;
  final _settingsRoutes = <Route<void>>[];
  bool _preferencesOpen = false;
  RecommendationDecisionsController? _decisions;
  RecommendationFeedbackController? _feedback;
  StudyProgressController? _study;
  bool _showStudy = false;
  late final TasksController _tasks = TasksController(
    widget.taskRepository,
    isSessionCurrent: _isSessionCurrent,
  );
  late final SubjectsController _subjects = SubjectsController(
    widget.subjectRepository,
    tasks: widget.taskRepository,
    isSessionCurrent: () =>
        widget.authRepository.currentUser?.id == widget.userId,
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
    final routes = _settingsRoutes.reversed.toList();
    if (routes.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final route in routes) {
          final navigator = route.navigator;
          if (navigator != null && navigator.mounted && route.isActive) {
            navigator.removeRoute(route);
          }
        }
      });
    }
    _study?.dispose();
    _decisions?.dispose();
    _feedback?.dispose();
    _tasks.dispose();
    _subjects.dispose();
    super.dispose();
  }

  bool _isSessionCurrent() =>
      mounted && widget.authRepository.currentUser?.id == widget.userId;

  Future<void> _openSettings(WidgetBuilder builder) async {
    if (!_isSessionCurrent()) return;
    final route = MaterialPageRoute<void>(
      builder: (_) => ScaffoldMessenger(child: Builder(builder: builder)),
    );
    _settingsRoutes.add(route);
    try {
      await Navigator.of(context).push(route);
    } finally {
      _settingsRoutes.remove(route);
    }
  }

  Future<void> _openProfile() async {
    if (_settingsRoutes.isNotEmpty) return;
    await _openSettings(
      (context) => ProfileScreen(
        onPreferences: _openPreferences,
        onSignOut: widget.onSignOut == null
            ? null
            : () {
                if (!_isSessionCurrent()) return;
                final onSignOut = widget.onSignOut;
                if (onSignOut == null) return;
                Navigator.of(context).pop();
                onSignOut();
              },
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

  void _navigate(CampusDestination destination, {AgendaView? agendaView}) {
    final view = agendaView ?? _agendaView;
    if (destination == _destination && view == _agendaView && !_showStudy) {
      return;
    }
    if (destination != _destination || view != _agendaView) {
      _history.add((_destination, _agendaView));
    }
    setState(() {
      _destination = destination;
      _agendaView = view;
      if (destination == CampusDestination.agenda) {
        if (widget.agendaSources != null) {
          _unifiedAgendaOpened = true;
        } else if (view == AgendaView.week) {
          _scheduleOpened = true;
        }
      }
      _showStudy = false;
    });
  }

  void _closeStudy() {
    _study?.clearResolved();
    setState(() => _showStudy = false);
  }

  void _goBack() {
    if (_showStudy) {
      _closeStudy();
    } else if (_history.isNotEmpty) {
      setState(() {
        final (destination, agendaView) = _history.removeLast();
        _destination = destination;
        _agendaView = agendaView;
      });
    }
  }

  Future<void> _openPreferences() async {
    if (_preferencesOpen || !_isSessionCurrent()) return;
    _preferencesOpen = true;
    try {
      await _openSettings(
        (_) => StudyPreferencesScreen(
          repository: widget.studyPreferencesRepository,
          authRepository: widget.authRepository,
          userId: widget.userId,
          onSaved: () {
            if (_isSessionCurrent()) setState(() => _preferencesRevision++);
          },
        ),
      );
    } finally {
      _preferencesOpen = false;
    }
  }

  Widget _buildHome(BuildContext context) {
    final study = _study;
    final useRail =
        CampusBreakpoints.ofWidth(MediaQuery.sizeOf(context).width) ==
            CampusLayout.desktop;
    final navigation = CampusNavigation(
      selected: _destination,
      onSelected: _navigate,
      useRail: useRail,
    );
    final showAgenda = !_showStudy && _destination == CampusDestination.agenda;
    final agendaSources = widget.agendaSources;
    final showUnified = showAgenda && agendaSources != null;
    final showWeekly =
        showAgenda && agendaSources == null && _agendaView == AgendaView.week;

    return PopScope<void>(
      canPop: !_showStudy && _history.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        appBar: CampusHeader(onOpenProfile: _openProfile),
        body: SafeArea(
          top: false,
          bottom: useRail,
          child: Row(
            children: [
              if (useRail) navigation,
              Expanded(
                key: const ValueKey('campus-destination-content'),
                child: Column(
                  children: [
                    if (!_showStudy &&
                        study != null &&
                        (study.hasUnresolvedWrite || study.receipt != null))
                      TextButton.icon(
                        onPressed: () => setState(() => _showStudy = true),
                        icon: const Icon(Icons.history),
                        label: Text(
                          study.hasUnresolvedWrite
                              ? 'Ver registro de estudio'
                              : 'Ver avance registrado',
                        ),
                      ),
                    if (showAgenda && agendaSources == null)
                      SizedBox(
                        width: double.infinity,
                        child: AgendaViewPicker(
                          selected: _agendaView,
                          onSelected: (view) => _navigate(
                            CampusDestination.agenda,
                            agendaView: view,
                          ),
                          onPreferences: _openPreferences,
                        ),
                      ),
                    Expanded(
                      key: const ValueKey('campus-destination-page'),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (!showWeekly && !showUnified)
                            KeyedSubtree(
                              key: const ValueKey('selected-campus-page'),
                              child: _showStudy && study != null
                                  ? StudyProgressScreen(
                                      controller: study,
                                      clock: widget.clock ?? DateTime.now,
                                      onBack: _closeStudy,
                                    )
                                  : _page(context, study),
                            ),
                          if (_unifiedAgendaOpened && agendaSources != null)
                            Offstage(
                              key: const ValueKey('unified-agenda-page'),
                              offstage: !showUnified,
                              child: TickerMode(
                                enabled: showUnified,
                                child: ExcludeFocus(
                                  excluding: !showUnified,
                                  child: UnifiedAgendaScreen(
                                    sources: agendaSources,
                                    subjects: widget.subjectRepository,
                                    view: _agendaView,
                                    onViewChanged: (view) => _navigate(
                                      CampusDestination.agenda,
                                      agendaView: view,
                                    ),
                                    onPreferences: _openPreferences,
                                    preferencesRevision: _preferencesRevision,
                                    clock: widget.clock ?? DateTime.now,
                                    visible: showUnified,
                                    isSessionCurrent: () =>
                                        widget.authRepository.currentUser?.id ==
                                        widget.userId,
                                  ),
                                ),
                              ),
                            ),
                          if (_scheduleOpened && widget.scheduleBuilder != null)
                            Offstage(
                              key: const ValueKey('weekly-schedule-page'),
                              offstage: !showWeekly,
                              child: TickerMode(
                                enabled: showWeekly,
                                child: ExcludeFocus(
                                  excluding: !showWeekly,
                                  child: ScheduleVisibility(
                                    visible: showWeekly,
                                    child: Builder(
                                      builder: widget.scheduleBuilder!,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: useRail ? null : navigation,
      ),
    );
  }

  Widget _page(BuildContext context, StudyProgressController? study) =>
      switch (_destination) {
        CampusDestination.today => _today(study),
        CampusDestination.tasks => TasksScreen(
            controller: _tasks,
            refreshVersion: study?.taskRefreshVersion ?? 0,
            onRecordStudy: study?.canOpen == true ? _openTaskStudy : null,
            isSessionCurrent: () =>
                widget.authRepository.currentUser?.id == widget.userId,
            userId: widget.userId,
            subjectRepository: widget.subjectRepository,
          ),
        CampusDestination.agenda => KeyedSubtree(
            key: ValueKey(_preferencesRevision),
            child: widget.agendaBuilder?.call(context) ??
                const Center(child: Text('Agenda no disponible.')),
          ),
        CampusDestination.subjects =>
          SubjectsScreen(controller: _subjects, userId: widget.userId),
      };

  Widget _today(StudyProgressController? study) {
    final service = widget.recommendationService;
    if (service == null) {
      return Center(
        child: TextButton.icon(
          onPressed: _openPreferences,
          icon: const Icon(Icons.tune),
          label: const Text('Configurar preferencias de estudio'),
        ),
      );
    }

    return RecommendationsScreen(
      key: ValueKey((study?.taskRefreshVersion, _preferencesRevision)),
      service: service,
      isSessionCurrent: () =>
          widget.authRepository.currentUser?.id == widget.userId,
      onRecordStudy: study?.canOpen == true ? _openLinkedStudy : null,
      decisions: _decisions,
      feedback: _feedback,
      clock: widget.clock ?? DateTime.now,
      onOpenTasks: () => _navigate(CampusDestination.tasks),
      onOpenAgenda: () =>
          _navigate(CampusDestination.agenda, agendaView: AgendaView.day),
      onConfigurePreferences: _openPreferences,
    );
  }
}
