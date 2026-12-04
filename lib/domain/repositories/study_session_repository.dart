import '../models/study_session.dart';

/// Study sessions scoped to the authenticated user.
abstract interface class StudySessionRepository {
  /// Creates one session and adjusts the visible pending task in a single
  /// transaction. Returns the persisted session and its confirmed balance.
  /// A supplied decision must be accepted and belong to the same task and
  /// user. Omitting it records an independent session. The session keeps its
  /// link if the decision changes later.
  ///
  /// A successful replay returns the original receipt without deducting minutes
  /// or rechecking acceptance. A replay with different input is a conflict.
  /// Work above the current balance fails. Reaching zero leaves status pending.
  Future<StudySessionReceipt> recordSession(RecordStudySession request);

  /// Returns the visible task's sessions from newest to oldest (start time),
  /// including sessions of completed tasks. Missing or foreign tasks produce
  /// InteractionIssue.notFound.
  Future<List<StudySession>> listSessions(String taskId);
}
