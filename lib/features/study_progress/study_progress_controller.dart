import 'package:flutter/foundation.dart';

import '../../domain/models/interaction_failure.dart';
import '../../domain/models/recommendation_interaction.dart';
import '../../domain/models/study_session.dart';
import '../../domain/models/task_item.dart';
import '../../domain/repositories/study_session_repository.dart';
import '../../domain/repositories/task_repository.dart';
import '../interaction_operation_id.dart';

enum StudyProgressPhase {
  idle,
  loading,
  ready,
  loadFailed,
  saving,
  saveUncertain,
  refreshing,
  refreshFailed,
}

/// Belongs to one signed-in session and outlives individual tabs and forms.
class StudyProgressController extends ChangeNotifier {
  StudyProgressController({
    required TaskRepository tasks,
    required StudySessionRepository sessions,
    required String userId,
    required bool Function() isSessionCurrent,
  })  : _tasks = tasks,
        _sessions = sessions,
        _userId = userId,
        _isSessionCurrent = isSessionCurrent;

  final TaskRepository _tasks;
  final StudySessionRepository _sessions;
  final String _userId;
  final bool Function() _isSessionCurrent;
  bool _disposed = false;
  int _generation = 0;
  int _taskRefreshVersion = 0;
  StudyProgressPhase _phase = StudyProgressPhase.idle;
  ({String taskId, String title, String? decisionId})? _target;
  TaskItem? _task;
  RecordStudySession? _request;
  StudySessionReceipt? _receipt;
  InteractionIssue? _issue;

  StudyProgressPhase get phase => _phase;
  TaskItem? get task => _task;
  String get title => _task?.title ?? _target?.title ?? '';
  bool get isLinked => _target?.decisionId != null;
  RecordStudySession? get pendingRequest => _request;
  StudySessionReceipt? get receipt => _receipt;
  InteractionIssue? get issue => _issue;
  int get taskRefreshVersion => _taskRefreshVersion;

  bool get _active => !_disposed && _isSessionCurrent();
  bool get hasUnresolvedWrite => switch (_phase) {
        StudyProgressPhase.saving ||
        StudyProgressPhase.saveUncertain ||
        StudyProgressPhase.refreshing ||
        StudyProgressPhase.refreshFailed =>
          true,
        _ => false,
      };
  bool get canOpen => _active && !hasUnresolvedWrite;
  bool get canSubmit =>
      _active &&
      _phase == StudyProgressPhase.ready &&
      _task != null &&
      !_task!.isCompleted &&
      _task!.remainingMinutes > 0 &&
      _issue != InteractionIssue.ineligibleDecision;

  Future<void> openTask(TaskItem task) async {
    if (!canOpen || task.userId != _userId) return;
    await _open(task.id, task.title, null);
  }

  Future<void> openRecommendation(
    RecommendationDecision decision,
    String title,
  ) async {
    if (!canOpen || decision.value != RecommendationDecisionValue.accepted) {
      return;
    }
    await _open(decision.identity.taskId, title, decision.id);
  }

  Future<void> _open(String taskId, String title, String? decisionId) async {
    _target = (taskId: taskId, title: title, decisionId: decisionId);
    _task = null;
    _receipt = null;
    _request = null;
    await _readTask();
  }

  String? validateMinutes(String? text) {
    final minutes = int.tryParse(text?.trim() ?? '');
    if (minutes == null || minutes <= 0) {
      return 'Ingresa una cantidad entera mayor a cero.';
    }
    final balance = _task?.remainingMinutes;
    if (balance != null && minutes > balance) {
      return 'El máximo disponible es de $balance minutos.';
    }
    return null;
  }

  Future<void> submit({
    required String minutesText,
    required DateTime endedAt,
    DateTime? startedAt,
  }) async {
    if (!canSubmit || validateMinutes(minutesText) != null) return;
    final minutes = int.parse(minutesText.trim());
    final start = startedAt ?? endedAt.subtract(Duration(minutes: minutes));
    if (!start.isBefore(endedAt)) {
      _issue = InteractionIssue.invalidInterval;
      notifyListeners();
      return;
    }
    final target = _target!;
    _receipt = null;
    _request = RecordStudySession(
      operationId: newInteractionOperationId(),
      taskId: target.taskId,
      startedAt: start,
      endedAt: endedAt,
      minutesWorked: minutes,
      recommendationDecisionId: target.decisionId,
    );
    await _send(_request!);
  }

  Future<void> retry() async {
    if (!_active) return;
    switch (_phase) {
      case StudyProgressPhase.loadFailed:
      case StudyProgressPhase.refreshFailed:
        await _readTask();
      case StudyProgressPhase.saveUncertain:
        await _send(_request!);
      default:
        break;
    }
  }

  Future<void> _send(RecordStudySession request) async {
    _phase = StudyProgressPhase.saving;
    _issue = null;
    notifyListeners();
    final StudySessionReceipt result;
    try {
      result = await _sessions.recordSession(request);
    } catch (error) {
      if (!_active) return;
      final issue = error is InteractionFailure
          ? error.issue
          : InteractionIssue.persistence;
      _issue = issue;
      if (issue == InteractionIssue.persistence) {
        _phase = StudyProgressPhase.saveUncertain;
        notifyListeners();
      } else {
        _request = null;
        if (issue == InteractionIssue.insufficientRemaining ||
            issue == InteractionIssue.taskCompleted ||
            issue == InteractionIssue.notFound) {
          _taskRefreshVersion++;
          await _readTask(priorIssue: issue);
        } else {
          _phase = StudyProgressPhase.ready;
          notifyListeners();
        }
      }
      return;
    }
    if (!_active) return;
    _receipt = result;
    _request = null;
    _taskRefreshVersion++;
    // The receipt describes a write in the past, including on a replay.
    await _readTask();
  }

  Future<void> _readTask({InteractionIssue? priorIssue}) async {
    final taskId = _target!.taskId;
    final generation = ++_generation;
    final confirmed = _receipt != null;
    _task = null;
    _issue = null;
    _phase =
        confirmed ? StudyProgressPhase.refreshing : StudyProgressPhase.loading;
    notifyListeners();
    try {
      final tasks = await _tasks.getTasks();
      if (!_active || generation != _generation) return;
      _task = tasks
          .where((item) => item.id == taskId && item.userId == _userId)
          .firstOrNull;
      _issue = _task == null ? InteractionIssue.notFound : priorIssue;
      _phase = StudyProgressPhase.ready;
    } catch (_) {
      if (!_active || generation != _generation) return;
      _phase = confirmed
          ? StudyProgressPhase.refreshFailed
          : StudyProgressPhase.loadFailed;
    }
    notifyListeners();
  }

  /// Leaving the form cannot cancel a submitted request or discard its retry.
  void clearResolved() {
    if (!_active || hasUnresolvedWrite) return;
    _generation++;
    _target = null;
    _task = null;
    _receipt = null;
    _request = null;
    _issue = null;
    _phase = StudyProgressPhase.idle;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
