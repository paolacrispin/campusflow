import 'dart:async';

import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/domain/models.dart' as engine;
import 'package:dabe_student_planner/domain/models/interaction_failure.dart';
import 'package:dabe_student_planner/domain/models/recommendation_interaction.dart';
import 'package:dabe_student_planner/domain/models/study_session.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/task_item_adapter.dart';
import 'package:flutter_test/flutter_test.dart';

final start = DateTime.parse('2026-12-04T10:00:00-04:00');

TaskItem task(String id, String userId, {String status = 'pending'}) =>
    TaskItem(
      id: id,
      userId: userId,
      title: 'Tarea sintética',
      dueAt: start.add(const Duration(days: 1)),
      estimatedMinutes: 60,
      remainingMinutes: 30,
      status: status,
    );

RecommendationIdentity key({
  String taskId = 'task-a',
  DateTime? at,
  int minutes = 20,
}) =>
    RecommendationIdentity(
      taskId: taskId,
      suggestedStartAt: at ?? start,
      suggestedMinutes: minutes,
    );

RecordRecommendationDecision decide(
  String operationId, {
  RecommendationDecisionValue value = RecommendationDecisionValue.accepted,
  RecommendationIdentity? identity,
}) =>
    RecordRecommendationDecision(
      operationId: operationId,
      identity: identity ?? key(),
      value: value,
    );

RecordStudySession study(
  String operationId, {
  String taskId = 'task-a',
  int minutes = 20,
  DateTime? at,
  DateTime? end,
  String? recommendationDecisionId,
}) =>
    RecordStudySession(
      operationId: operationId,
      taskId: taskId,
      startedAt: at ?? start,
      endedAt: end ?? start.add(const Duration(minutes: 30)),
      minutesWorked: minutes,
      recommendationDecisionId: recommendationDecisionId,
    );

Matcher failsWith(InteractionIssue issue) => throwsA(
      isA<InteractionFailure>().having((e) => e.issue, 'issue', issue),
    );

void main() {
  late InMemoryStudyInteractions store;
  late InMemoryInteractionRepositories a;
  late InMemoryInteractionRepositories b;

  setUp(() {
    store = InMemoryStudyInteractions([
      task('task-a', 'a'),
      task('other-task-a', 'a'),
      task('task-b', 'b'),
      task('done', 'a', status: 'done'),
    ]);
    a = store.forUser('a');
    b = store.forUser('b');
  });

  test('identity uses the persisted task and suggestion, with UTC equality',
      () {
    final day = DateTime(2026, 12, 4);
    final recommendation = engine.Recommendation(
      task: toEngineTask(task('task-a', 'a')),
      slot: engine.FreeSlot(day, 600, 660),
      suggestedMinutes: 20,
      reason: 'Motivo sintético',
    );
    final local = day.add(const Duration(minutes: 600));
    final identity = RecommendationIdentity.fromRecommendation(recommendation);
    expect(identity, key(at: local));
    expect(identity, key(at: local.toUtc()));
    expect(identity.hashCode, key(at: local).hashCode);
    expect(identity.suggestedStartAt.isUtc, isTrue);
    expect(identity, isNot(key(at: local, minutes: 21)));
    expect(identity, isNot(key(at: local, taskId: 'task-b')));
    expect(identity, isNot(key(at: local.add(const Duration(minutes: 1)))));
    expect(key(at: start.toLocal()), key(at: start));
  });

  test('models reject blank IDs, nonpositive minutes and invalid intervals',
      () {
    expect(() => key(taskId: ' '), failsWith(InteractionIssue.invalidId));
    expect(() => key(minutes: 0), failsWith(InteractionIssue.invalidMinutes));
    expect(() => decide(''), failsWith(InteractionIssue.invalidId));
    expect(() => study('  '), failsWith(InteractionIssue.invalidId));
    expect(
      () => study('1', recommendationDecisionId: ' '),
      failsWith(InteractionIssue.invalidId),
    );
    expect(
      () => study('1', minutes: 0),
      failsWith(InteractionIssue.invalidMinutes),
    );
    expect(
      () => study('1', minutes: -1),
      failsWith(InteractionIssue.invalidMinutes),
    );
    expect(
      () => study('1', end: start.toLocal()),
      failsWith(InteractionIssue.invalidInterval),
    );
    expect(
      () => study('1', end: start.subtract(const Duration(seconds: 1))),
      failsWith(InteractionIssue.invalidInterval),
    );
    expect(
      () => RateRecommendation(operationId: 'op', decisionId: '', useful: true),
      failsWith(InteractionIssue.invalidId),
    );
  });

  test('parallel decisions share ID and stale replays preserve the change',
      () async {
    expect(await a.findDecision(key()), isNull);
    final results = await Future.wait([
      a.recordDecision(decide('accept')),
      a.recordDecision(decide('accept')),
      a.recordDecision(
        decide('also-accept', identity: key(at: start.toLocal())),
      ),
    ]);
    final accepted = results.first;
    expect(results.map((r) => r.id).toSet(), {accepted.id});
    expect(accepted.value, RecommendationDecisionValue.accepted);
    expect((await a.getFeedback(accepted.id)).useful, isNull);

    final rejected = await a.recordDecision(
      decide('reject', value: RecommendationDecisionValue.rejected),
    );
    expect(rejected.id, accepted.id);
    expect(rejected.value, RecommendationDecisionValue.rejected);
    expect((await a.recordDecision(decide('accept'))).value, accepted.value);
    expect((await a.findDecision(key()))!.value, rejected.value);
    await expectLater(
      a.recordDecision(decide('accept', value: rejected.value)),
      failsWith(InteractionIssue.operationConflict),
    );
    final unchanged = await a.getTaskSnapshot('task-a');
    expect(unchanged.remainingMinutes, 30);
    expect(unchanged.status, 'pending');
    expect(await a.listSessions('task-a'), isEmpty);
  });

  test('study receipts recover a lost response and preserve confirmed balance',
      () async {
    var loseResponse = true;
    final delayed = store.forUser(
      'a',
      afterOperation: () async {
        if (loseResponse) {
          loseResponse = false;
          throw const InteractionFailure(InteractionIssue.persistence);
        }
      },
    );
    await expectLater(
      delayed.recordSession(study('lost')),
      failsWith(InteractionIssue.persistence),
    );
    final sessions = await a.listSessions('task-a');
    expect(sessions, hasLength(1));
    expect(sessions.single.details.startedAt.isUtc, isTrue);
    expect(sessions.single.details.endedAt.isUtc, isTrue);
    final another = await a.recordSession(study('new', minutes: 10));
    expect(another.remainingMinutes, 0);

    final retry = await a.recordSession(study('lost', at: start.toLocal()));
    expect(retry.session.id, sessions.single.id);
    expect(retry.remainingMinutes, 10);
    expect(await a.listSessions('task-a'), hasLength(2));
    final current = await a.getTaskSnapshot('task-a');
    expect(current.remainingMinutes, 0);
    expect(current.estimatedMinutes, 60);
    expect(current.status, 'pending');
    await expectLater(
      a.recordSession(study('lost', minutes: 19)),
      failsWith(InteractionIssue.operationConflict),
    );
  });

  test('simultaneous sessions serialize at the available balance', () async {
    Future<Object> capture(RecordStudySession request) async {
      try {
        return await a.recordSession(request);
      } on InteractionFailure catch (failure) {
        return failure.issue;
      }
    }

    final results = await Future.wait([
      capture(study('one')),
      capture(study('two')),
    ]);
    expect(
      results.whereType<StudySessionReceipt>().single.remainingMinutes,
      10,
    );
    expect(
      results.whereType<InteractionIssue>().single,
      InteractionIssue.insufficientRemaining,
    );
    expect(await a.listSessions('task-a'), hasLength(1));
    final duplicate = await Future.wait([
      a.recordSession(study('three', minutes: 10)),
      a.recordSession(study('three', minutes: 10)),
    ]);
    expect(duplicate.first.session.id, duplicate.last.session.id);
    expect(duplicate.every((r) => r.remainingMinutes == 0), isTrue);
    expect(await a.listSessions('task-a'), hasLength(2));
    await expectLater(
      a.recordSession(study('zero-balance', minutes: 1)),
      failsWith(InteractionIssue.insufficientRemaining),
    );
    await expectLater(
      a.recordSession(study('completed', taskId: 'done')),
      failsWith(InteractionIssue.taskCompleted),
    );
    expect(await a.listSessions('done'), isEmpty);
  });

  test('a session can be recorded independently of a rejected decision',
      () async {
    await a.recordDecision(
      decide('reject', value: RecommendationDecisionValue.rejected),
    );
    final receipt = await a.recordSession(study('independent'));
    expect(receipt.session.recommendationDecisionId, isNull);
    expect(receipt.remainingMinutes, 10);
    expect((await a.listSessions('task-a')).single.id, receipt.session.id);
  });

  test('linked sessions require an accepted decision for the same owned task',
      () async {
    final rejected = await a.recordDecision(
      decide('reject', value: RecommendationDecisionValue.rejected),
    );
    final otherTask = await a.recordDecision(
      decide('other-task', identity: key(taskId: 'other-task-a')),
    );
    final foreign = await b.recordDecision(
      decide('foreign', identity: key(taskId: 'task-b')),
    );
    final valid = await a.recordDecision(
      decide('accepted', identity: key(minutes: 25)),
    );
    for (final decisionId in ['missing', otherTask.id, foreign.id]) {
      await expectLater(
        a.recordSession(study('link', recommendationDecisionId: decisionId)),
        failsWith(InteractionIssue.notFound),
      );
    }
    await expectLater(
      a.recordSession(study('link', recommendationDecisionId: rejected.id)),
      failsWith(InteractionIssue.ineligibleDecision),
    );
    expect(await a.listSessions('task-a'), isEmpty);
    expect((await a.getTaskSnapshot('task-a')).remainingMinutes, 30);

    final receipt = await a.recordSession(
      study('link', recommendationDecisionId: valid.id),
    );
    expect(receipt.session.recommendationDecisionId, valid.id);
    expect(receipt.session.details.minutesWorked, 20);
    expect(valid.identity.suggestedMinutes, 25);
    expect(receipt.remainingMinutes, 10);
  });

  test('one decision can link concurrent sessions and deduplicate retries',
      () async {
    final decision = await a.recordDecision(decide('accepted'));
    final first = study('first', recommendationDecisionId: decision.id);
    final second = study(
      'second',
      minutes: 10,
      recommendationDecisionId: decision.id,
    );
    final results = await Future.wait([
      a.recordSession(first),
      a.recordSession(first),
      a.recordSession(second),
    ]);
    expect(results[0].session.id, results[1].session.id);
    expect(results[0].remainingMinutes, results[1].remainingMinutes);
    expect(results[0].session.id, isNot(results[2].session.id));
    final sessions = await a.listSessions('task-a');
    expect(sessions, hasLength(2));
    final linkedDecisions = sessions.map((s) => s.recommendationDecisionId);
    expect(linkedDecisions.toSet(), {decision.id});
    final task = await a.getTaskSnapshot('task-a');
    expect(task.remainingMinutes, 0);
    expect(task.status, 'pending');
  });

  test('idempotency includes the link and preserves it after rejection',
      () async {
    final decision = await a.recordDecision(decide('accepted'));
    final another = await a.recordDecision(
      decide('another', identity: key(minutes: 30)),
    );
    final request = study('session', recommendationDecisionId: decision.id);
    final receipt = await a.recordSession(request);
    for (final changedId in [null, another.id]) {
      await expectLater(
        a.recordSession(study('session', recommendationDecisionId: changedId)),
        failsWith(InteractionIssue.operationConflict),
      );
    }

    await a.recordDecision(
      decide('reject', value: RecommendationDecisionValue.rejected),
    );
    final replay = await a.recordSession(request);
    expect(replay.session.id, receipt.session.id);
    expect(replay.session.recommendationDecisionId, decision.id);
    expect(replay.remainingMinutes, receipt.remainingMinutes);
    await expectLater(
      a.recordSession(
        study('new', minutes: 1, recommendationDecisionId: decision.id),
      ),
      failsWith(InteractionIssue.ineligibleDecision),
    );
    expect(
      (await a.listSessions('task-a')).single.recommendationDecisionId,
      decision.id,
    );
    expect((await a.getTaskSnapshot('task-a')).remainingMinutes, 10);
  });

  test('rating updates independently and an older retry cannot revert it',
      () async {
    final decision = await a.recordDecision(decide('accept'));
    await a.recordSession(study('study'));
    final positive = RateRecommendation(
      operationId: 'positive',
      decisionId: decision.id,
      useful: true,
    );
    expect((await a.getFeedback(decision.id)).useful, isNull);
    expect((await a.rateRecommendation(positive)).useful, isTrue);
    await a.recordDecision(
      decide('reject', value: RecommendationDecisionValue.rejected),
    );
    expect((await a.getFeedback(decision.id)).useful, isTrue);
    final negative = RateRecommendation(
      operationId: 'negative',
      decisionId: decision.id,
      useful: false,
    );
    final replies = await Future.wait(
      [a.rateRecommendation(negative), a.rateRecommendation(negative)],
    );
    expect(
      replies.every((r) => r.decisionId == decision.id && r.useful == false),
      isTrue,
    );
    expect((await a.rateRecommendation(positive)).useful, isTrue);
    expect((await a.getFeedback(decision.id)).useful, isFalse);
    expect(
      (await a.findDecision(key()))!.value,
      RecommendationDecisionValue.rejected,
    );
    expect((await a.getTaskSnapshot('task-a')).remainingMinutes, 10);
    expect(await a.listSessions('task-a'), hasLength(1));
    await expectLater(
      a.rateRecommendation(
        RateRecommendation(
          operationId: 'positive',
          decisionId: decision.id,
          useful: false,
        ),
      ),
      failsWith(InteractionIssue.operationConflict),
    );
  });

  test('synthetic users cannot access one another and keys are user scoped',
      () async {
    final decision = await a.recordDecision(decide('same'));
    expect(await b.findDecision(key()), isNull);
    await expectLater(
      b.recordDecision(decide('same')),
      failsWith(InteractionIssue.notFound),
    );
    await expectLater(
      b.getFeedback(decision.id),
      failsWith(InteractionIssue.notFound),
    );
    await expectLater(
      b.rateRecommendation(
        RateRecommendation(
          operationId: 'rate',
          decisionId: decision.id,
          useful: false,
        ),
      ),
      failsWith(InteractionIssue.notFound),
    );
    await expectLater(
      b.recordSession(study('same')),
      failsWith(InteractionIssue.notFound),
    );
    await expectLater(
      b.listSessions('task-a'),
      failsWith(InteractionIssue.notFound),
    );
    await expectLater(
      a.recordSession(study('missing', taskId: 'missing')),
      failsWith(InteractionIssue.notFound),
    );
    final other =
        await b.recordDecision(decide('same', identity: key(taskId: 'task-b')));
    expect(other.id, isNot(decision.id));
    await a.recordSession(study('same'));
    await b.recordSession(study('same', taskId: 'task-b'));
    expect(await b.listSessions('task-b'), hasLength(1));
    expect(await a.listSessions('task-a'), hasLength(1));

    final signedOut = store.forUser(null);
    await expectLater(
      signedOut.findDecision(key()),
      failsWith(InteractionIssue.unauthenticated),
    );
    await expectLater(
      signedOut.getFeedback(decision.id),
      failsWith(InteractionIssue.unauthenticated),
    );
    await expectLater(
      signedOut.listSessions('task-a'),
      failsWith(InteractionIssue.unauthenticated),
    );
  });

  test('fake can delay a request or fail it before writing', () async {
    final gate = Completer<void>();
    final waiting = store.forUser('a', beforeOperation: () => gate.future);
    final pending = waiting.recordDecision(decide('accept'));
    expect(await a.findDecision(key()), isNull);
    gate.complete();
    expect((await pending).value, RecommendationDecisionValue.accepted);

    final failing = store.forUser(
      'a',
      beforeOperation: () async {
        throw const InteractionFailure(InteractionIssue.persistence);
      },
    );
    await expectLater(
      failing.recordSession(study('retry')),
      failsWith(InteractionIssue.persistence),
    );
    expect(await a.listSessions('task-a'), isEmpty);
    expect((await a.recordSession(study('retry'))).remainingMinutes, 10);
  });
}
