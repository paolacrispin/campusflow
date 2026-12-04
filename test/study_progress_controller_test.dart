import 'dart:async';

import 'package:dabe_student_planner/domain/models/interaction_failure.dart';
import 'package:dabe_student_planner/domain/models/recommendation_interaction.dart';
import 'package:dabe_student_planner/domain/models/study_session.dart';
import 'package:dabe_student_planner/features/study_progress/study_progress_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/study_progress_harness.dart';

StudyProgressController controllerFor(
  StudyProgressFixture fixture,
  SessionSpy sessions, {
  bool Function()? isSessionCurrent,
}) {
  final controller = StudyProgressController(
    tasks: fixture.tasks,
    sessions: sessions,
    userId: fixture.user,
    isSessionCurrent: isSessionCurrent ?? () => true,
  );
  addTearDown(controller.dispose);
  return controller;
}

void main() {
  test('validates input, captures a UTC interval, and keeps zero pending',
      () async {
    final task = studyTask();
    final fixture = StudyProgressFixture([task]);
    final sessions = SessionSpy(fixture.data);
    final controller = controllerFor(fixture, sessions);
    await controller.openTask(task);
    for (final value in ['0', '-1', '31', '1.5', 'abc']) {
      expect(controller.validateMinutes(value), isNotNull);
      await controller.submit(minutesText: value, endedAt: studyNow);
    }
    await controller.submit(
      minutesText: '10',
      startedAt: studyNow,
      endedAt: studyNow,
    );
    expect(controller.issue, InteractionIssue.invalidInterval);
    expect(sessions.requests, isEmpty);

    await controller.submit(minutesText: '10', endedAt: studyNow);
    final first = sessions.requests.single;
    expect(first.recommendationDecisionId, isNull);
    expect(
      first.startedAt,
      studyNow.toUtc().subtract(const Duration(minutes: 10)),
    );
    expect(first.endedAt, studyNow.toUtc());
    expect(controller.task!.remainingMinutes, 20);

    await controller.submit(
      minutesText: '20',
      startedAt: studyNow.subtract(const Duration(minutes: 25)),
      endedAt: studyNow,
    );
    expect(sessions.requests.last.operationId, isNot(first.operationId));
    expect(controller.task!.remainingMinutes, 0);
    expect(controller.task!.isCompleted, isFalse);
    expect(controller.task!.estimatedMinutes, task.estimatedMinutes);
    expect(await fixture.data.listSessions(task.id), hasLength(2));
    expect(controller.canSubmit, isFalse);
  });

  test('a task completed before entry never sends a request', () async {
    final task = studyTask(completed: true);
    final fixture = StudyProgressFixture([task]);
    final sessions = SessionSpy(fixture.data);
    final controller = controllerFor(fixture, sessions);
    await controller.openTask(task);
    expect(controller.task?.isCompleted, isTrue);
    await controller.submit(minutesText: '10', endedAt: studyNow);
    expect(sessions.requests, isEmpty);
  });

  test('uses the confirmed decision ID and rejects a changed decision',
      () async {
    final task = studyTask();
    final fixture = StudyProgressFixture([task]);
    final sessions = SessionSpy(fixture.data);
    final controller = controllerFor(fixture, sessions);
    final identity = RecommendationIdentity(
      taskId: task.id,
      suggestedStartAt: studyNow,
      suggestedMinutes: 25,
    );
    Future<RecommendationDecision> decide(RecommendationDecisionValue value) =>
        fixture.data.recordDecision(
          RecordRecommendationDecision(
            operationId: value.name,
            identity: identity,
            value: value,
          ),
        );
    final rejected = await decide(RecommendationDecisionValue.rejected);
    await controller.openRecommendation(rejected, task.title);
    expect(controller.phase, StudyProgressPhase.idle);
    await controller.submit(minutesText: '5', endedAt: studyNow);
    expect(sessions.requests, isEmpty);

    final accepted = await decide(RecommendationDecisionValue.accepted);
    await controller.openRecommendation(accepted, task.title);
    await controller.submit(minutesText: '8', endedAt: studyNow);
    expect(sessions.requests.single.recommendationDecisionId, accepted.id);
    expect(sessions.requests.single.minutesWorked, 8);
    expect(controller.task!.remainingMinutes, 22);

    await fixture.data.recordDecision(
      RecordRecommendationDecision(
        operationId: 'reject-again',
        identity: identity,
        value: RecommendationDecisionValue.rejected,
      ),
    );
    await controller.submit(minutesText: '5', endedAt: studyNow);
    expect(controller.issue, InteractionIssue.ineligibleDecision);
    expect(await fixture.data.listSessions(task.id), hasLength(1));
    expect(controller.canSubmit, isFalse);
  });

  test(
      'replays after a lost response, reads current balance, and retries only the read',
      () async {
    final task = studyTask();
    final fixture = StudyProgressFixture([task]);
    var lose = true;
    final sessions = SessionSpy(
      fixture.store.forUser(
        'a',
        afterOperation: () async {
          if (!lose) return;
          lose = false;
          throw const InteractionFailure(InteractionIssue.persistence);
        },
      ),
    );
    final controller = controllerFor(fixture, sessions);
    await controller.openTask(task);
    await controller.submit(minutesText: '10', endedAt: studyNow);
    expect(controller.phase, StudyProgressPhase.saveUncertain);
    final initial = sessions.requests.single;
    controller.clearResolved();
    expect(controller.pendingRequest, same(initial));

    await fixture.data.recordSession(
      RecordStudySession(
        operationId: 'other-client',
        taskId: task.id,
        startedAt: studyNow.subtract(const Duration(minutes: 20)),
        endedAt: studyNow,
        minutesWorked: 7,
      ),
    );
    fixture.tasks.beforeRead = () async => throw StateError('Lectura fallida');
    await controller.retry();
    expect(controller.phase, StudyProgressPhase.refreshFailed);
    expect(sessions.requests.last, same(initial));
    expect(controller.receipt!.remainingMinutes, 20);
    expect(controller.task, isNull);

    fixture.tasks.beforeRead = null;
    await controller.retry();
    expect(sessions.requests, hasLength(2));
    expect(controller.task!.remainingMinutes, 13);
    expect(await fixture.data.listSessions(task.id), hasLength(2));
  });

  test('blocks double submission and ignores completion from a former user',
      () async {
    final task = studyTask();
    final fixture = StudyProgressFixture([task]);
    final gate = Completer<void>();
    final sessions = SessionSpy(
      fixture.store.forUser('a', afterOperation: () => gate.future),
    );
    var active = true;
    final controller =
        controllerFor(fixture, sessions, isSessionCurrent: () => active);
    await controller.openTask(task);
    final saving = controller.submit(minutesText: '10', endedAt: studyNow);
    await controller.submit(minutesText: '10', endedAt: studyNow);
    expect(sessions.requests, hasLength(1));
    expect(controller.phase, StudyProgressPhase.saving);
    active = false;
    gate.complete();
    await saving;
    expect(controller.receipt, isNull);
    expect(controller.taskRefreshVersion, 0);
    expect(controller.canOpen, isFalse);
  });

  test('an older task lookup cannot replace the current task', () async {
    final task = studyTask();
    final other = studyTask(id: 'other', title: 'Otra tarea');
    final fixture = StudyProgressFixture([task, other]);
    final gate = Completer<void>();
    final controller = controllerFor(fixture, SessionSpy(fixture.data));
    fixture.tasks.beforeRead = () => gate.future;
    final old = controller.openTask(task);
    fixture.tasks.beforeRead = null;
    await controller.openTask(other);
    gate.complete();
    await old;
    expect(controller.task!.id, other.id);
  });
}
