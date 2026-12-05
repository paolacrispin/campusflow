import 'dart:async';

import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_study_interactions.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/models.dart' show Recommendation;
import 'package:dabe_student_planner/domain/models/interaction_failure.dart';
import 'package:dabe_student_planner/domain/models/recommendation_interaction.dart';
import 'package:dabe_student_planner/domain/recommendation_service.dart';
import 'package:dabe_student_planner/features/recommendations/recommendation_decisions_controller.dart';
import 'package:dabe_student_planner/features/recommendations/recommendation_feedback_controller.dart';
import 'package:dabe_student_planner/features/recommendations/recommendations_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recommendations_widget_test.dart'
    show ResultService, TestAuth, sample, testNow;
import 'support/decision_repository_spy.dart';
import 'support/feedback_repository_spy.dart';

const _question = '¿Te pareció útil esta recomendación?';
const _yes = ValueKey('useful-recommendation');
const _no = ValueKey('not-useful-recommendation');
const _accept = ValueKey('accept-recommendation');
const _reject = ValueKey('reject-recommendation');

Future<RecommendationDecision> _seedDecision(
  InMemoryInteractionRepositories repo,
  Recommendation recommendation, {
  RecommendationDecisionValue value = RecommendationDecisionValue.accepted,
}) =>
    repo.recordDecision(
      RecordRecommendationDecision(
        operationId: 'seed-${recommendation.task.id}',
        identity: RecommendationIdentity.fromRecommendation(recommendation),
        value: value,
      ),
    );

Widget _screen(
  ResultService service,
  InMemoryInteractionRepositories data,
  FeedbackRepositorySpy repo, {
  void Function(RecommendationDecision, String)? onRecordStudy,
}) {
  final decisions = RecommendationDecisionsController(data);
  final feedback =
      RecommendationFeedbackController(repo, isSessionCurrent: () => true);
  addTearDown(decisions.dispose);
  addTearDown(feedback.dispose);
  return MaterialApp(
    home: Scaffold(
      body: RecommendationsScreen(
        service: service,
        clock: () => testNow,
        decisions: decisions,
        feedback: feedback,
        onOpenTasks: () {},
        onOpenAgenda: () {},
        onConfigurePreferences: () async {},
        onRecordStudy: onRecordStudy,
      ),
    ),
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

Finder _tab(String label) => find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is NavigationBar || widget is NavigationRail,
      ),
      matching: find.text(label),
    );

void main() {
  testWidgets(
      'en móvil permite valorar solo decisiones confirmadas y conserva Registrar avance',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final recommendation = sample();
    final service = ResultService();
    final data =
        InMemoryStudyInteractions([syntheticDecisionTask()]).forUser('a');
    final repo = FeedbackRepositorySpy(data);
    RecommendationDecision? forStudy;
    await tester.pumpWidget(
      _screen(
        service,
        data,
        repo,
        onRecordStudy: (decision, _) => forStudy = decision,
      ),
    );
    service.pending.single.complete(RecommendationReady(recommendation));
    await tester.pumpAndSettle();
    expect(find.text(_question), findsNothing);
    expect(repo.reads, isEmpty);
    await _tap(tester, find.byKey(_reject));
    await tester.pumpAndSettle();
    expect(find.text('Sin valoración'), findsOneWidget);
    expect(find.text('Registrar avance'), findsNothing);
    await _tap(tester, find.byKey(_no));
    await tester.pumpAndSettle();
    expect(find.text('Valoración guardada: no fue útil'), findsOneWidget);
    expect(find.text('Recomendación rechazada'), findsOneWidget);

    await _tap(tester, find.byKey(_accept));
    await tester.pumpAndSettle();
    expect(find.text('Valoración guardada: no fue útil'), findsOneWidget);
    expect(find.text('Registrar avance'), findsOneWidget);
    await _tap(tester, find.byKey(_yes));
    await tester.pumpAndSettle();
    expect(find.text('Valoración guardada: útil'), findsOneWidget);
    expect(find.text('Recomendación aceptada'), findsOneWidget);
    await _tap(tester, find.text('Registrar avance'));
    expect(forStudy!.id, repo.writes.last.decisionId);
    expect(repo.writes.map((vote) => vote.decisionId).toSet(), {forStudy!.id});
    expect(service.calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'consulta una valoración existente y reintenta errores de lectura y escritura',
      (tester) async {
    final recommendation = sample();
    final service = ResultService();
    final data =
        InMemoryStudyInteractions([syntheticDecisionTask()]).forUser('a');
    final decision = await _seedDecision(data, recommendation);
    await data.rateRecommendation(
      RateRecommendation(
        operationId: 'prior-vote',
        decisionId: decision.id,
        useful: true,
      ),
    );
    final readGate = Completer<void>();
    final repo = FeedbackRepositorySpy(data)
      ..beforeRead = (_) async {
        await readGate.future;
        throw const InteractionFailure(InteractionIssue.persistence);
      };
    await tester.pumpWidget(_screen(service, data, repo));
    service.pending.single.complete(RecommendationReady(recommendation));
    await tester.pump();
    expect(find.text('Consultando valoración…'), findsOneWidget);
    readGate.complete();
    await tester.pumpAndSettle();
    expect(find.text('No se pudo consultar la valoración.'), findsOneWidget);
    expect(
      tester.widget<ButtonStyleButton>(find.byKey(_yes)).onPressed,
      isNull,
    );
    repo.beforeRead = null;
    await _tap(tester, find.text('Reintentar consulta de valoración'));
    await tester.pumpAndSettle();
    expect(find.text('Valoración guardada: útil'), findsOneWidget);

    repo.beforeWrite = (_) async =>
        throw const InteractionFailure(InteractionIssue.persistence);
    await _tap(tester, find.byKey(_no));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo confirmar el guardado de la valoración.'),
      findsOneWidget,
    );
    expect(find.text('Valoración guardada: no fue útil'), findsNothing);
    final original = repo.writes.single;
    repo.beforeWrite = null;
    await _tap(tester, find.text('Reintentar guardado de valoración'));
    await tester.pumpAndSettle();
    expect(repo.writes.last, same(original));
    expect(find.text('Valoración guardada: no fue útil'), findsOneWidget);
  });

  testWidgets('recupera una respuesta perdida aunque cambie la recomendación',
      (tester) async {
    final first = sample();
    final second = sample(id: 'other-task', title: 'Otra sugerencia sintética');
    final service = ResultService();
    final store = InMemoryStudyInteractions([
      syntheticDecisionTask(),
      syntheticDecisionTask(id: 'other-task'),
    ]);
    final data = store.forUser('a');
    final firstDecision = await _seedDecision(data, first);
    await _seedDecision(data, second);
    final gate = Completer<void>();
    var lose = false;
    final repo = FeedbackRepositorySpy(
      store.forUser(
        'a',
        afterOperation: () async {
          if (!lose) return;
          lose = false;
          await gate.future;
          throw const InteractionFailure(InteractionIssue.persistence);
        },
      ),
    );
    await tester.pumpWidget(_screen(service, data, repo));
    service.pending.single.complete(RecommendationReady(first));
    await tester.pumpAndSettle();
    lose = true;
    await _tap(tester, find.byKey(_yes));
    expect(find.text('Guardando valoración…'), findsOneWidget);
    expect(find.text('Valoración guardada: útil'), findsNothing);
    final original = repo.writes.single;
    expect(tester.widget<ButtonStyleButton>(find.byKey(_no)).onPressed, isNull);
    await _tap(tester, find.byKey(_yes));
    expect(repo.writes, hasLength(1));

    await tester.scrollUntilVisible(
      find.text('Actualizar recomendación'),
      -240,
    );
    await _tap(tester, find.text('Actualizar recomendación'));
    service.pending.last.complete(RecommendationReady(second));
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Otra sugerencia sintética'), findsOneWidget);
    expect(find.text('Valoración pendiente'), findsOneWidget);
    await _tap(tester, find.text('Reintentar guardado de valoración'));
    await tester.pumpAndSettle();
    expect(repo.writes.last, same(original));
    expect(repo.reads.last, firstDecision.id);
    expect(find.text('Valoración pendiente'), findsNothing);
    expect(find.text('Sin valoración'), findsOneWidget);
    expect(find.text('Valoración guardada: útil'), findsNothing);
  });

  testWidgets(
      'mantiene el envío al navegar y descarta la respuesta de otra cuenta',
      (tester) async {
    final auth = TestAuth();
    addTearDown(auth.changes.close);
    final recommendation = sample();
    final a = ResultService();
    final b = ResultService();
    final store = InMemoryStudyInteractions([
      syntheticDecisionTask(),
      syntheticDecisionTask(userId: 'b'),
    ]);
    final dataA = store.forUser('a');
    final dataB = store.forUser('b');
    await _seedDecision(dataA, recommendation);
    await _seedDecision(dataB, recommendation);
    final gate = Completer<void>();
    final repoA = FeedbackRepositorySpy(dataA)
      ..beforeWrite = (_) => gate.future;
    final repoB = FeedbackRepositorySpy(dataB);
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        clock: () => testNow,
        recommendationServiceFactory: (user, _, __) => user == 'a' ? a : b,
        recommendationDecisionRepositoryFactory: (user) =>
            user == 'a' ? dataA : dataB,
        recommendationFeedbackRepositoryFactory: (user) =>
            user == 'a' ? repoA : repoB,
        scheduleBuilder: (_) => const SizedBox.shrink(),
        agendaBuilder: (_) => const Text('Agenda de prueba'),
      ),
    );
    a.pending.single.complete(RecommendationReady(recommendation));
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(_yes));
    await tester.tap(_tab('Agenda'));
    await tester.pump();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pump();
    expect(find.byType(NavigationRail), findsOneWidget);
    await tester.tap(_tab('Hoy'));
    await tester.pump();
    a.pending.last.complete(RecommendationReady(recommendation));
    await tester.pump();
    expect(find.text('Guardando valoración…'), findsOneWidget);
    expect(repoA.writes, hasLength(1));

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Valoración guardada: útil'), findsOneWidget);
    expect(repoA.writes, hasLength(1));

    final lateWrite = Completer<void>();
    repoA.beforeWrite = (_) => lateWrite.future;
    await _tap(tester, find.byKey(_no));
    expect(find.text('Guardando valoración…'), findsOneWidget);
    expect(repoA.writes, hasLength(2));

    auth.user = const AuthUser('b');
    auth.changes.add(auth.user);
    await tester.pump();
    b.pending.single.complete(RecommendationReady(recommendation));
    await tester.pumpAndSettle();
    lateWrite.complete();
    await tester.pumpAndSettle();
    expect(find.text('Sin valoración'), findsOneWidget);
    expect(find.text('Valoración pendiente'), findsNothing);
    expect(find.text('Valoración guardada: útil'), findsNothing);
    expect(find.text('Valoración guardada: no fue útil'), findsNothing);
    expect(repoB.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
