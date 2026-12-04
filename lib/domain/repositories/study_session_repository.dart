import '../models/study_session.dart';

/// Draft for review. The fake exercises the proposed P0 policies.
/// TODO(líder): approve study without acceptance, linkage and replay policy
/// before treating this signature and its semantics as final.
abstract interface class StudySessionRepository {
  /// Creates one session and adjusts the visible pending task in a single
  /// transaction. Returns the persisted session and its confirmed balance.
  /// A successful replay returns the original receipt without a new discount.
  Future<StudySessionReceipt> recordSession(RecordStudySession request);

  /// Returns the visible task's sessions from newest to oldest (start time),
  /// including sessions of completed tasks. Missing or foreign tasks produce
  /// InteractionIssue.notFound.
  Future<List<StudySession>> listSessions(String taskId);
}
