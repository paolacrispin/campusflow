import 'dart:async';

import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/models/interaction_failure.dart';
import 'package:dabe_student_planner/domain/repositories/personal_block_repository.dart';
import 'package:dabe_student_planner/domain/models/study_session.dart';
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/repositories/study_session_repository.dart';
import 'package:dabe_student_planner/features/recommendations/today_dashboard_service.dart';

import 'agenda_fixture.dart';

class FullDemoFixture {
  FullDemoFixture._();

  static const password = 'campus-demo';
  static const firstEmail = 'a@demo.test';
  static const secondEmail = 'b@demo.test';

  final auth = DemoAuth();
  final _tasks = <(String, String), TaskItem>{};
  final _deleted = <(String, String)>{};
  late final _interactions =
      InMemoryStudyInteractions.sharedTasks(_tasks, _deleted);
  late final first = DemoAccount(
    DemoTasks('a', _tasks, _deleted),
    _interactions,
    empty: false,
  );
  late final second =
      DemoAccount(DemoTasks('b', _tasks, _deleted), _interactions, empty: true);

  final _newAccounts = <String, DemoAccount>{};

  DemoAccount account(String id) => switch (id) {
        'a' => first,
        'b' => second,
        _ => _newAccounts.putIfAbsent(
            id,
            () => DemoAccount(
              DemoTasks(id, _tasks, _deleted),
              _interactions,
              empty: true,
            ),
          ),
      };

  static Future<FullDemoFixture> create({String? fault}) async {
    final fixture = FullDemoFixture._();
    await fixture.first.seed();
    fixture.first.tasks.failNextRead = fault == 'lectura';
    fixture.first.sessions.loseNextReceipt = fault == 'recibo';
    return fixture;
  }
}

class DemoAuth implements AuthRepository {
  final _changes = StreamController<AuthUser?>.broadcast();
  AuthUser? _current;
  final _credentials = <String, (String, String)>{
    FullDemoFixture.firstEmail: ('a', FullDemoFixture.password),
    FullDemoFixture.secondEmail: ('b', FullDemoFixture.password),
  };

  @override
  AuthUser? get currentUser => _current;

  @override
  Stream<AuthUser?> get userChanges => _changes.stream;

  @override
  Future<void> signIn(String email, String password) async {
    final credentials = _credentials[email.trim().toLowerCase()];
    if (credentials == null || credentials.$2 != password) {
      throw const AuthFailure('Revisa el correo y la clave de demostración.');
    }
    _current = AuthUser(credentials.$1);
    _changes.add(_current);
  }

  @override
  Future<bool> signUp(String email, String password) async {
    final address = email.trim().toLowerCase();
    if (!address.endsWith('@demo.test')) {
      throw const AuthFailure(
        'Usa un correo sintético terminado en @demo.test.',
      );
    }
    if (_credentials.containsKey(address)) {
      throw const AuthFailure(
        'Ya existe una cuenta de demostración con ese correo.',
      );
    }
    _credentials[address] = ('demo-account-${_credentials.length}', password);
    await signIn(address, password);
    return false;
  }

  @override
  Future<void> signOut() async {
    _current = null;
    _changes.add(null);
  }

  Future<void> dispose() => _changes.close();
}

class DemoAccount {
  DemoAccount(this.tasks, this._interactions, {required this.empty});

  String get id => tasks.userId;
  final bool empty;
  final InMemoryStudyInteractions _interactions;
  final DemoTasks tasks;
  late final agenda = AgendaFixture(
    id,
    tasks: tasks,
    preferences: empty ? InMemoryStudyPreferencesRepository() : null,
  );
  late final interactions = _interactions.forUser(id);
  late final sessions = DemoSessions(interactions);
  late final dashboard = TodayDashboardService(
    tasks: tasks,
    availability: agenda.availability,
    subjects: agenda.subjects,
  );

  Future<void> seed() async {
    await agenda.seed();
    await agenda.personal.createPersonalBlock(
      PersonalBlock(
        title: 'Recordatorio de hidratación',
        weekday: DateTime.sunday,
        startMinute: 15 * 60 + 10,
        endMinute: 15 * 60 + 15,
        validFrom: agenda.firstDate,
        validUntil: agenda.lastDate,
      ),
    );
    final groupB = await agenda.subjects.createSubject(
      Subject(
        id: '',
        userId: id,
        courseCode: 'MAT205',
        groupCode: 'B',
        name: 'Matemáticas II',
      ),
    );
    for (final (title, priority, status, remaining, days) in [
      ('Preparar práctica de Matemáticas II', 3, 'pending', 60, 2),
      ('Repasar apuntes', 2, 'pending', 45, 3),
      ('Leer el temario de la semana', 1, 'pending', 35, 4),
      ('Entregar la guía de ejercicios', 1, 'done', 0, 2),
    ]) {
      await tasks.createTask(
        TaskItem(
          id: '',
          userId: id,
          subjectId: groupB.id,
          title: title,
          dueAt: agenda.now.add(Duration(days: days)),
          estimatedMinutes: 60,
          remainingMinutes: remaining,
          priority: priority,
          status: status,
        ),
      );
    }
  }
}

/// CRUD de la demo sobre las mismas filas que cambian al registrar una sesión.
class DemoTasks extends InMemoryTaskRepository {
  DemoTasks(
    String userId,
    Map<(String, String), TaskItem> tasks,
    Set<(String, String)> deleted,
  ) : super.shared(userId, tasks, deleted);

  bool failNextRead = false;

  @override
  Future<List<TaskItem>> getTasks() async {
    if (failNextRead) {
      failNextRead = false;
      throw StateError('Lectura interrumpida en la demo');
    }
    return super.getTasks();
  }
}

/// Simula perder el recibo después de aplicar la escritura en memoria.
class DemoSessions implements StudySessionRepository {
  DemoSessions(this._store);

  final StudySessionRepository _store;
  bool loseNextReceipt = false;

  @override
  Future<StudySessionReceipt> recordSession(RecordStudySession request) async {
    final receipt = await _store.recordSession(request);
    if (loseNextReceipt) {
      loseNextReceipt = false;
      throw const InteractionFailure(InteractionIssue.persistence);
    }
    return receipt;
  }

  @override
  Future<List<StudySession>> listSessions(String taskId) =>
      _store.listSessions(taskId);
}
