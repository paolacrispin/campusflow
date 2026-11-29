import 'package:flutter/material.dart';

import 'data/in_memory_task_repository.dart';
import 'data/in_memory_subject_repository.dart';
import 'data/in_memory_study_preferences_repository.dart';
import 'domain/auth_repository.dart';
import 'domain/repositories/task_repository.dart';
import 'domain/repositories/subject_repository.dart';
import 'domain/repositories/study_preferences_repository.dart';
import 'features/auth/auth_gate.dart';
import 'features/tasks/tasks_controller.dart';
import 'features/tasks/tasks_screen.dart';
import 'features/subjects/subjects_controller.dart';
import 'features/subjects/subjects_screen.dart';
import 'features/study_preferences/study_preferences_screen.dart';

class StudentPlannerApp extends StatelessWidget {
  final AuthRepository repository;
  final TaskRepository Function(String userId)? taskRepositoryFactory;
  final SubjectRepository Function(String userId, TaskRepository tasks)?
      subjectRepositoryFactory;
  final StudyPreferencesRepository Function(String userId)?
      studyPreferencesRepositoryFactory;
  final WidgetBuilder scheduleBuilder;
  final WidgetBuilder? agendaBuilder;
  const StudentPlannerApp({
    super.key,
    required this.repository,
    required this.scheduleBuilder,
    this.agendaBuilder,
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
          return StarterHome(
            key: ValueKey(userId),
            userId: userId,
            authRepository: repository,
            scheduleBuilder: scheduleBuilder,
            agendaBuilder: agendaBuilder,
            taskRepository: tasks,
            subjectRepository: (subjectRepositoryFactory ??
                (String id, TaskRepository tasks) =>
                    InMemorySubjectRepository(id, tasks))(userId, tasks),
            studyPreferencesRepository: (studyPreferencesRepositoryFactory ??
                (_) => InMemoryStudyPreferencesRepository())(userId),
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
  const StarterHome({
    super.key,
    required this.userId,
    required this.authRepository,
    required this.taskRepository,
    required this.subjectRepository,
    required this.studyPreferencesRepository,
    required this.scheduleBuilder,
    this.agendaBuilder,
  });

  @override
  State<StarterHome> createState() => _StarterHomeState();
}

class _StarterHomeState extends State<StarterHome> {
  int selectedIndex = 0;
  late final TasksController _tasks = TasksController(widget.taskRepository);
  late final SubjectsController _subjects = SubjectsController(
    widget.subjectRepository,
  );

  @override
  void dispose() {
    _tasks.dispose();
    _subjects.dispose();
    super.dispose();
  }

  static const _labels = ['Hoy'];
  static const _messages = [
    'Aquí se conectará la agenda, los espacios libres y la recomendación contextual.',
  ];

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
                      : Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 580),
                            child: ListView(
                              padding: const EdgeInsets.all(20),
                              children: [
                                const Chip(
                                  label: Text(
                                    'ESQUELETO · No es el MVP funcional',
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _labels[selectedIndex],
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium,
                                ),
                                const SizedBox(height: 12),
                                Text(_messages[selectedIndex]),
                                const SizedBox(height: 20),
                                FilledButton.tonalIcon(
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => StudyPreferencesScreen(
                                        repository:
                                            widget.studyPreferencesRepository,
                                        authRepository: widget.authRepository,
                                        userId: widget.userId,
                                      ),
                                    ),
                                  ),
                                  icon: const Icon(Icons.tune),
                                  label: const Text(
                                    'Configurar preferencias de estudio',
                                  ),
                                ),
                                const SizedBox(height: 20),
                                const Card(
                                  child: Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text(
                                      'Tu sesión está activa. Puedes gestionar tus asignaturas e importar tu horario en la pestaña Horario.',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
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
