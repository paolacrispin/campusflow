enum InteractionIssue {
  invalidId,
  invalidMinutes,
  invalidInterval,
  unauthenticated,
  notFound,
  taskCompleted,
  insufficientRemaining,
  operationConflict,
  ineligibleDecision,
  persistence,
}

/// Stable error code for the controller. Does not carry backend diagnostics.
final class InteractionFailure implements Exception {
  final InteractionIssue issue;

  const InteractionFailure(this.issue);
}

void requireInteractionId(String id) {
  if (id.trim().isEmpty) {
    throw const InteractionFailure(InteractionIssue.invalidId);
  }
}
