import 'interaction_failure.dart';

/// Study that already took place. The logged minutes represent active study;
/// the two instants describe the recorded interval.
final class RecordStudySession {
  final String operationId;
  final String taskId;
  final DateTime startedAt;
  final DateTime endedAt;
  final int minutesWorked;
  final String? recommendationDecisionId;

  RecordStudySession({
    required this.operationId,
    required this.taskId,
    required DateTime startedAt,
    required DateTime endedAt,
    required this.minutesWorked,
    this.recommendationDecisionId,
  })  : startedAt = startedAt.toUtc(),
        endedAt = endedAt.toUtc() {
    requireInteractionId(operationId);
    requireInteractionId(taskId);
    final decisionId = recommendationDecisionId;
    if (decisionId != null) requireInteractionId(decisionId);
    if (minutesWorked <= 0) {
      throw const InteractionFailure(InteractionIssue.invalidMinutes);
    }
    if (!this.endedAt.isAfter(this.startedAt)) {
      throw const InteractionFailure(InteractionIssue.invalidInterval);
    }
  }
}

final class StudySession {
  final String id;
  final RecordStudySession details;

  String? get recommendationDecisionId => details.recommendationDecisionId;

  StudySession({required this.id, required this.details}) {
    requireInteractionId(id);
  }
}

final class StudySessionReceipt {
  final StudySession session;

  /// Confirmed balance at the time of this write (also on replay).
  final int remainingMinutes;

  StudySessionReceipt({required this.session, required this.remainingMinutes}) {
    if (remainingMinutes < 0) {
      throw const InteractionFailure(InteractionIssue.invalidMinutes);
    }
  }
}
