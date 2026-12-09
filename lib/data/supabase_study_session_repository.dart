import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/models/interaction_failure.dart';
import '../domain/models/study_session.dart';
import '../domain/repositories/study_session_repository.dart';
import 'supabase_recommendation_decision_repository.dart'
    show decisionFailureFrom, requireUuid;

const _rpc = 'record_study_session';
const _columns =
    'id, operation_id, task_id, started_at, ended_at, minutes_worked, '
    'recommendation_decision_id';

/// Parámetros de la RPC. Puro: se prueba sin red. No incluye `user_id`: el
/// servidor lo obtiene de la sesión.
Map<String, dynamic> recordSessionParams(RecordStudySession r) => {
      'p_operation_id': r.operationId.trim(),
      'p_task_id': r.taskId.trim(),
      'p_started_at': r.startedAt.toIso8601String(),
      'p_ended_at': r.endedAt.toIso8601String(),
      'p_minutes_worked': r.minutesWorked,
      'p_recommendation_decision_id': r.recommendationDecisionId?.trim(),
    };

/// Fila de `study_sessions` → [StudySession]. Las sesiones anteriores a #12
/// pueden no tener clave de operación; se usa su ID. Puro: se prueba sin red.
StudySession studySessionFromRow(
  Map<String, dynamic> row, {
  String? operationId,
}) {
  final id = row['id'] as String;
  final startedAt = DateTime.parse(row['started_at'] as String);
  final minutes = (row['minutes_worked'] as num).toInt();
  final endedAt = row['ended_at'] as String?;
  return StudySession(
    id: id,
    details: RecordStudySession(
      operationId: operationId ?? row['operation_id'] as String? ?? id,
      taskId: row['task_id'] as String,
      startedAt: startedAt,
      // Filas anteriores a #12 pueden no tener fin: se usa inicio + minutos.
      endedAt: endedAt != null
          ? DateTime.parse(endedAt)
          : startedAt.add(Duration(minutes: minutes)),
      minutesWorked: minutes,
      recommendationDecisionId: row['recommendation_decision_id'] as String?,
    ),
  );
}

/// Fila de la RPC → [StudySessionReceipt]. Puro: se prueba sin red.
StudySessionReceipt studySessionReceiptFromRow(
  Map<String, dynamic> row,
  String operationId,
) =>
    StudySessionReceipt(
      session: studySessionFromRow(row, operationId: operationId),
      remainingMinutes: (row['remaining_minutes'] as num).toInt(),
    );

/// Adaptador Supabase de [StudySessionRepository] (HU-11 / #12).
///
/// Escribe solo mediante la RPC `record_study_session`, que deriva el usuario
/// de la sesión, guarda la sesión y descuenta el saldo en una transacción.
/// Lee por RLS: las tareas eliminadas y sus sesiones no son visibles.
class SupabaseStudySessionRepository implements StudySessionRepository {
  final SupabaseClient _client;
  SupabaseStudySessionRepository(this._client);

  String _requireUserId() {
    final session = _client.auth.currentSession;
    if (session == null || session.isExpired) {
      throw const InteractionFailure(InteractionIssue.unauthenticated);
    }
    return session.user.id;
  }

  @override
  Future<StudySessionReceipt> recordSession(RecordStudySession request) async {
    _requireUserId();
    requireUuid(request.operationId);
    requireUuid(request.taskId);
    final decisionId = request.recommendationDecisionId;
    if (decisionId != null) requireUuid(decisionId);
    try {
      final rows = await _client.rpc<List<dynamic>>(
        _rpc,
        params: recordSessionParams(request),
      );
      if (rows.length != 1) {
        throw const InteractionFailure(InteractionIssue.persistence);
      }
      return studySessionReceiptFromRow(
        Map<String, dynamic>.from(rows.single as Map),
        request.operationId.trim(),
      );
    } catch (error) {
      throw decisionFailureFrom(error);
    }
  }

  @override
  Future<List<StudySession>> listSessions(String taskId) async {
    final userId = _requireUserId();
    requireUuid(taskId);
    try {
      // Tarea inexistente, ajena o eliminada: el mismo notFound.
      final task = await _client
          .from('tasks')
          .select('id')
          .eq('user_id', userId)
          .eq('id', taskId.trim())
          .limit(1);
      if (task.isEmpty) {
        throw const InteractionFailure(InteractionIssue.notFound);
      }
      final rows = await _client
          .from('study_sessions')
          .select(_columns)
          .eq('user_id', userId)
          .eq('task_id', taskId.trim())
          .order('started_at', ascending: false)
          .order('id', ascending: true);
      return List.unmodifiable(rows.map(studySessionFromRow));
    } catch (error) {
      throw decisionFailureFrom(error);
    }
  }
}
