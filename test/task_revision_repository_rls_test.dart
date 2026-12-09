import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_recommendation_decision_repository.dart';
import '../lib/data/supabase_recommendation_feedback_repository.dart';
import '../lib/data/supabase_task_repository.dart';
import '../lib/domain/models/interaction_failure.dart';
import '../lib/domain/models/recommendation_interaction.dart';
import '../lib/domain/models/task_failure.dart';
import '../lib/domain/models/task_item.dart';
import '../lib/domain/models/task_patch.dart';
import '../lib/features/interaction_operation_id.dart';
import 'support/in_memory_auth_storage.dart';

/// #59 · Revisión y eliminación lógica contra Supabase real, con datos
/// sintéticos y peticiones simultáneas (cada petición HTTP usa su propia
/// conexión de PostgREST). Mismos modos que
/// test/recommendation_decision_repository_rls_test.dart (local, o desarrollo
/// con `CAMPUSFLOW_TEST_ALLOW_REMOTE=1` y usuarios de prueba fijos).
///
/// Requiere las migraciones hasta 202612090002. Las tareas sintéticas, con
/// título «HU-59 sintética», quedan en la base (algunas eliminadas
/// lógicamente). Se retiran con `supabase/tests/hu59_cleanup_synthetic.sql`.
void main() {
  final env = Platform.environment;
  final afterCutover = env['CAMPUSFLOW_TEST_TASKS_CUTOVER'] == '1';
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

  Matcher taskFailure(TaskIssue issue) => throwsA(
        isA<TaskFailure>().having((f) => f.issue, 'issue', issue),
      );
  Matcher interactionFailure(InteractionIssue issue) => throwsA(
        isA<InteractionFailure>().having((f) => f.issue, 'issue', issue),
      );
  Future<Object> settle(Future<Object?> future) =>
      future.then<Object>((v) => v ?? 'ok', onError: (Object e) => e);

  test(
    'tareas: revisión, carreras, eliminación lógica y aislamiento',
    () async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final generated = 'Synthetic-${suffix}x!';
      final emailA = remote
          ? env['CAMPUSFLOW_TEST_USER_A_EMAIL']!
          : 'tasks-a-$suffix@example.test';
      final passwordA =
          remote ? env['CAMPUSFLOW_TEST_USER_A_PASSWORD']! : generated;
      final emailB = remote
          ? env['CAMPUSFLOW_TEST_USER_B_EMAIL']!
          : 'tasks-b-$suffix@example.test';
      final passwordB =
          remote ? env['CAMPUSFLOW_TEST_USER_B_PASSWORD']! : generated;

      SupabaseClient newClient() => SupabaseClient(
            url,
            anonKey,
            authOptions:
                AuthClientOptions(pkceAsyncStorage: InMemoryAuthStorage()),
          );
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

      final tasksA = SupabaseTaskRepository(clientA);
      final tasksA2 = SupabaseTaskRepository(clientA2);
      final tasksB = SupabaseTaskRepository(clientB);
      final decisionsA = SupabaseRecommendationDecisionRepository(clientA);
      final feedbackA = SupabaseRecommendationFeedbackRepository(clientA);

      var created = 0;
      Future<TaskItem> newTask() => tasksA.createTask(
            TaskItem(
              id: '',
              userId: userA.id,
              title: 'HU-59 sintética $suffix ${++created}',
              dueAt: DateTime.utc(2099, 3, 10, 12),
              estimatedMinutes: 60,
              remainingMinutes: 45,
            ),
          );

      // 1 · El alta fija la revisión 1.
      final t1 = await newTask();
      expect(t1.revision, 1);

      // 2 · Ediciones simultáneas con la misma revisión: gana una sola.
      final edits = await Future.wait([
        for (var i = 0; i < 8; i++)
          settle(
            (i.isEven ? tasksA : tasksA2)
                .patchTask(t1.id, 1, TaskPatch(title: 'HU-59 sintética $i')),
          ),
      ]);
      expect(edits.whereType<TaskItem>(), hasLength(1));
      expect(
        edits.whereType<TaskFailure>().map((f) => f.issue).toSet(),
        {TaskIssue.staleRevision},
      );
      final afterEdit = edits.whereType<TaskItem>().single;
      expect(afterEdit.revision, 2);
      expect(afterEdit.remainingMinutes, 45, reason: 'el título no toca saldo');

      // 3 · Protección del saldo: un ajuste confirmado desde otra sesión hace
      // fallar la edición basada en la revisión anterior.
      final adjusted = await tasksA2.patchTask(
        t1.id,
        2,
        TaskPatch(remainingAdjustment: 25),
      );
      expect(adjusted.remainingMinutes, 25);
      await expectLater(
        tasksA.patchTask(t1.id, 2, TaskPatch(title: 'Con saldo viejo')),
        taskFailure(TaskIssue.staleRevision),
      );
      await expectLater(
        tasksA.patchTask(t1.id, 3, TaskPatch(estimatedMinutes: 20)),
        taskFailure(TaskIssue.remainingAdjustmentRequired),
      );
      expect(
        (await tasksA.getTasks()).singleWhere((t) => t.id == t1.id),
        isA<TaskItem>()
            .having((t) => t.remainingMinutes, 'saldo', 25)
            .having((t) => t.revision, 'revisión', 3),
      );

      // 4 · Carrera edición / cierre / eliminación con la misma revisión.
      final t2 = await newTask();
      final race = await Future.wait([
        settle(
          tasksA.patchTask(t2.id, 1, TaskPatch(title: 'HU-59 sintética e')),
        ),
        settle(tasksA2.setTaskCompleted(t2.id, 1, true)),
        settle(tasksA.softDeleteTask(t2.id, 1)),
      ]);
      expect(race.where((r) => r is! TaskFailure), hasLength(1));
      expect(
        race.whereType<TaskFailure>().map((f) => f.issue),
        everyElement(isIn([TaskIssue.staleRevision, TaskIssue.notFound])),
      );

      // 5 · Carrera decisión nueva / eliminación: la eliminación siempre se
      // confirma; la decisión entra antes o falla con notFound.
      final t3 = await newTask();
      final identity = RecommendationIdentity(
        taskId: t3.id,
        suggestedStartAt: DateTime.utc(2030, 3, 4, 14),
        suggestedMinutes: 20,
      );
      final decisionRace = await Future.wait([
        settle(
          decisionsA.recordDecision(
            RecordRecommendationDecision(
              operationId: newInteractionOperationId(),
              identity: identity,
              value: RecommendationDecisionValue.accepted,
            ),
          ),
        ),
        settle(tasksA2.softDeleteTask(t3.id, 1)),
      ]);
      expect(decisionRace[1], 'ok');
      final decisionOutcome = decisionRace[0];
      expect(
        decisionOutcome is RecommendationDecision ||
            (decisionOutcome is InteractionFailure &&
                decisionOutcome.issue == InteractionIssue.notFound),
        isTrue,
        reason: '$decisionOutcome',
      );
      expect(await decisionsA.findDecision(identity), isNull);

      // 6 · Historia de una tarea eliminada: recibos recuperables, escrituras
      // nuevas rechazadas, lecturas vacías.
      final t4 = await newTask();
      final id4 = RecommendationIdentity(
        taskId: t4.id,
        suggestedStartAt: DateTime.utc(2030, 3, 5, 14),
        suggestedMinutes: 20,
      );
      final decideOp = RecordRecommendationDecision(
        operationId: newInteractionOperationId(),
        identity: id4,
        value: RecommendationDecisionValue.rejected,
      );
      final decision = await decisionsA.recordDecision(decideOp);
      final rateOp = RateRecommendation(
        operationId: newInteractionOperationId(),
        decisionId: decision.id,
        useful: true,
      );
      await feedbackA.rateRecommendation(rateOp);
      await tasksA.softDeleteTask(t4.id, 1);

      expect(
        (await tasksA.getTasks()).map((t) => t.id),
        isNot(contains(t4.id)),
      );
      expect(
        await clientA.from('tasks').select('id').eq('id', t4.id),
        isEmpty,
        reason: 'oculta también por acceso directo',
      );
      expect(await decisionsA.findDecision(id4), isNull);
      await expectLater(
        feedbackA.getFeedback(decision.id),
        interactionFailure(InteractionIssue.notFound),
      );
      expect((await decisionsA.recordDecision(decideOp)).id, decision.id);
      expect((await feedbackA.rateRecommendation(rateOp)).useful, isTrue);
      await expectLater(
        decisionsA.recordDecision(
          RecordRecommendationDecision(
            operationId: newInteractionOperationId(),
            identity: id4,
            value: RecommendationDecisionValue.accepted,
          ),
        ),
        interactionFailure(InteractionIssue.notFound),
      );
      await expectLater(
        feedbackA.rateRecommendation(
          RateRecommendation(
            operationId: newInteractionOperationId(),
            decisionId: decision.id,
            useful: false,
          ),
        ),
        interactionFailure(InteractionIssue.notFound),
      );
      await expectLater(
        tasksA.patchTask(t4.id, 2, TaskPatch(title: 'x')),
        taskFailure(TaskIssue.notFound),
      );
      await expectLater(
        tasksA.softDeleteTask(t4.id, 2),
        taskFailure(TaskIssue.notFound),
      );
      expect(
        (await tasksA.getTasks()).map((t) => t.id),
        isNot(contains(t4.id)),
        reason: 'los reintentos no reactivan la tarea',
      );

      // 7 · Aislamiento entre usuarios.
      expect(
        (await tasksB.getTasks()).map((t) => t.id),
        isNot(contains(t1.id)),
      );
      await expectLater(
        tasksB.patchTask(t1.id, 3, TaskPatch(title: 'de B')),
        taskFailure(TaskIssue.notFound),
      );
      await expectLater(
        tasksB.setTaskCompleted(t1.id, 3, true),
        taskFailure(TaskIssue.notFound),
      );
      await expectLater(
        tasksB.softDeleteTask(t1.id, 3),
        taskFailure(TaskIssue.notFound),
      );

      // 8 · Antes del corte, el trigger todavía protege la revisión de la ruta
      // directa. Después del corte, aun el dueño debe escribir mediante la RPC.
      final directChange = clientA
          .from('tasks')
          .update({'title': 'HU-59 sintética directa'})
          .eq('id', adjusted.id)
          .select()
          .single();
      final TaskItem updated;
      if (afterCutover) {
        await expectLater(
          directChange,
          throwsA(
            isA<PostgrestException>()
                .having((error) => error.code, 'code', '42501'),
          ),
        );
        updated = await tasksA.patchTask(
          adjusted.id,
          adjusted.revision,
          TaskPatch(title: 'HU-59 sintética por revisión'),
        );
      } else {
        updated = TaskItem.fromMap(await directChange);
      }
      expect(updated.revision, 4);
      expect(updated.remainingMinutes, 25);
      await expectLater(
        tasksA.patchTask(t1.id, 3, TaskPatch(title: 'Obsoleta')),
        taskFailure(TaskIssue.staleRevision),
      );

      // 9 · Sin sesión: las RPCs fallan.
      await expectLater(
        anonymous.rpc<dynamic>(
          'soft_delete_task',
          params: {'p_task_id': t1.id, 'p_expected_revision': 4},
        ),
        throwsA(isA<PostgrestException>()),
      );
      expect(
        (await tasksA.getTasks()).singleWhere((t) => t.id == t1.id).revision,
        4,
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
    skip: anonKey.isEmpty || !(local || remote)
        ? 'Requiere Supabase local, o el de desarrollo con '
            'CAMPUSFLOW_TEST_ALLOW_REMOTE=1 y usuarios de prueba fijos.'
        : false,
  );
}
