import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_recommendation_decision_repository.dart';
import '../lib/domain/models/interaction_failure.dart';
import '../lib/domain/models/recommendation_interaction.dart';
import '../lib/features/interaction_operation_id.dart';
import 'support/in_memory_auth_storage.dart';

/// HU-10 / #26 · Adaptador de decisiones contra Supabase real, con datos
/// sintéticos y peticiones simultáneas (cada petición HTTP usa su propia
/// conexión de PostgREST). Se salta si no hay variables de entorno. Dos modos:
///
/// - **Local** (`localhost`/`127.0.0.1`): Supabase desechable; la prueba crea
///   sus propios usuarios con `signUp`.
/// - **Desarrollo** (`*.supabase.co`): requiere `CAMPUSFLOW_TEST_ALLOW_REMOTE=1`
///   y dos usuarios de prueba **ya creados y confirmados**
///   (`CAMPUSFLOW_TEST_USER_{A,B}_{EMAIL,PASSWORD}`).
///
/// Requiere la migración 202612080001. Las decisiones no se pueden borrar desde
/// la app (no hay DML directo), así que las tareas y decisiones sintéticas,
/// con título «HU-10 sintética», quedan en la base. Se retiran con
/// `supabase/tests/hu10_cleanup_synthetic.sql`.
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
    'decisiones: concurrencia, reintentos, recibos y aislamiento',
    () async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final generated = 'Synthetic-${suffix}x!';
      final emailA = remote
          ? env['CAMPUSFLOW_TEST_USER_A_EMAIL']!
          : 'decision-a-$suffix@example.test';
      final passwordA =
          remote ? env['CAMPUSFLOW_TEST_USER_A_PASSWORD']! : generated;
      final emailB = remote
          ? env['CAMPUSFLOW_TEST_USER_B_EMAIL']!
          : 'decision-b-$suffix@example.test';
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

      final repoA = SupabaseRecommendationDecisionRepository(clientA);
      final repoA2 = SupabaseRecommendationDecisionRepository(clientA2);
      final repoB = SupabaseRecommendationDecisionRepository(clientB);

      Future<Map<String, dynamic>> createTask(
        SupabaseClient client,
        String userId,
      ) =>
          client
              .from('tasks')
              .insert({
                'user_id': userId,
                'title': 'HU-10 sintética $suffix',
                'due_at': '2099-03-10T12:00:00Z',
                'estimated_minutes': 60,
                'remaining_minutes': 45,
              })
              .select()
              .single();
      final taskA = await createTask(clientA, userA.id);
      final taskB = await createTask(clientB, userB.id);
      final taskAId = taskA['id'] as String;

      // Instante con microsegundos para comprobar la ida y vuelta exacta.
      final identity = RecommendationIdentity(
        taskId: taskAId,
        suggestedStartAt: DateTime.utc(2030, 3, 4, 14, 0, 0, 0, 123),
        suggestedMinutes: 20,
      );
      RecordRecommendationDecision request(
        String op,
        RecommendationDecisionValue value, {
        RecommendationIdentity? id,
      }) =>
          RecordRecommendationDecision(
            operationId: op,
            identity: id ?? identity,
            value: value,
          );
      const accepted = RecommendationDecisionValue.accepted;
      const rejected = RecommendationDecisionValue.rejected;

      // Consulta ausente antes de decidir.
      expect(await repoA.findDecision(identity), isNull);

      // 1 · Misma clave en paralelo desde dos sesiones: un solo efecto.
      final op1 = newInteractionOperationId();
      final sameKey = await Future.wait([
        for (var i = 0; i < 8; i++)
          (i.isEven ? repoA : repoA2).recordDecision(request(op1, accepted)),
      ]);
      final decisionId = sameKey.first.id;
      expect(sameKey.map((d) => d.id).toSet(), {decisionId});
      expect(sameKey.every((d) => d.value == accepted), isTrue);
      expect(sameKey.first.identity, identity);
      final rows = await clientA
          .from('recommendation_feedback')
          .select('id, useful, reason_code')
          .eq('task_id', taskAId);
      expect(rows, hasLength(1));
      expect(rows.single['useful'], isNull);
      expect(rows.single['reason_code'], isNull);

      // 2 · Claves distintas en paralelo para la misma identidad: misma fila.
      final ops = [for (var i = 0; i < 8; i++) newInteractionOperationId()];
      final values = [
        for (var i = 0; i < 8; i++) i.isEven ? rejected : accepted,
      ];
      final distinct = await Future.wait([
        for (var i = 0; i < 8; i++)
          (i.isEven ? repoA2 : repoA)
              .recordDecision(request(ops[i], values[i])),
      ]);
      expect(distinct.map((d) => d.id).toSet(), {decisionId});
      expect(
        await clientA
            .from('recommendation_feedback')
            .select('id')
            .eq('task_id', taskAId),
        hasLength(1),
      );
      // Cada clave conserva su propio recibo histórico.
      for (var i = 0; i < 8; i++) {
        final replay = await repoA.recordDecision(request(ops[i], values[i]));
        expect(replay.value, values[i]);
        expect(replay.id, decisionId);
      }

      // 3 · Respuesta perdida y replay antiguo tras un cambio.
      final opReject = newInteractionOperationId();
      await repoA.recordDecision(request(opReject, rejected)); // «se pierde»
      final recovered =
          await repoA2.recordDecision(request(opReject, rejected));
      expect(recovered.id, decisionId);
      expect(recovered.value, rejected);
      final opAccept = newInteractionOperationId();
      await repoA.recordDecision(request(opAccept, accepted));
      final oldReplay = await repoA.recordDecision(request(opReject, rejected));
      expect(oldReplay.value, rejected, reason: 'recibo histórico');
      expect(
        (await repoA.findDecision(identity))!.value,
        accepted,
        reason: 'el replay no revierte el estado vigente',
      );

      // 4 · Carga incompatible con una clave usada.
      await expectLater(
        repoA.recordDecision(request(opAccept, rejected)),
        failure(InteractionIssue.operationConflict),
      );
      // Carreras con la misma clave y cargas distintas: gana una, la otra choca.
      final opRace = newInteractionOperationId();
      final race = await Future.wait([
        repoA
            .recordDecision(request(opRace, accepted))
            .then<Object>((d) => d, onError: (Object e) => e),
        repoA2
            .recordDecision(request(opRace, rejected))
            .then<Object>((d) => d, onError: (Object e) => e),
      ]);
      expect(race.whereType<RecommendationDecision>(), hasLength(1));
      expect(
        race.whereType<InteractionFailure>().map((f) => f.issue),
        [InteractionIssue.operationConflict],
      );

      // 5 · Entradas inválidas y tarea inexistente.
      await expectLater(
        repoA.recordDecision(request('op-sintetica', accepted)),
        failure(InteractionIssue.invalidId),
      );
      final missingTask = RecommendationIdentity(
        taskId: '00000000-0000-4000-a000-0000000010ff',
        suggestedStartAt: identity.suggestedStartAt,
        suggestedMinutes: 20,
      );
      await expectLater(
        repoA.recordDecision(
          request(newInteractionOperationId(), accepted, id: missingTask),
        ),
        failure(InteractionIssue.notFound),
      );

      // 6 · Aislamiento entre usuarios.
      expect(await repoB.findDecision(identity), isNull);
      await expectLater(
        repoB.recordDecision(request(newInteractionOperationId(), accepted)),
        failure(InteractionIssue.notFound),
      );
      expect(
        await clientB
            .from('recommendation_feedback')
            .select('id')
            .eq('id', decisionId),
        isEmpty,
      );
      // B puede usar la misma clave que A sobre su propia tarea.
      final ofB = await repoB.recordDecision(
        request(
          op1,
          accepted,
          id: RecommendationIdentity(
            taskId: taskB['id'] as String,
            suggestedStartAt: identity.suggestedStartAt,
            suggestedMinutes: 20,
          ),
        ),
      );
      expect(ofB.id, isNot(decisionId));
      expect(await repoA.findDecision(ofB.identity), isNull);

      // 7 · Sin DML directo (ni siquiera sobre filas propias).
      for (final attempt in [
        () => clientA.from('recommendation_feedback').insert({
              'user_id': userA.id,
              'task_id': taskAId,
              'suggested_start_at': '2030-03-05T14:00:00Z',
              'suggested_minutes': 20,
              'decision': 'accepted',
            }),
        () => clientA
            .from('recommendation_feedback')
            .update({'useful': true}).eq('id', decisionId),
        () => clientA
            .from('recommendation_feedback')
            .delete()
            .eq('id', decisionId),
      ]) {
        await expectLater(attempt(), throwsA(isA<PostgrestException>()));
      }

      // 8 · Sin sesión: el adaptador y la RPC directa fallan.
      final repoAnon = SupabaseRecommendationDecisionRepository(anonymous);
      await expectLater(
        repoAnon.recordDecision(request(newInteractionOperationId(), accepted)),
        failure(InteractionIssue.unauthenticated),
      );
      await expectLater(
        anonymous.rpc<dynamic>(
          'record_recommendation_decision',
          params: recordDecisionParams(
            request(newInteractionOperationId(), accepted),
          ),
        ),
        throwsA(isA<PostgrestException>()),
      );

      // 9 · Decidir no modificó la tarea.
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
