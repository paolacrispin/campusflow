import 'package:dabe_student_planner/domain/models/recommendation_interaction.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/repositories/recommendation_interaction_repositories.dart';

class DecisionRepositorySpy implements RecommendationDecisionRepository {
  DecisionRepositorySpy(this.delegate);

  final RecommendationDecisionRepository delegate;
  final reads = <RecommendationIdentity>[];
  final writes = <RecordRecommendationDecision>[];
  Future<void> Function(RecommendationIdentity)? beforeFind;

  @override
  Future<RecommendationDecision?> findDecision(
    RecommendationIdentity identity,
  ) async {
    reads.add(identity);
    await beforeFind?.call(identity);
    return delegate.findDecision(identity);
  }

  @override
  Future<RecommendationDecision> recordDecision(
    RecordRecommendationDecision request,
  ) {
    writes.add(request);
    return delegate.recordDecision(request);
  }
}

TaskItem syntheticDecisionTask({
  String id = 'persistent-1',
  String userId = 'a',
}) =>
    TaskItem(
      id: id,
      userId: userId,
      title: 'Ensayo sintético',
      dueAt: DateTime(2026, 12, 1, 18),
      estimatedMinutes: 120,
      remainingMinutes: 120,
      priority: 3,
    );
