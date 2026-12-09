import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_recommendation_decision_repository.dart';
import '../lib/data/supabase_study_session_repository.dart';
import '../lib/data/supabase_task_repository.dart';
import '../lib/domain/models/interaction_failure.dart';
import '../lib/domain/models/recommendation_interaction.dart';
import '../lib/domain/models/study_session.dart';
import '../lib/domain/models/task_failure.dart';
import '../lib/domain/models/task_item.dart';
import '../lib/domain/models/task_patch.dart';
import '../lib/domain/repositories/recommendation_interaction_repositories.dart';
import '../lib/features/interaction_operation_id.dart';
import 'support/in_memory_auth_storage.dart';

/// HU-11 / #12 · Sesiones de estudio contra Supabase real, con datos
/// sintéticos y peticiones simultáneas (cada petición HTTP usa su propia
/// conexión de PostgREST). Mismos modos que
/// test/recommendation_decision_repository_rls_test.dart (local, o desarrollo
/// con `CAMPUSFLOW_TEST_ALLOW_REMOTE=1` y usuarios de prueba fijos).
///
/// Requiere las migraciones hasta 202612090004. Las tareas sintéticas, con
/// título «HU-11 sintética», quedan en la base. Se retiran con
/// `supabase/tests/hu11_cleanup_synthetic.sql`.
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
  Future<Object> settle(Future<Object?> future) =>
      future.then<Object>((v) => v ?? 'ok', onError: (Object e) => e);
  InteractionIssue? issueOf(Object outcome) =>
      outcome is InteractionFailure ? outcome.issue : null;

  test(
    'sesiones: descuento atómico, carreras, recibos y aislamiento',
    () async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final generated = 'Synthetic-${suffix}x!';
      final emailA = remote
          ? env['CAMPUSFLOW_TEST_USER_A_EMAIL']!
          : 'sessions-a-$suffix@example.test';
      final passwordA =
          remote ? env['CAMPUSFLOW_TEST_USER_A_PASSWORD']! : generated;
      final emailB = remote
          ? env['CAMPUSFLOW_TEST_USER_B_EMAIL']!
          : 'sessions-b-$suffix@example.test';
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

      final sessionsA = SupabaseStudySessionRepository(clientA);
      final sessionsA2 = SupabaseStudySessionRepository(clientA2);
      final sessionsB = SupabaseStudySessionRepository(clientB);
      final tasksA = SupabaseTaskRepository(clientA);
      final tasksA2 = SupabaseTaskRepository(clientA2);
      final tasksB = SupabaseTaskRepository(clientB);
      final decisionsA = SupabaseRecommendationDecisionRepository(clientA);
      final decisionsA2 = SupabaseRecommendationDecisionRepository(clientA2);

      var created = 0;
      Future<TaskItem> newTask(
        SupabaseTaskRepository repo,
        String userId, {
        int remaining = 45,
      }) =>
          repo.createTask(
            TaskItem(
              id: '',
              userId: userId,
              title: 'HU-11 sintética $suffix ${++created}',
              dueAt: DateTime.utc(2099, 3, 10, 12),
              estimatedMinutes: 60,
              remainingMinutes: remaining,
            ),
          );
      Future<TaskItem> current(String id) async =>
          (await tasksA.getTasks()).singleWhere((t) => t.id == id);

      var slot = 0;
      RecordStudySession session(
        String taskId,
        int minutes, {
        String? op,
        String? decision,
      }) {
        final start = DateTime.utc(2030, 3, 4, 8).add(Duration(hours: ++slot));
        return RecordStudySession(
          operationId: op ?? newInteractionOperationId(),
          taskId: taskId,
          startedAt: start,
          endedAt: start.add(Duration(minutes: minutes + 5)),
          minutesWorked: minutes,
          recommendationDecisionId: decision,
        );
      }

      Future<RecommendationDecision> decide(
        RecommendationDecisionRepository repo,
        String taskId,
        int minutes,
        RecommendationDecisionValue value,
      ) =>
          repo.recordDecision(
            RecordRecommendationDecision(
              operationId: newInteractionOperationId(),
              identity: RecommendationIdentity(
                taskId: taskId,
                suggestedStartAt: DateTime.utc(2030, 3, 4, 14),
                suggestedMinutes: minutes,
              ),
              value: value,
            ),
          );
      const accepted = RecommendationDecisionValue.accepted;
      const rejected = RecommendationDecisionValue.rejected;

      // 1 · Sesiones simultáneas que exceden el saldo: solo entran las que
      // caben, sin saldo negativo ni descuentos dobles.
      final t1 = await newTask(tasksA, userA.id);
      final burst = await Future.wait([
        for (var i = 0; i < 8; i++)
          settle(
            (i.isEven ? sessionsA : sessionsA2).recordSession(
              session(t1.id, 10),
            ),
          ),
      ]);
      final ok = burst.whereType<StudySessionReceipt>().toList();
      expect(ok, hasLength(4));
      expect(ok.map((r) => r.remainingMinutes).toSet(), {35, 25, 15, 5});
      expect(
        burst.whereType<InteractionFailure>().map((f) => f.issue).toSet(),
        {InteractionIssue.insufficientRemaining},
      );
      final afterBurst = await current(t1.id);
      expect(afterBurst.remainingMinutes, 5);
      expect(afterBurst.revision, 5, reason: 'una revisión por sesión');
      expect(afterBurst.status, 'pending');

      // 2 · Misma clave en paralelo: un solo descuento.
      final t2 = await newTask(tasksA, userA.id);
      final same = session(t2.id, 10);
      final sameKey = await Future.wait([
        for (var i = 0; i < 6; i++)
          (i.isEven ? sessionsA : sessionsA2).recordSession(same),
      ]);
      expect(sameKey.map((r) => r.session.id).toSet(), hasLength(1));
      expect(sameKey.every((r) => r.remainingMinutes == 35), isTrue);
      expect((await current(t2.id)).remainingMinutes, 35);

      // 3 · Respuesta perdida y reintento: mismo recibo, sin otro descuento ni
      // revisión nueva.
      final lost = session(t2.id, 5);
      final first = await sessionsA.recordSession(lost); // «se pierde»
      final revBefore = (await current(t2.id)).revision;
      final retried = await sessionsA2.recordSession(lost);
      expect(retried.session.id, first.session.id);
      expect(retried.remainingMinutes, 30);
      expect((await current(t2.id)).revision, revBefore);

      // 4 · Misma clave con otra carga.
      await expectLater(
        sessionsA.recordSession(
          RecordStudySession(
            operationId: lost.operationId,
            taskId: lost.taskId,
            startedAt: lost.startedAt,
            endedAt: lost.endedAt,
            minutesWorked: 6,
          ),
        ),
        failure(InteractionIssue.operationConflict),
      );

      // 5 · Sesiones vinculadas: varias por decisión, minutos distintos de los
      // sugeridos; decisiones no elegibles.
      final dAcc = await decide(decisionsA, t2.id, 20, accepted);
      final dRej = await decide(decisionsA, t2.id, 25, rejected);
      final linked1 =
          await sessionsA.recordSession(session(t2.id, 7, decision: dAcc.id));
      final linked2 =
          await sessionsA.recordSession(session(t2.id, 3, decision: dAcc.id));
      expect(linked1.session.recommendationDecisionId, dAcc.id);
      expect(linked2.remainingMinutes, 20);
      await expectLater(
        sessionsA.recordSession(session(t2.id, 1, decision: dRej.id)),
        failure(InteractionIssue.ineligibleDecision),
      );
      final otherTask = await newTask(tasksA, userA.id);
      final dOther = await decide(decisionsA, otherTask.id, 20, accepted);
      await expectLater(
        sessionsA.recordSession(session(t2.id, 1, decision: dOther.id)),
        failure(InteractionIssue.notFound),
      );
      // Cambiar entre ID y null con una clave usada: conflicto.
      final linkedOp = session(t2.id, 2, decision: dAcc.id);
      await sessionsA.recordSession(linkedOp);
      await expectLater(
        sessionsA.recordSession(
          RecordStudySession(
            operationId: linkedOp.operationId,
            taskId: linkedOp.taskId,
            startedAt: linkedOp.startedAt,
            endedAt: linkedOp.endedAt,
            minutesWorked: linkedOp.minutesWorked,
          ),
        ),
        failure(InteractionIssue.operationConflict),
      );

      // 6 · Carrera rechazar decisión / sesión vinculada: la sesión entra
      // antes (y conserva el vínculo) o falla con ineligibleDecision.
      final t3 = await newTask(tasksA, userA.id);
      for (var round = 0; round < 4; round++) {
        final d = await decide(decisionsA, t3.id, 30 + round, accepted);
        final outcome = await Future.wait([
          settle(sessionsA.recordSession(session(t3.id, 2, decision: d.id))),
          settle(decide(decisionsA2, t3.id, 30 + round, rejected)),
        ]);
        expect(outcome[1], isA<RecommendationDecision>());
        final s = outcome[0];
        expect(
          s is StudySessionReceipt ||
              issueOf(s) == InteractionIssue.ineligibleDecision,
          isTrue,
          reason: '$s',
        );
        if (s is StudySessionReceipt) {
          expect(s.session.recommendationDecisionId, d.id);
        }
      }

      // 7 · Carrera sesión / ajuste de saldo con la misma revisión.
      final t4 = await newTask(tasksA, userA.id);
      final adjustRace = await Future.wait([
        settle(sessionsA.recordSession(session(t4.id, 10))),
        settle(tasksA2.patchTask(t4.id, 1, TaskPatch(remainingAdjustment: 30))),
      ]);
      final sessionOk = adjustRace[0] is StudySessionReceipt;
      final patchOk = adjustRace[1] is TaskItem;
      expect(sessionOk, isTrue, reason: 'la sesión valida el saldo vigente');
      if (patchOk) {
        expect((await current(t4.id)).remainingMinutes, 20);
      } else {
        expect(
          (adjustRace[1] as TaskFailure).issue,
          TaskIssue.staleRevision,
        );
        expect((await current(t4.id)).remainingMinutes, 35);
      }

      // 8 · Carrera sesión / completar: gana una.
      final t5 = await newTask(tasksA, userA.id);
      final closeRace = await Future.wait([
        settle(sessionsA.recordSession(session(t5.id, 10))),
        settle(tasksA2.setTaskCompleted(t5.id, 1, true)),
      ]);
      expect(
        closeRace.where((o) => o is! TaskFailure && o is! InteractionFailure),
        hasLength(1),
      );
      if (closeRace[1] is TaskItem) {
        expect(issueOf(closeRace[0]), InteractionIssue.taskCompleted);
      } else {
        expect((closeRace[1] as TaskFailure).issue, TaskIssue.staleRevision);
      }

      // 9 · Carrera sesión / eliminación: gana una.
      final t6 = await newTask(tasksA, userA.id);
      final deleteRace = await Future.wait([
        settle(sessionsA.recordSession(session(t6.id, 10))),
        settle(tasksA2.softDeleteTask(t6.id, 1)),
      ]);
      if (deleteRace[1] == 'ok') {
        expect(issueOf(deleteRace[0]), InteractionIssue.notFound);
      } else {
        expect(deleteRace[0], isA<StudySessionReceipt>());
        expect((deleteRace[1] as TaskFailure).issue, TaskIssue.staleRevision);
      }

      // 10 · Saldo cero: la tarea sigue pendiente; más minutos fallan.
      final t7 = await newTask(tasksA, userA.id, remaining: 15);
      final zero = await sessionsA.recordSession(session(t7.id, 15));
      expect(zero.remainingMinutes, 0);
      expect((await current(t7.id)).status, 'pending');
      await expectLater(
        sessionsA.recordSession(session(t7.id, 1)),
        failure(InteractionIssue.insufficientRemaining),
      );

      // 11 · Historial: inicio descendente, incluye tareas completadas.
      final history = await sessionsA.listSessions(t2.id);
      expect(history, hasLength(5));
      for (var i = 1; i < history.length; i++) {
        expect(
          history[i - 1]
              .details
              .startedAt
              .isBefore(history[i].details.startedAt),
          isFalse,
        );
      }
      final t2now = await current(t2.id);
      await tasksA.setTaskCompleted(t2.id, t2now.revision, true);
      expect(await sessionsA.listSessions(t2.id), hasLength(5));
      await expectLater(
        sessionsA.recordSession(session(t2.id, 1)),
        failure(InteractionIssue.taskCompleted),
      );

      // 12 · Tarea eliminada: oculta, sin sesiones nuevas, recibo recuperable
      // sin otro descuento.
      final t8 = await newTask(tasksA, userA.id);
      final before = session(t8.id, 10);
      final kept = await sessionsA.recordSession(before);
      await tasksA.softDeleteTask(t8.id, 2);
      await expectLater(
        sessionsA.listSessions(t8.id),
        failure(InteractionIssue.notFound),
      );
      await expectLater(
        sessionsA.recordSession(session(t8.id, 5)),
        failure(InteractionIssue.notFound),
      );
      final replay = await sessionsA2.recordSession(before);
      expect(replay.session.id, kept.session.id);
      expect(replay.remainingMinutes, 35);

      // 13 · Aislamiento.
      final taskB = await newTask(tasksB, userB.id);
      await expectLater(
        sessionsB.recordSession(session(t1.id, 1)),
        failure(InteractionIssue.notFound),
      );
      await expectLater(
        sessionsB.listSessions(t1.id),
        failure(InteractionIssue.notFound),
      );
      await expectLater(
        sessionsB.recordSession(session(taskB.id, 1, decision: dAcc.id)),
        failure(InteractionIssue.notFound),
      );
      expect(
        await clientB.from('study_sessions').select('id').eq('task_id', t1.id),
        isEmpty,
      );
      // B usa la misma clave que A sobre su propia tarea.
      final ofB = await sessionsB.recordSession(
        RecordStudySession(
          operationId: same.operationId,
          taskId: taskB.id,
          startedAt: same.startedAt,
          endedAt: same.endedAt,
          minutesWorked: 10,
        ),
      );
      expect(ofB.remainingMinutes, 35);

      // 14 · Sin escrituras directas y sin sesión.
      await expectLater(
        clientA.from('study_sessions').insert({
          'user_id': userA.id,
          'task_id': t1.id,
          'started_at': '2030-03-04T14:00:00Z',
          'minutes_worked': 1,
        }),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(
        anonymous.rpc<dynamic>(
          'record_study_session',
          params: recordSessionParams(session(t1.id, 1)),
        ),
        throwsA(isA<PostgrestException>()),
      );
      expect((await current(t1.id)).remainingMinutes, 5);
    },
    timeout: const Timeout(Duration(minutes: 4)),
    skip: anonKey.isEmpty || !(local || remote)
        ? 'Requiere Supabase local, o el de desarrollo con '
            'CAMPUSFLOW_TEST_ALLOW_REMOTE=1 y usuarios de prueba fijos.'
        : false,
  );
}
