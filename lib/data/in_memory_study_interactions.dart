import '../domain/models/interaction_failure.dart';
import '../domain/models/recommendation_interaction.dart';
import '../domain/models/study_session.dart';
import '../domain/models/task_item.dart';
import '../domain/repositories/recommendation_interaction_repositories.dart';
import '../domain/repositories/study_session_repository.dart';

typedef _UserKey = (String, String);

/// Shared fixture for scoped test repositories. Use only synthetic tasks.
final class InMemoryStudyInteractions {
  final Map<_UserKey, TaskItem> _tasks;
  final Set<_UserKey> _deleted;
  final _decisions =
      <(String, RecommendationIdentity), RecommendationDecision>{};
  final _decisionIdentities = <_UserKey, RecommendationIdentity>{};
  final _feedback = <_UserKey, RecommendationFeedback>{};
  final _decisionWrites = <_UserKey, (Object, RecommendationDecision)>{};
  final _feedbackWrites = <_UserKey, (Object, RecommendationFeedback)>{};
  final _sessionWrites = <_UserKey, (Object, StudySessionReceipt)>{};
  int _nextDecisionId = 0;
  int _nextSessionId = 0;

  InMemoryStudyInteractions(Iterable<TaskItem> tasks)
      : _tasks = {for (final task in tasks) (task.userId, task.id): task},
        _deleted = {};

  /// Lets a demo share one synthetic task store between CRUD and study sessions.
  InMemoryStudyInteractions.sharedTasks(this._tasks, this._deleted);

  /// Bind to a synthetic authenticated user. Pass null for signed-out tests.
  /// Hooks can delay or throw before work, or after commit to model a lost
  /// response. Use a new scoped adapter when the simulated user changes.
  InMemoryInteractionRepositories forUser(
    String? userId, {
    Future<void> Function()? beforeOperation,
    Future<void> Function()? afterOperation,
  }) =>
      InMemoryInteractionRepositories._(
        this,
        userId,
        beforeOperation,
        afterOperation,
      );
}

final class InMemoryInteractionRepositories
    implements
        RecommendationDecisionRepository,
        RecommendationFeedbackRepository,
        StudySessionRepository {
  final InMemoryStudyInteractions _store;
  final String? _userId;
  final Future<void> Function()? _beforeOperation;
  final Future<void> Function()? _afterOperation;

  InMemoryInteractionRepositories._(
    this._store,
    this._userId,
    this._beforeOperation,
    this._afterOperation,
  );

  Future<T> _run<T>(T Function(String userId) operation) async {
    final userId = _userId;
    if (userId == null || userId.isEmpty) {
      throw const InteractionFailure(InteractionIssue.unauthenticated);
    }
    await _beforeOperation?.call();
    // No awaits inside operation: validation and writes use one turn of the
    // Dart event loop. This is a simulation, not a database concurrency test.
    final result = operation(userId);
    await _afterOperation?.call();
    return result;
  }

  TaskItem _task(String userId, String taskId) {
    requireInteractionId(taskId);
    final key = (userId, taskId);
    if (_store._deleted.contains(key)) {
      throw const InteractionFailure(InteractionIssue.notFound);
    }
    return _store._tasks[key] ??
        (throw const InteractionFailure(InteractionIssue.notFound));
  }

  /// Read the fake's current task state for assertions or fixture display.
  Future<TaskItem> getTaskSnapshot(String taskId) =>
      _run((userId) => _task(userId, taskId));

  @override
  Future<RecommendationDecision?> findDecision(
    RecommendationIdentity identity,
  ) =>
      _run(
        (userId) => _store._deleted.contains((userId, identity.taskId))
            ? null
            : _store._decisions[(userId, identity)],
      );

  @override
  Future<RecommendationDecision> recordDecision(
    RecordRecommendationDecision request,
  ) =>
      _run(
        (userId) => _once(
          _store._decisionWrites,
          (userId, request.operationId),
          (request.identity, request.value),
          () {
            _task(userId, request.identity.taskId);
            final key = (userId, request.identity);
            final prior = _store._decisions[key];
            if (prior?.value == request.value) return prior!;
            final decision = RecommendationDecision(
              id: prior?.id ?? 'decision-${++_store._nextDecisionId}',
              identity: request.identity,
              value: request.value,
            );
            _store._decisions[key] = decision;
            _store._decisionIdentities[(userId, decision.id)] =
                decision.identity;
            _store._feedback.putIfAbsent(
              (userId, decision.id),
              () =>
                  RecommendationFeedback(decisionId: decision.id, useful: null),
            );
            return decision;
          },
        ),
      );

  RecommendationFeedback _feedback(String userId, String decisionId) {
    requireInteractionId(decisionId);
    final key = (userId, decisionId);
    final identity = _store._decisionIdentities[key];
    if (identity == null) {
      throw const InteractionFailure(InteractionIssue.notFound);
    }
    _task(userId, identity.taskId);
    return _store._feedback[key] ??
        (throw const InteractionFailure(InteractionIssue.notFound));
  }

  @override
  Future<RecommendationFeedback> getFeedback(String decisionId) =>
      _run((userId) => _feedback(userId, decisionId));

  @override
  Future<RecommendationFeedback> rateRecommendation(
    RateRecommendation request,
  ) =>
      _run(
        (userId) => _once(
          _store._feedbackWrites,
          (userId, request.operationId),
          (request.decisionId, request.useful),
          () {
            final previous = _feedback(userId, request.decisionId);
            if (previous.useful == request.useful) return previous;
            final feedback = RecommendationFeedback(
              decisionId: request.decisionId,
              useful: request.useful,
            );
            _store._feedback[(userId, request.decisionId)] = feedback;
            return feedback;
          },
        ),
      );

  @override
  Future<StudySessionReceipt> recordSession(RecordStudySession request) => _run(
        (userId) => _once(
          _store._sessionWrites,
          (userId, request.operationId),
          (
            request.taskId,
            request.startedAt,
            request.endedAt,
            request.minutesWorked,
            request.recommendationDecisionId,
          ),
          () {
            final task = _task(userId, request.taskId);
            if (task.isCompleted) {
              throw const InteractionFailure(InteractionIssue.taskCompleted);
            }
            final decisionId = request.recommendationDecisionId;
            if (decisionId != null) {
              _checkAcceptedDecision(userId, task.id, decisionId);
            }
            final balance = task.remainingMinutes - request.minutesWorked;
            if (balance < 0) {
              throw const InteractionFailure(
                InteractionIssue.insufficientRemaining,
              );
            }
            final receipt = StudySessionReceipt(
              session: StudySession(
                id: 'session-${++_store._nextSessionId}',
                details: request,
              ),
              remainingMinutes: balance,
            );
            _store._tasks[(userId, task.id)] = task.copyWith(
              remainingMinutes: balance,
              revision: task.revision + 1,
            );
            return receipt;
          },
        ),
      );

  void _checkAcceptedDecision(String userId, String taskId, String decisionId) {
    final identity = _store._decisionIdentities[(userId, decisionId)];
    if (identity == null || identity.taskId != taskId) {
      throw const InteractionFailure(InteractionIssue.notFound);
    }
    final decision = _store._decisions[(userId, identity)]!;
    if (decision.value != RecommendationDecisionValue.accepted) {
      throw const InteractionFailure(InteractionIssue.ineligibleDecision);
    }
  }

  @override
  Future<List<StudySession>> listSessions(String taskId) => _run((userId) {
        _task(userId, taskId);
        final sessions = [
          for (final entry in _store._sessionWrites.entries)
            if (entry.key.$1 == userId &&
                entry.value.$2.session.details.taskId == taskId)
              entry.value.$2.session,
        ]..sort((a, b) {
            final byStart = b.details.startedAt.compareTo(a.details.startedAt);
            return byStart != 0 ? byStart : a.id.compareTo(b.id);
          });
        return List.unmodifiable(sessions);
      });
}

/// Only successful operations consume a key. Equality uses normalized input.
T _once<T>(
  Map<_UserKey, (Object, T)> writes,
  _UserKey key,
  Object payload,
  T Function() apply,
) {
  final previous = writes[key];
  if (previous != null) {
    if (previous.$1 != payload) {
      throw const InteractionFailure(InteractionIssue.operationConflict);
    }
    return previous.$2;
  }
  final result = apply();
  writes[key] = (payload, result);
  return result;
}
