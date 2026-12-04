import '../models/recommendation_interaction.dart';

/// Every operation is scoped to the authenticated user.
abstract interface class RecommendationDecisionRepository {
  /// Saves [request] and returns the decision with its stable persisted ID.
  /// Requires a visible persisted task. Reuses the row for the same identity
  /// and preserves its rating. A replay returns the original result; reusing
  /// the operation ID with different data is a conflict.
  Future<RecommendationDecision> recordDecision(
    RecordRecommendationDecision request,
  );

  /// Returns the current decision for [identity], or null if absent or
  /// inaccessible. Does not write.
  Future<RecommendationDecision?> findDecision(RecommendationIdentity identity);
}

abstract interface class RecommendationFeedbackRepository {
  /// Sets the utility of the visible decision in [request] and returns the
  /// saved value. Either decision can be rated. Preserves the decision and
  /// any sessions linked to it. Replays return the original result;
  /// reusing the operation ID with different data is a conflict.
  Future<RecommendationFeedback> rateRecommendation(RateRecommendation request);

  /// Returns the current utility of [decisionId], including an unrated value.
  /// An absent or foreign decision produces InteractionIssue.notFound.
  Future<RecommendationFeedback> getFeedback(String decisionId);
}
