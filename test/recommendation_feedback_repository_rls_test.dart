import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_recommendation_decision_repository.dart';
import '../lib/data/supabase_recommendation_feedback_repository.dart';
import '../lib/domain/models/interaction_failure.dart';
import '../lib/domain/models/recommendation_interaction.dart';
import '../lib/domain/repositories/recommendation_interaction_repositories.dart';
import '../lib/features/interaction_operation_id.dart';
import 'support/in_memory_auth_storage.dart';

/// HU-12 / #28 · Adaptador de valoraciones contra Supabase real, con datos
/// sintéticos y peticiones simultáneas (cada petición HTTP usa su propia
/// conexión de PostgREST). Se salta si no hay variables de entorno. Mismos
/// modos que test/recommendation_decision_repository_rls_test.dart:
///
/// - **Local** (`localhost`/`127.0.0.1`): Supabase desechable; la prueba crea
///   sus propios usuarios con `signUp`.
/// - **Desarrollo** (`*.supabase.co`): requiere `CAMPUSFLOW_TEST_ALLOW_REMOTE=1`
///   y dos usuarios de prueba **ya creados y confirmados**
///   (`CAMPUSFLOW_TEST_USER_{A,B}_{EMAIL,PASSWORD}`).
///
/// Requiere las migraciones 202612080001 y 202612090001. Las tareas,
/// decisiones y recibos sintéticos, con título «HU-12 sintética», quedan en la
/// base. Se retiran con `supabase/tests/hu12_cleanup_synthetic.sql`.
void main() {
  final env = Platform.environment;
  final url = env['CAMPUSFLOW_TEST_SUPABASE_URL'] ?? '';
  final anonKey = env['CAMPUSFLOW_TEST_SUPABASE_ANON_KEY'] ?? '';
  final uri = Uri.tryParse(url);
  final local = uri != null &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
      (uri.scheme == 'http' || uri.scheme == 'https');
  final fixedUsers = [
    'CAMPUSFLOW_TEST_USER_A_EMAIL',
    'CAMPUSFLOW_TEST_USER_A_PASSWORD',
    'CAMPUSFLOW_TEST_USER_B_EMAIL',
    'CAMPUSFLOW_TEST_USER_B_PASSWORD',
  ].every((name) => (env[name] ?? '').isNotEmpty);
  final remote = uri != null &&
      uri.scheme == 'https' &&
      uri.host.endsWith('.supabase.co') &&
      env['CAMPUSFLOW_TEST_ALLOW_REMOTE'] == '1' &&
      fixedUsers;

  Matcher failure(InteractionIssue issue) => throwsA(
        isA<InteractionFailure>().having((f) => f.issue, 'issue', issue),
      );

  test(
    'valoraciones: concurrencia, reintentos, recibos y aislamiento',
    () async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final generated = 'Synthetic-${suffix}x!';
      final emailA = remote
          ? env['CAMPUSFLOW_TEST_USER_A_EMAIL']!
          : 'feedback-a-$suffix@example.test';
      final passwordA =
          remote ? env['CAMPUSFLOW_TEST_USER_A_PASSWORD']! : generated;
      final emailB = remote
          ? env['CAMPUSFLOW_TEST_USER_B_EMAIL']!
          : 'feedback-b-$suffix@example.test';
      final passwordB =
          remote ? env['CAMPUSFLOW_TEST_USER_B_PASSWORD']! : generated;

      SupabaseClient newClient() => SupabaseClient(
            url,
            anonKey,
            authOptions:
                AuthClientOptions(pkceAsyncStorage: InMemoryAuthStorage()),
          );
      // A tiene dos clientes (dos sesiones) para mezclar orígenes distintos.
      final clientA = newClient();
      final clientA2 = newClient();
      final clientB = newClient();
      final anonymous = newClient();
      for (final c in [clientA, clientA2, clientB, anonymous]) {
        addTearDown(c.dispose);
      }

      if (!remote) {
        await clientA.auth.signUp(email: emailA, password: passwordA);
        await clientB.auth.signUp(email: emailB, password: passwordB);
      }
      final userA = (await clientA.auth
              .signInWithPassword(email: emailA, password: passwordA))
          .user!;
      await clientA2.auth
          .signInWithPassword(email: emailA, password: passwordA);
      final userB = (await clientB.auth
              .signInWithPassword(email: emailB, password: passwordB))
          .user!;
      expect(userA.id, isNot(userB.id));

      final decisionsA = SupabaseRecommendationDecisionRepository(clientA);
      final decisionsA2 = SupabaseRecommendationDecisionRepository(clientA2);
      final decisionsB = SupabaseRecommendationDecisionRepository(clientB);
      final repoA = SupabaseRecommendationFeedbackRepository(clientA);
      final repoA2 = SupabaseRecommendationFeedbackRepository(clientA2);
      final repoB = SupabaseRecommendationFeedbackRepository(clientB);

      Future<Map<String, dynamic>> createTask(
        SupabaseClient client,
        String userId,
      ) =>
          client
              .from('tasks')
              .insert({
                'user_id': userId,
                'title': 'HU-12 sintética $suffix',
                'due_at': '2099-03-10T12:00:00Z',
                'estimated_minutes': 60,
                'remaining_minutes': 45,
              })
              .select()
              .single();
      final taskA = await createTask(clientA, userA.id);
      final taskB = await createTask(clientB, userB.id);
      final taskAId = taskA['id'] as String;

      RecommendationIdentity identity(String taskId, int minutes) =>
          RecommendationIdentity(
            taskId: taskId,
            suggestedStartAt: DateTime.utc(2030, 3, 4, 14),
            suggestedMinutes: minutes,
          );
      Future<RecommendationDecision> decide(
        RecommendationDecisionRepository repo,
        RecommendationIdentity id,
        RecommendationDecisionValue value,
      ) =>
          repo.recordDecision(
            RecordRecommendationDecision(
              operationId: newInteractionOperationId(),
              identity: id,
              value: value,
            ),
          );
      RateRecommendation rate(String op, String decisionId, bool useful) =>
          RateRecommendation(
            operationId: op,
            decisionId: decisionId,
            useful: useful,
          );
      const accepted = RecommendationDecisionValue.accepted;
      const rejected = RecommendationDecisionValue.rejected;

      final acceptedDecision =
          await decide(decisionsA, identity(taskAId, 20), accepted);
      final rejectedDecision =
          await decide(decisionsA, identity(taskAId, 30), rejected);
      final d1 = acceptedDecision.id;
      final d2 = rejectedDecision.id;

      // 1 · Sin valorar = null.
      expect((await repoA.getFeedback(d1)).useful, isNull);

      // 2 · Misma clave en paralelo desde dos sesiones: un solo resultado.
      final op1 = newInteractionOperationId();
      final sameKey = await Future.wait([
        for (var i = 0; i < 8; i++)
          (i.isEven ? repoA : repoA2).rateRecommendation(rate(op1, d1, true)),
      ]);
      expect(
        sameKey.every((f) => f.decisionId == d1 && f.useful == true),
        isTrue,
      );
      expect((await repoA2.getFeedback(d1)).useful, isTrue);

      // 3 · Respuesta perdida: el reintento desde otra sesión la recupera.
      final opFalse = newInteractionOperationId();
      await repoA.rateRecommendation(rate(opFalse, d1, false)); // «se pierde»
      final recovered =
          await repoA2.rateRecommendation(rate(opFalse, d1, false));
      expect(recovered.useful, isFalse);

      // 4 · Reintento antiguo después de un voto nuevo: histórico, sin revertir.
      final oldReplay = await repoA.rateRecommendation(rate(op1, d1, true));
      expect(oldReplay.useful, isTrue, reason: 'recibo histórico');
      expect(
        (await repoA.getFeedback(d1)).useful,
        isFalse,
        reason: 'el replay no revierte el voto vigente',
      );

      // 5 · Carga incompatible y carrera con la misma clave.
      await expectLater(
        repoA.rateRecommendation(rate(opFalse, d1, true)),
        failure(InteractionIssue.operationConflict),
      );
      await expectLater(
        repoA.rateRecommendation(rate(opFalse, d2, false)),
        failure(InteractionIssue.operationConflict),
      );
      final opRace = newInteractionOperationId();
      final race = await Future.wait([
        repoA
            .rateRecommendation(rate(opRace, d1, true))
            .then<Object>((f) => f, onError: (Object e) => e),
        repoA2
            .rateRecommendation(rate(opRace, d1, false))
            .then<Object>((f) => f, onError: (Object e) => e),
      ]);
      expect(race.whereType<RecommendationFeedback>(), hasLength(1));
      expect(
        race.whereType<InteractionFailure>().map((f) => f.issue),
        [InteractionIssue.operationConflict],
      );

      // 6 · Valorar una decisión rechazada y conservar la decisión.
      final onRejected = await repoA.rateRecommendation(
        rate(newInteractionOperationId(), d2, true),
      );
      expect(onRejected.useful, isTrue);
      expect(
        (await decisionsA.findDecision(identity(taskAId, 30)))!.value,
        rejected,
      );

      // 7 · Cambio de decisión concurrente con valoración: ambos se conservan.
      for (var round = 0; round < 6; round++) {
        final value = round.isEven ? rejected : accepted;
        final useful = round.isOdd;
        await Future.wait([
          decide(
            round.isEven ? decisionsA : decisionsA2,
            identity(taskAId, 20),
            value,
          ),
          (round.isEven ? repoA2 : repoA).rateRecommendation(
            rate(newInteractionOperationId(), d1, useful),
          ),
        ]);
        final row = await clientA
            .from('recommendation_feedback')
            .select('id, decision, useful')
            .eq('id', d1)
            .single();
        expect(row['decision'], value.name, reason: 'ronda $round');
        expect(row['useful'], useful, reason: 'ronda $round');
      }
      expect(
        await clientA
            .from('recommendation_feedback')
            .select('id')
            .eq('task_id', taskAId),
        hasLength(2),
        reason: 'valorar no inserta filas',
      );

      // 8 · Entradas inválidas y decisión inexistente.
      await expectLater(
        repoA.rateRecommendation(rate('op-sintetica', d1, true)),
        failure(InteractionIssue.invalidId),
      );
      const missing = '00000000-0000-4000-a000-0000000012ff';
      await expectLater(
        repoA.rateRecommendation(
          rate(newInteractionOperationId(), missing, true),
        ),
        failure(InteractionIssue.notFound),
      );
      await expectLater(
        repoA.getFeedback(missing),
        failure(InteractionIssue.notFound),
      );

      // 9 · Aislamiento: decisión ajena = mismo notFound, sin cambios en A.
      await expectLater(
        repoB.getFeedback(d1),
        failure(InteractionIssue.notFound),
      );
      await expectLater(
        repoB.rateRecommendation(rate(newInteractionOperationId(), d1, true)),
        failure(InteractionIssue.notFound),
      );
      final beforeB = (await repoA.getFeedback(d1)).useful;
      // B puede usar la misma clave que A sobre su propia decisión.
      final ofB = await decide(
        decisionsB,
        identity(taskB['id'] as String, 20),
        accepted,
      );
      final rateB = await repoB.rateRecommendation(rate(op1, ofB.id, false));
      expect(rateB.decisionId, ofB.id);
      expect(rateB.useful, isFalse);
      expect((await repoA.getFeedback(d1)).useful, beforeB);

      // 10 · Sin escritura directa de la valoración.
      await expectLater(
        clientA
            .from('recommendation_feedback')
            .update({'useful': true}).eq('id', d1),
        throwsA(isA<PostgrestException>()),
      );

      // 11 · Sin sesión: el adaptador y la RPC directa fallan.
      final repoAnon = SupabaseRecommendationFeedbackRepository(anonymous);
      await expectLater(
        repoAnon
            .rateRecommendation(rate(newInteractionOperationId(), d1, true)),
        failure(InteractionIssue.unauthenticated),
      );
      await expectLater(
        anonymous.rpc<dynamic>(
          'rate_recommendation',
          params: rateRecommendationParams(
            rate(newInteractionOperationId(), d1, true),
          ),
        ),
        throwsA(isA<PostgrestException>()),
      );

      // 12 · Valorar no modificó la tarea.
      final after =
          await clientA.from('tasks').select().eq('id', taskAId).single();
      for (final field in [
        'status',
        'estimated_minutes',
        'remaining_minutes',
        'updated_at',
      ]) {
        expect(after[field], taskA[field], reason: field);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
    skip: anonKey.isEmpty || !(local || remote)
        ? 'Requiere Supabase local, o el de desarrollo con '
            'CAMPUSFLOW_TEST_ALLOW_REMOTE=1 y usuarios de prueba fijos.'
        : false,
  );
}
