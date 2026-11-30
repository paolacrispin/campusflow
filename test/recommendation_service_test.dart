import 'package:flutter_test/flutter_test.dart';

import '../lib/data/in_memory_personal_block_repository.dart';
import '../lib/data/in_memory_study_preferences_repository.dart';
import '../lib/data/in_memory_task_repository.dart';
import '../lib/domain/availability_service.dart';
import '../lib/domain/models.dart' hide TaskItem;
import '../lib/domain/models/task_item.dart';
import '../lib/domain/recommendation_service.dart';
import '../lib/domain/repositories/personal_block_repository.dart';
import '../lib/domain/repositories/study_preferences_repository.dart';
import '../lib/domain/repositories/task_repository.dart';
import '../lib/domain/schedule_import.dart';

/// HU-09 / #10 · Servicio de recomendación con repositorios simulados y el
/// servicio de disponibilidad real (#9). Datos sintéticos; reloj inyectado.
final _monday = DateTime(2030, 3, 4);
final _sundayNoon = DateTime(2030, 3, 3, 12);
final _from = DateTime(2030, 2, 1);
final _until = DateTime(2030, 6, 30);

/// Estudio 08:00–13:00, sesión mínima 20, buffer 5.
const _prefs = StudyPreferences(
  startMinute: 480,
  endMinute: 780,
  minSessionMinutes: 20,
  bufferMinutes: 5,
);

class _FakeClasses implements ScheduleRepository {
  final List<ScheduleBlock> blocks;
  final Object? error;
  _FakeClasses([this.blocks = const [], this.error]);

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async {
    if (error != null) throw error!;
    return blocks;
  }

  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) =>
      throw UnimplementedError();
}

class _FailingTasks extends InMemoryTaskRepository {
  _FailingTasks() : super('user-1');
  @override
  Future<List<TaskItem>> getTasks() async => throw StateError('sin red');
}

class _CountingPreferences extends InMemoryStudyPreferencesRepository {
  var reads = 0;
  _CountingPreferences([super.preferences]);
  @override
  Future<StudyPreferences?> getStudyPreferences() {
    reads++;
    return super.getStudyPreferences();
  }
}

ScheduleBlock _class(int start, int end) => ScheduleBlock(
      id: 'c-$start',
      subjectCode: 'SYN',
      weekday: DateTime.monday,
      startMinute: start,
      endMinute: end,
      validFrom: _from,
      validUntil: _until,
    );

PersonalBlock _block(int start, int end) => PersonalBlock(
      title: 'Bloqueo sintético',
      weekday: DateTime.monday,
      startMinute: start,
      endMinute: end,
      validFrom: _from,
      validUntil: _until,
    );

TaskItem _task(
  String title, {
  DateTime? due,
  int remaining = 60,
  int priority = 2,
  bool divisible = true,
  String status = 'pending',
}) =>
    TaskItem(
      id: '',
      userId: 'user-1',
      title: title,
      dueAt: due ?? DateTime(2030, 3, 20),
      priority: priority,
      estimatedMinutes: remaining > 0 ? remaining : 30,
      remainingMinutes: remaining,
      divisible: divisible,
      status: status,
    );

Future<RecommendationResult> _run({
  List<TaskItem> tasks = const [],
  TaskRepository? taskRepository,
  StudyPreferencesRepository? preferences,
  ScheduleRepository? classes,
  PersonalBlockRepository? personalBlocks,
  List<PersonalBlock> blocks = const [],
  DateTime? now,
}) async {
  final taskRepo = taskRepository ?? InMemoryTaskRepository('user-1');
  for (final t in tasks) {
    await taskRepo.createTask(t);
  }
  final blockRepo = personalBlocks ?? InMemoryPersonalBlockRepository();
  for (final b in blocks) {
    await blockRepo.createPersonalBlock(b);
  }
  return RecommendationService(
    tasks: taskRepo,
    availability: AvailabilityService(
      preferences: preferences ?? InMemoryStudyPreferencesRepository(_prefs),
      classes: classes ?? _FakeClasses(),
      personalBlocks: blockRepo,
    ),
  ).nextForDay(day: _monday, now: now ?? _sundayNoon);
}

RecommendationReady _ready(RecommendationResult result) {
  expect(result, isA<RecommendationReady>());
  return result as RecommendationReady;
}

void main() {
  group('sin tareas pendientes', () {
    test('ninguna tarea', () async {
      expect(await _run(), isA<RecommendationNoTasks>());
    });

    test('solo completadas, sin minutos o vencidas', () async {
      final preferences = _CountingPreferences(_prefs);
      final result = await _run(
        preferences: preferences,
        tasks: [
          _task('hecha', status: 'done'),
          _task('sin minutos', remaining: 0),
          _task('vencida', due: DateTime(2030, 3, 1)),
          _task('vence ahora', due: _sundayNoon),
        ],
      );
      expect(result, isA<RecommendationNoTasks>());
      // No hace falta calcular disponibilidad.
      expect(preferences.reads, 0);
    });
  });

  test('sin espacios libres', () async {
    final result = await _run(
      tasks: [_task('a')],
      classes: _FakeClasses([_class(0, 1440)]),
    );
    expect(result, isA<RecommendationNoFreeSlots>());
  });

  group('ninguna tarea viable', () {
    test('vence antes del primer hueco', () async {
      final result = await _run(
        tasks: [_task('a', due: DateTime(2030, 3, 4, 7))],
      );
      expect(result, isA<RecommendationNoViableTask>());
    });

    test('indivisible que no cabe en ningún hueco', () async {
      final result = await _run(
        tasks: [_task('a', remaining: 60, divisible: false)],
        classes: _FakeClasses([_class(520, 600), _class(640, 720)]),
      );
      expect(result, isA<RecommendationNoViableTask>());
    });

    test('indivisible de más de 90 minutos (sesión máxima)', () async {
      final result = await _run(
        tasks: [_task('a', remaining: 120, divisible: false)],
      );
      expect(result, isA<RecommendationNoViableTask>());
    });
  });

  group('estados de configuración y error', () {
    test('sin preferencias guardadas', () async {
      final result = await _run(
        tasks: [_task('a')],
        preferences: InMemoryStudyPreferencesRepository(),
      );
      expect(result, isA<RecommendationNeedsPreferences>());
    });

    test('falla la carga de tareas', () async {
      final result = await _run(taskRepository: _FailingTasks());
      expect(
        result,
        isA<RecommendationLoadFailed>()
            .having((r) => r.source, 'source', RecommendationSource.tasks)
            .having((r) => r.error, 'error', isA<StateError>()),
      );
    });

    test('falla la carga de clases: no se recomienda nada', () async {
      final result = await _run(
        tasks: [_task('a')],
        classes: _FakeClasses(const [], const PersonalBlockFailure()),
      );
      expect(
        result,
        isA<RecommendationLoadFailed>()
            .having((r) => r.source, 'source', RecommendationSource.classes),
      );
    });

    test('falla la carga de preferencias o bloqueos', () async {
      final prefsFailed = await _run(
        tasks: [_task('a')],
        preferences: _ThrowingPreferences(),
      );
      expect(
        (prefsFailed as RecommendationLoadFailed).source,
        RecommendationSource.preferences,
      );
      final blocksFailed = await _run(
        tasks: [_task('a')],
        personalBlocks: _ThrowingBlocks(),
      );
      expect(
        (blocksFailed as RecommendationLoadFailed).source,
        RecommendationSource.personalBlocks,
      );
    });
  });

  group('recomendación con datos persistidos', () {
    test('mismo instante UTC o local respeta vencimiento dentro del hueco',
        () async {
      final localDue = DateTime(2030, 3, 4, 8, 40);
      final utcDue = localDue.toUtc();
      final storedFromUtc = TaskItem.fromMap({
        ..._task('UTC').toMap(),
        'id': 'persisted-utc',
        'due_at': utcDue.toIso8601String(),
      });
      expect(storedFromUtc.dueAt.isAtSameMomentAs(localDue), isTrue);

      final local = _ready(await _run(
        tasks: [_task('Local', due: localDue)],
        now: DateTime(2030, 3, 4, 7, 50),
      ),);
      final utc = _ready(await _run(
        tasks: [storedFromUtc],
        // El contrato de disponibilidad recibe el reloj local del llamador.
        now: DateTime(2030, 3, 4, 7, 50),
      ),);
      expect(local.recommendation.suggestedMinutes, 40);
      expect(utc.recommendation.suggestedMinutes,
          local.recommendation.suggestedMinutes,);
      expect(utc.recommendation.slot.startMinute, 480);
      final sessionEnd = DateTime(2030, 3, 4).add(
        Duration(
            minutes: utc.recommendation.slot.startMinute +
                utc.recommendation.suggestedMinutes,),
      );
      expect(sessionEnd.isAfter(storedFromUtc.dueAt), isFalse);
      expect(utc.recommendation.suggestedMinutes,
          lessThanOrEqualTo(utc.recommendation.slot.minutes),);
    });

    test('vencimiento UTC y local equivalentes se excluyen al vencer',
        () async {
      final localDue = DateTime(2030, 3, 4, 8, 40);
      final now = localDue.add(const Duration(minutes: 1));
      final local =
          await _run(tasks: [_task('Local', due: localDue)], now: now);
      final utc = await _run(
        tasks: [_task('UTC', due: localDue.toUtc())],
        now: now,
      );
      expect(local, isA<RecommendationNoTasks>());
      expect(utc, isA<RecommendationNoTasks>());
    });

    test('respeta clases y bloqueos, con buffer', () async {
      // Ocupado 08:00–09:00 (clase) y 09:30–11:00 (bloqueo); buffer 5.
      final result = _ready(
        await _run(
          tasks: [_task('a', remaining: 90, divisible: false)],
          classes: _FakeClasses([_class(480, 540)]),
          blocks: [_block(570, 660)],
        ),
      );
      // 09:05–09:25 no admite 90 indivisibles; el siguiente hueco empieza 11:05.
      expect(result.recommendation.slot.startMinute, 665);
      expect(result.recommendation.suggestedMinutes, 90);
    });

    test('devuelve el id de la tarea persistida', () async {
      final repo = InMemoryTaskRepository('user-1');
      final saved = await repo.createTask(_task('Informe'));
      final result = _ready(await _run(taskRepository: repo));
      expect(result.recommendation.task.id, saved.id);
      expect(result.recommendation.task.title, 'Informe');
    });

    test('divisible larga: sesión parcial de 90 y explicación', () async {
      final result = _ready(await _run(tasks: [_task('a', remaining: 300)]));
      expect(result.recommendation.suggestedMinutes, 90);
      expect(
        result.recommendation.reason,
        endsWith('Puedes avanzar 90 de 300 minutos.'),
      );
    });

    test('la fecha límite recorta la sesión', () async {
      final result = _ready(
        await _run(tasks: [_task('a', due: DateTime(2030, 3, 4, 8, 40))]),
      );
      expect(result.recommendation.suggestedMinutes, 40);
    });

    test('prioridad y urgencia ordenan entre tareas viables', () async {
      final byPriority = _ready(
        await _run(
          tasks: [_task('baja', priority: 1), _task('alta', priority: 3)],
        ),
      );
      expect(byPriority.recommendation.task.title, 'alta');

      final byUrgency = _ready(
        await _run(
          tasks: [
            _task('importante', priority: 3, due: DateTime(2030, 4, 30)),
            _task('urgente', priority: 1, due: DateTime(2030, 3, 4, 20)),
          ],
        ),
      );
      expect(byUrgency.recommendation.task.title, 'urgente');
    });

    test('ignora completadas y vencidas al elegir', () async {
      final result = _ready(
        await _run(
          tasks: [
            _task('hecha', status: 'done', priority: 3),
            _task('vencida', due: DateTime(2030, 3, 1), priority: 3),
            _task('viable', priority: 1),
          ],
        ),
      );
      expect(result.recommendation.task.title, 'viable');
    });
  });
}

class _ThrowingPreferences implements StudyPreferencesRepository {
  @override
  Future<StudyPreferences?> getStudyPreferences() async =>
      throw const StudyPreferencesFailure();

  @override
  Future<StudyPreferences> saveStudyPreferences(StudyPreferences p) =>
      throw UnimplementedError();
}

class _ThrowingBlocks extends InMemoryPersonalBlockRepository {
  @override
  Future<List<PersonalBlock>> getPersonalBlocks() async =>
      throw const PersonalBlockFailure();
}
