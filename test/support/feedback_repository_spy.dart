import 'package:dabe_student_planner/domain/models/recommendation_interaction.dart';
import 'package:dabe_student_planner/domain/repositories/recommendation_interaction_repositories.dart';

class FeedbackRepositorySpy implements RecommendationFeedbackRepository {
  FeedbackRepositorySpy(this.delegate);

  final RecommendationFeedbackRepository delegate;
  final reads = <String>[];
  final writes = <RateRecommendation>[];
  Future<void> Function(String)? beforeRead;
  Future<void> Function(RateRecommendation)? beforeWrite;

  @override
  Future<RecommendationFeedback> getFeedback(String decisionId) async {
    reads.add(decisionId);
    await beforeRead?.call(decisionId);
    return delegate.getFeedback(decisionId);
  }

  @override
  Future<RecommendationFeedback> rateRecommendation(
    RateRecommendation request,
  ) async {
    writes.add(request);
    await beforeWrite?.call(request);
    return delegate.rateRecommendation(request);
  }
}
