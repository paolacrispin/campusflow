import 'dart:async';

import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/domain/models.dart';
import 'package:dabe_student_planner/domain/models/interaction_failure.dart';
import 'package:dabe_student_planner/domain/models/recommendation_interaction.dart';
import 'package:dabe_student_planner/domain/task_item_adapter.dart';
import 'package:dabe_student_planner/features/recommendations/recommendation_decisions_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/decision_repository_spy.dart';

Recommendation recommendation([String id = 'persistent-1']) => Recommendation(
      task: toEngineTask(syntheticDecisionTask(id: id)),
      slot: FreeSlot(DateTime(2026, 11, 30), 615, 705),
      suggestedMinutes: 60,
      reason: 'Prioridad alta',
    );

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('writes confirmed decisions with fresh UUIDs and leaves work unchanged',
      () async {
    final store = InMemoryStudyInteractions([syntheticDecisionTask()]);
    final fake = store.forUser('a');
    final repo = DecisionRepositorySpy(fake);
    final controller = RecommendationDecisionsController(repo);
    addTearDown(controller.dispose);
    final shown = recommendation();
    controller.show(shown);
    expect(controller.loading, isTrue);
    await settle();
    expect(controller.canChoose, isTrue);
    expect(controller.decision, isNull);

    await controller.choose(RecommendationDecisionValue.accepted, 'Ensayo');
    final accepted = controller.decision!;
    expect(accepted.value, RecommendationDecisionValue.accepted);
    await controller.choose(RecommendationDecisionValue.rejected, 'Ensayo');
    expect(controller.decision!.value, RecommendationDecisionValue.rejected);
    expect(controller.decision!.id, accepted.id);
    expect(repo.writes.map((write) => write.operationId).toSet(), hasLength(2));
    expect(
      repo.writes.first.operationId,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(
      repo.writes.first.identity,
      RecommendationIdentity.fromRecommendation(shown),
    );
    final task = await fake.getTaskSnapshot(shown.task.id);
    expect(task.remainingMinutes, 120);
    expect(task.isCompleted, isFalse);
    expect(await fake.listSessions(task.id), isEmpty);
    expect((await fake.getFeedback(accepted.id)).useful, isNull);
  });

  test('lost write response replays exact command and reads the current state',
      () async {
    final store = InMemoryStudyInteractions([syntheticDecisionTask()]);
    var loseResponse = false;
    final repo = DecisionRepositorySpy(
      store.forUser(
        'a',
        afterOperation: () async {
          if (loseResponse) {
            loseResponse = false;
            throw const InteractionFailure(InteractionIssue.persistence);
          }
        },
      ),
    );
    final controller = RecommendationDecisionsController(repo);
    addTearDown(controller.dispose);
    controller.show(recommendation());
    await settle();
    loseResponse = true;
    await controller.choose(RecommendationDecisionValue.accepted, 'Ensayo');
    final request = repo.writes.single;
    expect(controller.decision, isNull);
    expect(controller.pendingIssue, InteractionIssue.persistence);
    expect(controller.canChoose, isFalse);

    final separate = store.forUser('a');
    final latest = await separate.recordDecision(
      RecordRecommendationDecision(
        operationId: 'another-client',
        identity: request.identity,
        value: RecommendationDecisionValue.rejected,
      ),
    );
    repo.beforeFind = (_) async {
      throw const InteractionFailure(InteractionIssue.persistence);
    };
    await controller.retryWrite();
    expect(repo.writes.last, same(request));
    expect(controller.checkingReceipt, isTrue);
    expect(controller.decision, isNull);

    repo.beforeFind = null;
    await controller.retryWrite();
    expect(repo.writes, hasLength(2));
    expect(repo.reads, hasLength(3));
    expect(controller.decision!.value, RecommendationDecisionValue.rejected);
    expect(controller.decision!.id, latest.id);
    expect(controller.pendingRequest, isNull);
  });

  test('late reads and writes cannot replace another decision or submit twice',
      () async {
    final store = InMemoryStudyInteractions([
      syntheticDecisionTask(),
      syntheticDecisionTask(id: 'other-task'),
    ]);
    final fake = store.forUser('a');
    final other = recommendation('other-task');
    final stored = await fake.recordDecision(
      RecordRecommendationDecision(
        operationId: 'other-decision',
        identity: RecommendationIdentity.fromRecommendation(other),
        value: RecommendationDecisionValue.rejected,
      ),
    );

    final oldRead = Completer<void>();
    var holdRead = true;
    var holdWrite = false;
    final writeGate = Completer<void>();
    final repo = DecisionRepositorySpy(
      store.forUser(
        'a',
        afterOperation: () async {
          if (holdWrite) await writeGate.future;
        },
      ),
    )..beforeFind = (identity) async {
        if (holdRead && identity.taskId == 'persistent-1') await oldRead.future;
      };
    final controller = RecommendationDecisionsController(repo);
    addTearDown(controller.dispose);

    final first = recommendation();
    controller.show(first);
    controller.show(other);
    await settle();
    oldRead.complete();
    await settle();
    expect(controller.decision!.id, stored.id);

    holdRead = false;
    controller.show(first);
    await settle();
    holdWrite = true;
    final saving =
        controller.choose(RecommendationDecisionValue.accepted, 'Ensayo');
    await controller.choose(RecommendationDecisionValue.rejected, 'Ensayo');
    expect(repo.writes, hasLength(1));
    expect(controller.decision, isNull);
    holdWrite = false;
    controller.show(other);
    await settle();
    writeGate.complete();
    await saving;
    expect(controller.decision!.id, stored.id);
    expect(controller.decision!.value, RecommendationDecisionValue.rejected);
    expect(controller.pendingRequest, isNull);
  });
}
