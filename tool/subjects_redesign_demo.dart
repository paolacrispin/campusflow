import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_subject_repository.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:flutter/material.dart';

const _userId = 'demo-materias';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final tasks = InMemoryTaskRepository(_userId);
  final subjects = InMemorySubjectRepository(_userId, tasks);
  const entries = [
    ('MAT205', 'A', 'Matemáticas II', 'Equipo docente de Matemáticas', 2),
    ('MAT205', 'B', 'Matemáticas II', null, 1),
    ('IS210', 'A', 'Ingeniería de Software', 'Equipo de laboratorio', 3),
    ('BD220', 'C', 'Bases de datos', null, 0),
    ('DI310', 'A', 'Diseño de Interfaces', 'Equipo del taller', 1),
    ('EL230', 'B', 'Electrónica Digital', null, 0),
  ];
  for (final (code, group, name, instructor, count) in entries) {
    final subject = await subjects.createSubject(
      Subject(
        id: '',
        userId: _userId,
        courseCode: code,
        groupCode: group,
        name: name,
        instructor: instructor,
      ),
    );
    for (var i = 0; i < count; i++) {
      await tasks.createTask(
        TaskItem(
          id: '',
          userId: _userId,
          subjectId: subject.id,
          title: 'Ejercicio de práctica ${i + 1}',
          dueAt: DateTime.utc(2026, 12, 14 + i),
          estimatedMinutes: 45,
          remainingMinutes: 45,
        ),
      );
    }
  }
  runApp(
    StudentPlannerApp(
      repository: const _DemoAuth(),
      taskRepositoryFactory: (_) => tasks,
      subjectRepositoryFactory: (_, __) => subjects,
    ),
  );
}

class _DemoAuth implements AuthRepository {
  const _DemoAuth();

  @override
  AuthUser get currentUser => const AuthUser(_userId);

  @override
  Stream<AuthUser?> get userChanges => const Stream.empty();

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<bool> signUp(String email, String password) async => false;

  @override
  Future<void> signOut() async {}
}
