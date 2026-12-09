import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_recommendation_decision_repository.dart';
import '../lib/domain/models/interaction_failure.dart';
import '../lib/domain/models/recommendation_interaction.dart';
import 'support/in_memory_auth_storage.dart';

/// HU-10 / #26 · Partes puras del adaptador: parámetros de la RPC, lectura de
/// filas y traducción de errores. Sin red.
void main() {
  const taskId = '20000000-0000-4000-8000-000000000001';
  const operationId = '30000000-0000-4000-8000-000000000001';
  const decisionId = '40000000-0000-4000-8000-000000000001';

  Matcher failure(InteractionIssue issue) =>
      isA<InteractionFailure>().having((f) => f.issue, 'issue', issue);

  group('recordDecisionParams', () {
    test('envía la identidad en UTC y nunca un user_id', () {
      final params = recordDecisionParams(
        RecordRecommendationDecision(
          operationId: operationId,
          identity: RecommendationIdentity(
            taskId: taskId,
            // 10:00 en GMT−04 = 14:00Z.
            suggestedStartAt: DateTime.parse('2030-03-04T10:00:00-04:00'),
            suggestedMinutes: 20,
          ),
          value: RecommendationDecisionValue.rejected,
        ),
      );
      expect(params, {
        'p_operation_id': operationId,
        'p_task_id': taskId,
        'p_suggested_start_at': '2030-03-04T14:00:00.000Z',
        'p_suggested_minutes': 20,
        'p_decision': 'rejected',
      });
      expect(params.keys.any((k) => k.contains('user')), isFalse);
    });
  });

  group('recommendationDecisionFromRow', () {
    test('normaliza el instante a UTC y conserva el ID persistido', () {
      final decision = recommendationDecisionFromRow({
        'id': decisionId,
        'task_id': taskId,
        'suggested_start_at': '2030-03-04T14:00:00+00:00',
        'suggested_minutes': 20,
        'decision': 'accepted',
      });
      expect(decision.id, decisionId);
      expect(decision.value, RecommendationDecisionValue.accepted);
      expect(decision.identity.suggestedStartAt.isUtc, isTrue);
      expect(
        decision.identity,
        RecommendationIdentity(
          taskId: taskId,
          suggestedStartAt: DateTime.utc(2030, 3, 4, 14),
          suggestedMinutes: 20,
        ),
      );
    });
  });

  group('requireUuid', () {
    test('acepta UUID y rechaza IDs sintéticos', () {
      expect(() => requireUuid(taskId), returnsNormally);
      expect(
        () => requireUuid('task-1'),
        throwsA(failure(InteractionIssue.invalidId)),
      );
    });
  });

  group('decisionFailureFrom', () {
    PostgrestException pg(String code) =>
        PostgrestException(message: 'detalle SQL interno', code: code);

    final cases = {
      'CFA01': InteractionIssue.unauthenticated,
      'PGRST301': InteractionIssue.unauthenticated,
      '42501': InteractionIssue.unauthenticated,
      'CFA02': InteractionIssue.invalidId,
      '22P02': InteractionIssue.invalidId,
      'CFA03': InteractionIssue.invalidMinutes,
      'CFA04': InteractionIssue.notFound,
      'CFA05': InteractionIssue.operationConflict,
      'CFA06': InteractionIssue.persistence,
      'CFA09': InteractionIssue.taskCompleted,
      'CFA10': InteractionIssue.insufficientRemaining,
      'CFA11': InteractionIssue.ineligibleDecision,
      'CFA12': InteractionIssue.invalidInterval,
      '23505': InteractionIssue.persistence,
      '08006': InteractionIssue.persistence,
    };
    for (final MapEntry(key: code, value: issue) in cases.entries) {
      test('$code → ${issue.name}', () {
        expect(decisionFailureFrom(pg(code)), failure(issue));
      });
    }

    test('red y errores desconocidos → persistence', () {
      expect(
        decisionFailureFrom(Exception('socket')),
        failure(InteractionIssue.persistence),
      );
    });

    test('conserva un InteractionFailure ya tipado', () {
      expect(
        decisionFailureFrom(
          const InteractionFailure(InteractionIssue.notFound),
        ),
        failure(InteractionIssue.notFound),
      );
    });
  });

  group('sin sesión', () {
    final client = SupabaseClient(
      'http://127.0.0.1:1',
      'sin-clave',
      authOptions: AuthClientOptions(pkceAsyncStorage: InMemoryAuthStorage()),
    );
    tearDownAll(client.dispose);
    final repo = SupabaseRecommendationDecisionRepository(client);
    final identity = RecommendationIdentity(
      taskId: taskId,
      suggestedStartAt: DateTime.utc(2030, 3, 4, 14),
      suggestedMinutes: 20,
    );

    test('recordDecision devuelve unauthenticated sin llamar a la red', () {
      expect(
        repo.recordDecision(
          RecordRecommendationDecision(
            operationId: operationId,
            identity: identity,
            value: RecommendationDecisionValue.accepted,
          ),
        ),
        throwsA(failure(InteractionIssue.unauthenticated)),
      );
    });

    test('findDecision devuelve unauthenticated sin llamar a la red', () {
      expect(
        repo.findDecision(identity),
        throwsA(failure(InteractionIssue.unauthenticated)),
      );
    });
  });
}
