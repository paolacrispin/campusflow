import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/models/interaction_failure.dart';
import '../domain/models/recommendation_interaction.dart';
import '../domain/repositories/recommendation_interaction_repositories.dart';

const _table = 'recommendation_feedback';
const _rpc = 'record_recommendation_decision';
const _columns = 'id, task_id, suggested_start_at, suggested_minutes, decision';

final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// En Supabase los IDs son UUID. Un formato distinto no llega al servidor.
void requireUuid(String id) {
  if (!_uuid.hasMatch(id.trim())) {
    throw const InteractionFailure(InteractionIssue.invalidId);
  }
}

/// Parámetros de la RPC. Puro: se prueba sin red. No incluye `user_id`: el
/// servidor lo obtiene de `auth.uid()`.
Map<String, dynamic> recordDecisionParams(RecordRecommendationDecision r) => {
      'p_operation_id': r.operationId.trim(),
      'p_task_id': r.identity.taskId.trim(),
      'p_suggested_start_at': r.identity.suggestedStartAt.toIso8601String(),
      'p_suggested_minutes': r.identity.suggestedMinutes,
      'p_decision': r.value.name,
    };

/// Fila de `recommendation_feedback` (o de la RPC) → [RecommendationDecision].
/// Puro: se prueba sin red.
RecommendationDecision recommendationDecisionFromRow(
  Map<String, dynamic> row,
) =>
    RecommendationDecision(
      id: row['id'] as String,
      identity: RecommendationIdentity(
        taskId: row['task_id'] as String,
        suggestedStartAt:
            DateTime.parse(row['suggested_start_at'] as String).toUtc(),
        suggestedMinutes: (row['suggested_minutes'] as num).toInt(),
      ),
      value: RecommendationDecisionValue.values.byName(
        row['decision'] as String,
      ),
    );

/// Traduce cualquier error a [InteractionFailure] sin exponer detalles SQL.
/// Puro: se prueba sin red.
InteractionFailure decisionFailureFrom(Object error) {
  if (error is InteractionFailure) return error;
  if (error is PostgrestException) {
    switch (error.code) {
      case 'CFA01':
      case 'PGRST301': // JWT vencido o inválido.
      case '42501': // Permiso denegado (p. ej. sin rol autenticado).
        return const InteractionFailure(InteractionIssue.unauthenticated);
      case 'CFA02':
      case '22P02': // Texto que no es UUID.
        return const InteractionFailure(InteractionIssue.invalidId);
      case 'CFA03':
        return const InteractionFailure(InteractionIssue.invalidMinutes);
      case 'CFA04':
        return const InteractionFailure(InteractionIssue.notFound);
      case 'CFA05':
        return const InteractionFailure(InteractionIssue.operationConflict);
      // Sesiones de estudio (#12).
      case 'CFA09':
        return const InteractionFailure(InteractionIssue.taskCompleted);
      case 'CFA10':
        return const InteractionFailure(InteractionIssue.insufficientRemaining);
      case 'CFA11':
        return const InteractionFailure(InteractionIssue.ineligibleDecision);
      case 'CFA12':
        return const InteractionFailure(InteractionIssue.invalidInterval);
    }
  }
  if (error is AuthException) {
    return const InteractionFailure(InteractionIssue.unauthenticated);
  }
  // Red, respuesta incierta, CFA06 u otro fallo de almacenamiento.
  return const InteractionFailure(InteractionIssue.persistence);
}

/// Adaptador Supabase de [RecommendationDecisionRepository] (HU-10 / #26).
///
/// Escribe solo mediante la RPC `record_recommendation_decision`, que deriva
/// el usuario de la sesión, aplica la unicidad por identidad y guarda el
/// recibo de la operación en la misma transacción. Lee por RLS.
class SupabaseRecommendationDecisionRepository
    implements RecommendationDecisionRepository {
  final SupabaseClient _client;
  SupabaseRecommendationDecisionRepository(this._client);

  String _requireUserId() {
    final session = _client.auth.currentSession;
    if (session == null || session.isExpired) {
      throw const InteractionFailure(InteractionIssue.unauthenticated);
    }
    return session.user.id;
  }

  @override
  Future<RecommendationDecision> recordDecision(
    RecordRecommendationDecision request,
  ) async {
    _requireUserId();
    requireUuid(request.operationId);
    requireUuid(request.identity.taskId);
    try {
      final rows = await _client.rpc<List<dynamic>>(
        _rpc,
        params: recordDecisionParams(request),
      );
      if (rows.length != 1) {
        throw const InteractionFailure(InteractionIssue.persistence);
      }
      return recommendationDecisionFromRow(
        Map<String, dynamic>.from(rows.single as Map),
      );
    } catch (error) {
      throw decisionFailureFrom(error);
    }
  }

  @override
  Future<RecommendationDecision?> findDecision(
    RecommendationIdentity identity,
  ) async {
    final userId = _requireUserId();
    requireUuid(identity.taskId);
    try {
      final rows = await _client
          .from(_table)
          .select(_columns)
          .eq('user_id', userId)
          .eq('task_id', identity.taskId.trim())
          .eq('suggested_start_at', identity.suggestedStartAt.toIso8601String())
          .eq('suggested_minutes', identity.suggestedMinutes)
          .limit(2);
      if (rows.isEmpty) return null;
      if (rows.length > 1) {
        // La unicidad lo impide; si ocurre, no elegir una fila al azar.
        throw const InteractionFailure(InteractionIssue.persistence);
      }
      return recommendationDecisionFromRow(rows.single);
    } catch (error) {
      throw decisionFailureFrom(error);
    }
  }
}
