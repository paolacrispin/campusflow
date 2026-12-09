import '../../domain/availability_service.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_patch.dart';
import '../../domain/recommendation_service.dart';
import '../../domain/repositories/subject_repository.dart';
import '../../domain/repositories/task_repository.dart';

class TodayDashboardData {
  const TodayDashboardData({
    required this.recommendation,
    required this.pendingCount,
    required this.availability,
    required this.upcoming,
    required this.subjectNames,
  });

  final RecommendationResult recommendation;
  final int? pendingCount;
  final AvailabilityResult availability;
  final List<TaskItem> upcoming;
  final Map<String, String> subjectNames;
}

/// Reutiliza HU-09 con una sola lectura de cada fuente por actualización.
class TodayDashboardService extends RecommendationService {
  const TodayDashboardService({
    required super.tasks,
    required super.availability,
    required this.subjects,
  });

  final SubjectRepository subjects;

  Future<TodayDashboardData> loadDashboard({
    required DateTime day,
    required DateTime now,
    required bool Function() isCurrent,
  }) async {
    final taskRead = _DashboardTaskRead(tasks);
    final availabilityRead = _DashboardAvailabilityRead(availability, day, now);
    final recommendation = await RecommendationService(
      tasks: taskRead,
      availability: availabilityRead,
    ).nextForDay(day: day, now: now);
    final availabilityResult = await availabilityRead.result;

    final pending =
        taskRead.loaded?.where((task) => !task.isCompleted).toList();
    final featuredId = switch (recommendation) {
      RecommendationReady(:final recommendation) => recommendation.task.id,
      _ => null,
    };
    // «Próximas» muestra los próximos vencimientos, aparte de la destacada.
    final ordered = pending
        ?.where((task) => task.id != featuredId && task.dueAt.isAfter(now))
        .toList()
      ?..sort((a, b) {
        final byDue = a.dueAt.compareTo(b.dueAt);
        return byDue == 0 ? a.id.compareTo(b.id) : byDue;
      });
    final upcoming = ordered?.take(3).toList() ?? <TaskItem>[];
    final subjectIds = {
      for (final task in upcoming)
        if (task.subjectId case final id?) id,
      for (final task in pending ?? <TaskItem>[])
        if (task.id == featuredId)
          if (task.subjectId case final id?) id,
    };
    final namesById = <String, String>{};
    if (subjectIds.isNotEmpty && isCurrent()) {
      try {
        for (final subject in await subjects.getSubjects()) {
          if (subjectIds.contains(subject.id)) {
            namesById[subject.id] = subject.name;
          }
        }
      } catch (_) {
        // El nombre de materia complementa los datos de la tarea.
      }
    }

    return TodayDashboardData(
      recommendation: recommendation,
      pendingCount: pending?.length,
      availability: availabilityResult,
      upcoming: upcoming,
      subjectNames: {
        for (final task in pending ?? <TaskItem>[])
          if (namesById[task.subjectId] case final name?) task.id: name,
      },
    );
  }
}

class _DashboardTaskRead implements TaskRepository {
  _DashboardTaskRead(this.repository);

  final TaskRepository repository;
  late final Future<List<TaskItem>> _read = _load();
  List<TaskItem>? loaded;

  Future<List<TaskItem>> _load() async => loaded = await repository.getTasks();

  @override
  Future<List<TaskItem>> getTasks() => _read;

  @override
  Future<TaskItem> createTask(TaskItem task) => repository.createTask(task);

  @override
  Future<TaskItem> updateTask(TaskItem task) async => _legacyWrite();

  @override
  Future<void> toggleTaskCompleted(String taskId, bool isCompleted) async =>
      _legacyWrite();

  @override
  Future<void> deleteTask(String taskId) async => _legacyWrite();

  Never _legacyWrite() => throw UnsupportedError('Tareas requiere revisión.');

  @override
  Future<TaskItem> patchTask(
    String taskId,
    int expectedRevision,
    TaskPatch patch,
  ) =>
      repository.patchTask(taskId, expectedRevision, patch);

  @override
  Future<TaskItem> setTaskCompleted(
    String taskId,
    int expectedRevision,
    bool completed,
  ) =>
      repository.setTaskCompleted(taskId, expectedRevision, completed);

  @override
  Future<void> softDeleteTask(String taskId, int expectedRevision) =>
      repository.softDeleteTask(taskId, expectedRevision);
}

class _DashboardAvailabilityRead extends AvailabilityService {
  _DashboardAvailabilityRead(
    AvailabilityService source,
    DateTime day,
    DateTime now,
  )   : result = _load(source, day, now),
        super(
          preferences: source.preferences,
          classes: source.classes,
          personalBlocks: source.personalBlocks,
        );

  final Future<AvailabilityResult> result;

  static Future<AvailabilityResult> _load(
    AvailabilityService source,
    DateTime day,
    DateTime now,
  ) async {
    try {
      return await source.freeSlotsForDay(day: day, now: now);
    } catch (error) {
      return AvailabilityLoadFailed(AvailabilitySource.preferences, error);
    }
  }

  @override
  Future<AvailabilityResult> freeSlotsForDay({
    required DateTime day,
    required DateTime now,
  }) =>
      result;
}
