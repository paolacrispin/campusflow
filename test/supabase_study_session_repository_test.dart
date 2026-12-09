import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_study_session_repository.dart';
import '../lib/domain/models/interaction_failure.dart';
import '../lib/domain/models/study_session.dart';
import 'support/in_memory_auth_storage.dart';

/// HU-11 / #12 · Partes puras del adaptador de sesiones: parámetros de la RPC
/// y lectura de filas. Sin red. Los códigos de error se prueban en
/// supabase_recommendation_decision_repository_test.dart.
void main() {
  const taskId = '20000000-0000-4000-8000-000000000012';
  const operationId = '30000000-0000-4000-8000-000000000012';
  const decisionId = '40000000-0000-4000-8000-000000000012';
  const sessionId = '50000000-0000-4000-8000-000000000012';

  Matcher failure(InteractionIssue issue) => throwsA(
        isA<InteractionFailure>().having((f) => f.issue, 'issue', issue),
      );

  RecordStudySession request({String? decision}) => RecordStudySession(
        operationId: operationId,
        taskId: taskId,
        // 10:00 en GMT−04 = 14:00Z.
        startedAt: DateTime.parse('2030-03-04T10:00:00-04:00'),
        endedAt: DateTime.parse('2030-03-04T10:25:00-04:00'),
        minutesWorked: 20,
        recommendationDecisionId: decision,
      );

  group('recordSessionParams', () {
    test('envía el intervalo en UTC, sin user_id', () {
      final params = recordSessionParams(request(decision: decisionId));
      expect(params, {
        'p_operation_id': operationId,
        'p_task_id': taskId,
        'p_started_at': '2030-03-04T14:00:00.000Z',
        'p_ended_at': '2030-03-04T14:25:00.000Z',
        'p_minutes_worked': 20,
        'p_recommendation_decision_id': decisionId,
      });
      expect(params.keys.any((k) => k.contains('user')), isFalse);
    });

    test('una sesión independiente envía la decisión nula', () {
      final params = recordSessionParams(request());
      expect(params.containsKey('p_recommendation_decision_id'), isTrue);
      expect(params['p_recommendation_decision_id'], isNull);
    });
  });

  group('lectura de filas', () {
    final row = {
      'id': sessionId,
      'operation_id': operationId,
      'task_id': taskId,
      'started_at': '2030-03-04T14:00:00+00:00',
      'ended_at': '2030-03-04T14:25:00+00:00',
      'minutes_worked': 20,
      'recommendation_decision_id': decisionId,
      'remaining_minutes': 0,
    };

    test('recibo con saldo confirmado, también cero', () {
      final receipt = studySessionReceiptFromRow(row, operationId);
      expect(receipt.session.id, sessionId);
      expect(receipt.remainingMinutes, 0);
      expect(receipt.session.recommendationDecisionId, decisionId);
      expect(receipt.session.details.startedAt, DateTime.utc(2030, 3, 4, 14));
      expect(receipt.session.details.startedAt.isUtc, isTrue);
    });

    test('historial: sesión anterior a #12 sin clave ni fin', () {
      final session = studySessionFromRow({
        ...row,
        'operation_id': null,
        'ended_at': null,
        'recommendation_decision_id': null,
      });
      expect(session.details.operationId, sessionId);
      expect(
        session.details.endedAt,
        DateTime.utc(2030, 3, 4, 14, 20),
      );
      expect(session.recommendationDecisionId, isNull);
    });
  });

  group('sin sesión', () {
    final client = SupabaseClient(
      'http://127.0.0.1:1',
      'sin-clave',
      authOptions: AuthClientOptions(pkceAsyncStorage: InMemoryAuthStorage()),
    );
    tearDownAll(client.dispose);
    final repo = SupabaseStudySessionRepository(client);

    test('recordSession y listSessions no llaman a la red', () async {
      await expectLater(
        repo.recordSession(request()),
        failure(InteractionIssue.unauthenticated),
      );
      await expectLater(
        repo.listSessions(taskId),
        failure(InteractionIssue.unauthenticated),
      );
    });
  });
}
