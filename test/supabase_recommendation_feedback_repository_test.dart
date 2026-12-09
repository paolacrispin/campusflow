import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_recommendation_feedback_repository.dart';
import '../lib/domain/models/interaction_failure.dart';
import '../lib/domain/models/recommendation_interaction.dart';
import 'support/in_memory_auth_storage.dart';

/// HU-12 / #28 · Partes puras del adaptador: parámetros de la RPC y lectura
/// de filas. Sin red. La traducción de errores es la de #26 y se prueba en
/// supabase_recommendation_decision_repository_test.dart.
void main() {
  const operationId = '30000000-0000-4000-8000-000000000002';
  const decisionId = '40000000-0000-4000-8000-000000000002';

  Matcher failure(InteractionIssue issue) =>
      isA<InteractionFailure>().having((f) => f.issue, 'issue', issue);

  group('rateRecommendationParams', () {
    test('envía clave, decisión y voto, nunca un user_id', () {
      final params = rateRecommendationParams(
        RateRecommendation(
          operationId: ' $operationId ',
          decisionId: decisionId,
          useful: false,
        ),
      );
      expect(params, {
        'p_operation_id': operationId,
        'p_decision_id': decisionId,
        'p_useful': false,
      });
      expect(params.keys.any((k) => k.contains('user')), isFalse);
    });
  });

  group('recommendationFeedbackFromRow', () {
    test('lee la fila de la RPC', () {
      final feedback = recommendationFeedbackFromRow({
        'decision_id': decisionId,
        'useful': true,
      });
      expect(feedback.decisionId, decisionId);
      expect(feedback.useful, isTrue);
    });

    test('lee la fila de la tabla y conserva false', () {
      final feedback = recommendationFeedbackFromRow({
        'id': decisionId,
        'useful': false,
      });
      expect(feedback.decisionId, decisionId);
      expect(feedback.useful, isFalse);
    });

    test('null significa pendiente de valorar', () {
      final feedback = recommendationFeedbackFromRow({
        'id': decisionId,
        'useful': null,
      });
      expect(feedback.useful, isNull);
    });
  });

  group('sin sesión', () {
    final client = SupabaseClient(
      'http://127.0.0.1:1',
      'sin-clave',
      authOptions: AuthClientOptions(pkceAsyncStorage: InMemoryAuthStorage()),
    );
    tearDownAll(client.dispose);
    final repo = SupabaseRecommendationFeedbackRepository(client);

    test('rateRecommendation devuelve unauthenticated sin llamar a la red', () {
      expect(
        repo.rateRecommendation(
          RateRecommendation(
            operationId: operationId,
            decisionId: decisionId,
            useful: true,
          ),
        ),
        throwsA(failure(InteractionIssue.unauthenticated)),
      );
    });

    test('getFeedback devuelve unauthenticated sin llamar a la red', () {
      expect(
        repo.getFeedback(decisionId),
        throwsA(failure(InteractionIssue.unauthenticated)),
      );
    });
  });
}
