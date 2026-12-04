import '../models.dart' show Recommendation;
import 'interaction_failure.dart';

/// Part of the identity visible to the client. The repository adds the
/// authenticated user to the key.
final class RecommendationIdentity {
  final String taskId;
  final DateTime suggestedStartAt;
  final int suggestedMinutes;

  RecommendationIdentity({
    required this.taskId,
    required DateTime suggestedStartAt,
    required this.suggestedMinutes,
  }) : suggestedStartAt = suggestedStartAt.toUtc() {
    requireInteractionId(taskId);
    if (suggestedMinutes <= 0) {
      throw const InteractionFailure(InteractionIssue.invalidMinutes);
    }
  }

  factory RecommendationIdentity.fromRecommendation(
    Recommendation recommendation,
  ) {
    final slot = recommendation.slot;
    // Match the engine's conversion from local midnight and slot minutes.
    final midnight = DateTime(slot.day.year, slot.day.month, slot.day.day);
    return RecommendationIdentity(
      taskId: recommendation.task.id,
      suggestedStartAt: midnight.add(Duration(minutes: slot.startMinute)),
      suggestedMinutes: recommendation.suggestedMinutes,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RecommendationIdentity &&
      taskId == other.taskId &&
      suggestedStartAt == other.suggestedStartAt &&
      suggestedMinutes == other.suggestedMinutes;

  @override
  int get hashCode => Object.hash(taskId, suggestedStartAt, suggestedMinutes);
}

enum RecommendationDecisionValue { accepted, rejected }

final class RecordRecommendationDecision {
  final String operationId;
  final RecommendationIdentity identity;
  final RecommendationDecisionValue value;

  RecordRecommendationDecision({
    required this.operationId,
    required this.identity,
    required this.value,
  }) {
    requireInteractionId(operationId);
  }
}

final class RecommendationDecision {
  final String id;
  final RecommendationIdentity identity;
  final RecommendationDecisionValue value;

  RecommendationDecision({
    required this.id,
    required this.identity,
    required this.value,
  }) {
    requireInteractionId(id);
  }
}

final class RateRecommendation {
  final String operationId;
  final String decisionId;
  final bool useful;

  RateRecommendation({
    required this.operationId,
    required this.decisionId,
    required this.useful,
  }) {
    requireInteractionId(operationId);
    requireInteractionId(decisionId);
  }
}

final class RecommendationFeedback {
  final String decisionId;
  final bool? useful;

  RecommendationFeedback({required this.decisionId, required this.useful}) {
    requireInteractionId(decisionId);
  }
}
