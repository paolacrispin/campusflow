import 'dart:async';

import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/domain/models/interaction_failure.dart';
import 'package:dabe_student_planner/domain/models/recommendation_interaction.dart';
import 'package:dabe_student_planner/domain/models/study_session.dart';
import 'package:dabe_student_planner/features/recommendations/recommendation_feedback_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/decision_repository_spy.dart';
import 'support/feedback_repository_spy.dart';

final _start = DateTime(2026, 12, 4, 10).toUtc();

Future<RecommendationDecision> _decide(
  InMemoryInteractionRepositories repository, {
  String taskId = 'persistent-1',
  RecommendationDecisionValue value = RecommendationDecisionValue.accepted,
}) =>
    repository.recordDecision(
      RecordRecommendationDecision(
        operationId: '$taskId-${value.name}',
        identity: RecommendationIdentity(
          taskId: taskId,
          suggestedStartAt: _start,
          suggestedMinutes: 25,
        ),
        value: value,
      ),
    );

Future<void> _settle() => Future<void>.delayed(Duration.zero);

RecommendationFeedbackController _controller(
  FeedbackRepositorySpy repo, {
  bool Function()? isSessionCurrent,
}) {
  final controller = RecommendationFeedbackController(
    repo,
    isSessionCurrent: isSessionCurrent ?? () => true,
  );
  addTearDown(controller.dispose);
  return controller;
}

void main() {
  test('null, true and false preserve the decision, task and linked sessions',
      () async {
    final task = syntheticDecisionTask();
    final data = InMemoryStudyInteractions([task]).forUser('a');
    final repo = FeedbackRepositorySpy(data);
    final feedback = _controller(repo);
    feedback.show(null);
    expect(repo.reads, isEmpty);
    expect(feedback.canRate, isFalse);

    final accepted = await _decide(data);
    final session = await data.recordSession(
      RecordStudySession(
        operationId: 'study-before-feedback',
        taskId: task.id,
        startedAt: _start,
        endedAt: _start.add(const Duration(minutes: 12)),
        minutesWorked: 12,
        recommendationDecisionId: accepted.id,
      ),
    );
    final before = await data.getTaskSnapshot(task.id);
    feedback.show(accepted);
    await _settle();
    expect(feedback.feedback!.useful, isNull);
    expect(feedback.canRate, isTrue);

    await feedback.rate(accepted, true, task.title);
    expect(feedback.feedback!.useful, isTrue);
    expect((await data.findDecision(accepted.identity))!.value, accepted.value);

    final rejected =
        await _decide(data, value: RecommendationDecisionValue.rejected);
    expect(rejected.id, accepted.id);
    feedback.show(rejected);
    expect(repo.reads, [accepted.id]);
    expect(feedback.feedback!.useful, isTrue);
    await feedback.rate(rejected, false, task.title);
    expect(feedback.feedback!.useful, isFalse);
    expect((await data.findDecision(accepted.identity))!.value, rejected.value);
    expect(
      repo.writes.map((request) => request.operationId).toSet(),
      hasLength(2),
    );
    final uuidV4 = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    expect(
      repo.writes.map((request) => request.operationId),
      everyElement(matches(uuidV4)),
    );
    expect(
      repo.writes.map((request) => request.decisionId).toSet(),
      {accepted.id},
    );
    final after = await data.getTaskSnapshot(task.id);
    expect(after.toMap(), before.toMap());
    final sessions = await data.listSessions(task.id);
    expect(sessions.single.id, session.session.id);
    expect(sessions.single.recommendationDecisionId, accepted.id);
  });

  test(
      'recovers a lost write, reads the later vote and retries only the failed read',
      () async {
    final task = syntheticDecisionTask();
    final store = InMemoryStudyInteractions([task]);
    final data = store.forUser('a');
    final rejected =
        await _decide(data, value: RecommendationDecisionValue.rejected);
    var lose = false;
    final repo = FeedbackRepositorySpy(
      store.forUser(
        'a',
        afterOperation: () async {
          if (!lose) return;
          lose = false;
          throw const InteractionFailure(InteractionIssue.persistence);
        },
      ),
    );
    final feedback = _controller(repo);
    feedback.show(rejected);
    await _settle();
    expect(feedback.feedback!.useful, isNull);

    lose = true;
    await feedback.rate(rejected, true, task.title);
    final original = repo.writes.single;
    expect(feedback.feedback!.useful, isNull);
    expect(feedback.pendingIssue, InteractionIssue.persistence);
    await data.rateRecommendation(
      RateRecommendation(
        operationId: 'later-vote',
        decisionId: rejected.id,
        useful: false,
      ),
    );
    repo.beforeRead = (_) async =>
        throw const InteractionFailure(InteractionIssue.persistence);
    await feedback.retryWrite();
    expect(repo.writes.last, same(original));
    expect(feedback.checkingReceipt, isTrue);
    expect(feedback.feedback!.useful, isNull);

    repo.beforeRead = null;
    await feedback.retryWrite();
    expect(repo.writes, hasLength(2));
    expect(repo.reads, [rejected.id, rejected.id, rejected.id]);
    expect(feedback.feedback!.useful, isFalse);
    expect(feedback.pendingRequest, isNull);
  });

  test('an older read or pending write cannot replace the visible decision',
      () async {
    final first = syntheticDecisionTask();
    final second = syntheticDecisionTask(id: 'other-task');
    final data = InMemoryStudyInteractions([first, second]).forUser('a');
    final a = await _decide(data);
    final b = await _decide(data, taskId: second.id);
    await data.rateRecommendation(
      RateRecommendation(
        operationId: 'other-vote',
        decisionId: b.id,
        useful: false,
      ),
    );
    final readGate = Completer<void>();
    final writeGate = Completer<void>();
    final repo = FeedbackRepositorySpy(data)
      ..beforeRead = (id) async {
        if (id == a.id) await readGate.future;
      }
      ..beforeWrite = (_) => writeGate.future;
    final feedback = _controller(repo);
    feedback.show(a);
    feedback.show(b);
    await _settle();
    readGate.complete();
    await _settle();
    expect(feedback.feedback!.decisionId, b.id);
    expect(feedback.feedback!.useful, isFalse);

    feedback.show(a);
    await _settle();
    final saving = feedback.rate(a, true, first.title);
    await feedback.rate(a, false, first.title);
    expect(repo.writes, hasLength(1));
    expect(feedback.feedback!.useful, isNull);
    feedback.show(b);
    await _settle();
    expect(feedback.pendingRequest!.decisionId, a.id);
    writeGate.complete();
    await saving;
    expect(feedback.feedback!.decisionId, b.id);
    expect(feedback.feedback!.useful, isFalse);
    expect((await data.getFeedback(a.id)).useful, isTrue);
  });

  test(
      'a definitive write error rereads the current vote before another intention',
      () async {
    final task = syntheticDecisionTask();
    final data = InMemoryStudyInteractions([task]).forUser('a');
    final decision = await _decide(data);
    final repo = FeedbackRepositorySpy(data)
      ..beforeWrite = (_) async =>
          throw const InteractionFailure(InteractionIssue.operationConflict);
    final feedback = _controller(repo);
    feedback.show(decision);
    await _settle();
    await feedback.rate(decision, true, task.title);
    expect(feedback.pendingIssue, InteractionIssue.operationConflict);
    expect(feedback.canRetry, isFalse);
    await feedback.retryWrite();
    expect(repo.writes, hasLength(1));
    await data.rateRecommendation(
      RateRecommendation(
        operationId: 'other-client',
        decisionId: decision.id,
        useful: false,
      ),
    );
    feedback.dismissWriteError();
    await _settle();
    expect(feedback.feedback!.useful, isFalse);
    expect(feedback.canRate, isTrue);
  });

  test('ignores late replies after a signed-in session changes', () async {
    final data =
        InMemoryStudyInteractions([syntheticDecisionTask()]).forUser('a');
    final decision = await _decide(data);
    final gate = Completer<void>();
    final repo = FeedbackRepositorySpy(data)..beforeWrite = (_) => gate.future;
    var active = true;
    final feedback = _controller(repo, isSessionCurrent: () => active);
    feedback.show(decision);
    await _settle();
    final saving = feedback.rate(decision, true, 'Ensayo');
    active = false;
    gate.complete();
    await saving;
    expect(feedback.feedback!.useful, isNull);
    expect(feedback.canRate, isFalse);
  });
}
