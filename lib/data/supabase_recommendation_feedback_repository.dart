import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/models/interaction_failure.dart';
import '../domain/models/recommendation_interaction.dart';
import '../domain/repositories/recommendation_interaction_repositories.dart';
import 'supabase_recommendation_decision_repository.dart'
    show decisionFailureFrom, requireUuid;

const _table = 'recommendation_feedback';
const _rpc = 'rate_recommendation';

/// Parámetros de la RPC. Puro: se prueba sin red. No incluye `user_id`: el
/// servidor lo obtiene de la sesión.
Map<String, dynamic> rateRecommendationParams(RateRecommendation r) => {
      'p_operation_id': r.operationId.trim(),
      'p_decision_id': r.decisionId.trim(),
      'p_useful': r.useful,
    };

/// Fila de la RPC (`decision_id`) o de la tabla (`id`) →
/// [RecommendationFeedback]. `useful` nulo significa pendiente de valorar.
/// Puro: se prueba sin red.
RecommendationFeedback recommendationFeedbackFromRow(
  Map<String, dynamic> row,
) =>
    RecommendationFeedback(
      decisionId: (row['decision_id'] ?? row['id']) as String,
      useful: row['useful'] as bool?,
    );

/// Adaptador Supabase de [RecommendationFeedbackRepository] (HU-12 / #28).
///
/// Escribe solo mediante la RPC `rate_recommendation`, que deriva el usuario
/// de la sesión, cambia únicamente `useful` en la fila de la decisión y guarda
/// el recibo de la operación en la misma transacción. Lee por RLS. Los
/// errores usan los mismos códigos que #26.
class SupabaseRecommendationFeedbackRepository
    implements RecommendationFeedbackRepository {
  final SupabaseClient _client;
  SupabaseRecommendationFeedbackRepository(this._client);

  String _requireUserId() {
    final session = _client.auth.currentSession;
    if (session == null || session.isExpired) {
      throw const InteractionFailure(InteractionIssue.unauthenticated);
    }
    return session.user.id;
  }

  @override
  Future<RecommendationFeedback> rateRecommendation(
    RateRecommendation request,
  ) async {
    _requireUserId();
    requireUuid(request.operationId);
    requireUuid(request.decisionId);
    try {
      final rows = await _client.rpc<List<dynamic>>(
        _rpc,
        params: rateRecommendationParams(request),
      );
      if (rows.length != 1) {
        throw const InteractionFailure(InteractionIssue.persistence);
      }
      return recommendationFeedbackFromRow(
        Map<String, dynamic>.from(rows.single as Map),
      );
    } catch (error) {
      throw decisionFailureFrom(error);
    }
  }

  @override
  Future<RecommendationFeedback> getFeedback(String decisionId) async {
    final userId = _requireUserId();
    requireUuid(decisionId);
    try {
      final rows = await _client
          .from(_table)
          .select('id, useful')
          .eq('user_id', userId)
          .eq('id', decisionId.trim())
          .limit(2);
      // Inexistente o ajena: el mismo resultado, sin revelar cuál.
      if (rows.isEmpty) {
        throw const InteractionFailure(InteractionIssue.notFound);
      }
      if (rows.length > 1) {
        throw const InteractionFailure(InteractionIssue.persistence);
      }
      return recommendationFeedbackFromRow(rows.single);
    } catch (error) {
      throw decisionFailureFrom(error);
    }
  }
}
