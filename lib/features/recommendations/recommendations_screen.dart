import 'package:flutter/material.dart';

import '../../design_system/campus_components.dart';
import '../../design_system/campus_tokens.dart';
import '../../domain/models.dart';
import '../../domain/models/recommendation_interaction.dart';
import '../../domain/recommendation_service.dart';
import 'recommendation_decision_controls.dart';
import 'recommendation_decisions_controller.dart';
import 'recommendation_feedback_controller.dart';
import 'recommendation_feedback_controls.dart';
import 'recommendations_controller.dart';
import 'today_dashboard_sections.dart';

class RecommendationsScreen extends StatefulWidget {
  const RecommendationsScreen({
    super.key,
    required this.service,
    required this.clock,
    required this.onOpenTasks,
    required this.onOpenAgenda,
    required this.onConfigurePreferences,
    this.decisions,
    this.feedback,
    this.onRecordStudy,
    this.isSessionCurrent,
  });

  final RecommendationService service;
  final RecommendationDecisionsController? decisions;
  final RecommendationFeedbackController? feedback;
  final void Function(RecommendationDecision, String)? onRecordStudy;
  final DateTime Function() clock;
  final bool Function()? isSessionCurrent;
  final VoidCallback onOpenTasks;
  final VoidCallback onOpenAgenda;
  final Future<void> Function() onConfigurePreferences;

  @override
  State<RecommendationsScreen> createState() => _RecommendationsScreenState();
}

class _RecommendationsScreenState extends State<RecommendationsScreen>
    with WidgetsBindingObserver {
  late RecommendationsController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = _createController();
  }

  RecommendationsController _createController() => RecommendationsController(
        widget.service,
        clock: widget.clock,
        decisions: widget.decisions,
        feedback: widget.feedback,
        isSessionCurrent: () => widget.isSessionCurrent?.call() != false,
      )..load();

  @override
  void didUpdateWidget(covariant RecommendationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.service != widget.service ||
        oldWidget.clock != widget.clock ||
        oldWidget.decisions != widget.decisions ||
        oldWidget.feedback != widget.feedback) {
      _controller.dispose();
      _controller = _createController();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _controller.refreshIfStale();
  }

  Future<void> _configure() async {
    await widget.onConfigurePreferences();
    if (mounted) await _controller.load();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([
          _controller,
          widget.decisions,
          widget.feedback,
        ]),
        builder: (context, _) {
          final now = widget.clock().toLocal();
          final today = DateTime(now.year, now.month, now.day);
          final stale = _controller.isStale;
          final decisions = widget.decisions;
          final pending = decisions?.pendingRequest;
          final feedback = widget.feedback;
          final pendingFeedback = feedback?.pendingRequest;
          final isVisible = !stale &&
              !_controller.loading &&
              _controller.result is RecommendationReady;
          if (stale && !_controller.loading) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _controller.refreshIfStale();
            });
          }
          final loading =
              _controller.loading || (stale && _controller.day != today);
          final dashboard = loading ? null : _controller.dashboard;
          final upcoming = TodayUpcomingTasks(
            dashboard: dashboard,
            loading: loading,
            onOpenTasks: widget.onOpenTasks,
          );
          final feature = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (decisions != null &&
                  pending != null &&
                  (!isVisible || pending.identity != decisions.identity))
                _pendingDecision(decisions),
              if (feedback != null &&
                  pendingFeedback != null &&
                  (!isVisible ||
                      pendingFeedback.decisionId != decisions?.decision?.id))
                _pendingFeedback(feedback),
              if (loading)
                const CampusCard(
                  child: Row(
                    children: [
                      CircularProgressIndicator(
                        semanticsLabel: 'Cargando recomendación',
                      ),
                      SizedBox(width: CampusSpace.md),
                      Expanded(child: Text('Buscando una recomendación…')),
                    ],
                  ),
                )
              else if (stale)
                _empty(
                  Icons.update,
                  'La recomendación ya no está vigente. Actualízala para ver qué puedes hacer ahora.',
                  [
                    TextButton.icon(
                      onPressed: _controller.load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Actualizar recomendación'),
                    ),
                  ],
                )
              else
                _content(_controller.result),
            ],
          );
          final theme = Theme.of(context).textTheme;
          final dashboardAction = TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: CampusSpace.xs),
          );
          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = MediaQuery.sizeOf(context).width >=
                      CampusBreakpoints.desktop &&
                  constraints.maxWidth >=
                      760 * MediaQuery.textScalerOf(context).scale(16) / 16;
              final padding = wide ? CampusSpace.xxl : CampusSpace.md;
              return SingleChildScrollView(
                key: const ValueKey('recommendations-today'),
                padding: EdgeInsets.all(padding),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1160),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(todaySpanishDate(today), style: theme.labelLarge),
                        const SizedBox(height: CampusSpace.xxs),
                        Semantics(
                          header: true,
                          child: Text('¡Hola!', style: theme.displaySmall),
                        ),
                        const Text('Cada pequeño avance cuenta.'),
                        const SizedBox(height: CampusSpace.md),
                        TodaySummary(dashboard: dashboard, loading: loading),
                        const SizedBox(height: CampusSpace.xs),
                        Wrap(
                          spacing: CampusSpace.xs,
                          runSpacing: CampusSpace.xxs,
                          children: [
                            Tooltip(
                              message: 'Configurar preferencias de estudio',
                              child: TextButton.icon(
                                style: dashboardAction,
                                onPressed: _configure,
                                icon: const Icon(Icons.tune),
                                label: const Text('Preferencias'),
                              ),
                            ),
                            TextButton.icon(
                              style: dashboardAction,
                              onPressed: loading ? null : _controller.load,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Actualizar recomendación'),
                            ),
                          ],
                        ),
                        const SizedBox(height: CampusSpace.sm),
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 3, child: feature),
                              const SizedBox(width: CampusSpace.xl),
                              Expanded(flex: 2, child: upcoming),
                            ],
                          )
                        else ...[
                          feature,
                          const SizedBox(height: CampusSpace.xl),
                          upcoming,
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      );

  Widget _content(RecommendationResult? result) => switch (result) {
        RecommendationReady(:final recommendation) => _ready(recommendation),
        RecommendationNoTasks() => _empty(
            Icons.checklist,
            'No hay tareas pendientes elegibles para recomendar.',
            [
              TextButton.icon(
                onPressed: widget.onOpenTasks,
                icon: const Icon(Icons.checklist),
                label: const Text('Ver Tareas'),
              ),
            ],
          ),
        RecommendationNoFreeSlots() => _empty(
            Icons.event_busy,
            'No hay espacios disponibles para estudiar hoy.',
            [
              TextButton.icon(
                onPressed: widget.onOpenAgenda,
                icon: const Icon(Icons.view_week),
                label: const Text('Ver Agenda'),
              ),
            ],
          ),
        RecommendationNoViableTask() => _empty(
            Icons.rule,
            'Ninguna tarea pendiente cabe en los espacios disponibles hoy.',
            [
              TextButton.icon(
                onPressed: widget.onOpenTasks,
                icon: const Icon(Icons.checklist),
                label: const Text('Ver Tareas'),
              ),
              TextButton.icon(
                onPressed: _configure,
                icon: const Icon(Icons.tune),
                label: const Text('Ver preferencias'),
              ),
            ],
          ),
        RecommendationNeedsPreferences() => _empty(
            Icons.tune,
            'Configura primero tus preferencias de estudio para recibir recomendaciones.',
            [
              TextButton.icon(
                onPressed: _configure,
                icon: const Icon(Icons.tune),
                label: const Text('Configurar preferencias'),
              ),
            ],
          ),
        RecommendationLoadFailed() || null => _empty(
            Icons.error_outline,
            'No se pudo cargar la recomendación. Inténtalo de nuevo.',
            [
              TextButton.icon(
                onPressed: _controller.load,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          ),
      };

  Widget _empty(IconData icon, String message, List<Widget> actions) => Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 32),
              const SizedBox(height: 12),
              Text(message, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          ),
        ),
      );

  Widget _pendingDecision(RecommendationDecisionsController decisions) {
    final identity = decisions.pendingRequest!.identity;
    final start = identity.suggestedStartAt.toLocal();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Decisión pendiente',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(decisions.pendingTitle!),
            Text('${todayDateTime(start)} · ${identity.suggestedMinutes} min'),
            const SizedBox(height: 8),
            PendingRecommendationDecision(controller: decisions),
          ],
        ),
      ),
    );
  }

  Widget _pendingFeedback(RecommendationFeedbackController feedback) {
    final identity = feedback.pendingIdentity!;
    final start = identity.suggestedStartAt.toLocal();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Valoración pendiente',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(feedback.pendingTitle!),
            Text('${todayDateTime(start)} · ${identity.suggestedMinutes} min'),
            const SizedBox(height: 8),
            PendingRecommendationFeedback(controller: feedback),
          ],
        ),
      ),
    );
  }

  Widget _ready(Recommendation recommendation) {
    final decisions = widget.decisions;
    final decision = decisions?.decision;
    final feedback = widget.feedback;
    final canRecord = widget.onRecordStudy != null &&
        decisions?.canChoose == true &&
        decision?.value == RecommendationDecisionValue.accepted;
    final task = recommendation.task;
    final slot = recommendation.slot;
    final sessionEnd = slot.startMinute + recommendation.suggestedMinutes;
    final priority = todayPriority(task.priority);
    final subject = _controller.dashboard?.subjectNames[task.id];
    final theme = Theme.of(context).textTheme;
    return CampusCard(
      key: const ValueKey('recommendation-ready'),
      featured: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Tu próximo paso',
              style: theme.labelLarge?.copyWith(color: CampusColors.lime),
            ),
          ),
          const SizedBox(height: CampusSpace.xs),
          Text(
            task.title,
            style: theme.headlineMedium?.copyWith(color: CampusColors.surface),
          ),
          if (subject != null) Text(subject),
          const SizedBox(height: CampusSpace.sm),
          CampusStatusChip(
            label: 'Prioridad: $priority',
            tone: todayPriorityTone(task.priority),
            icon: Icons.flag_outlined,
          ),
          const SizedBox(height: CampusSpace.xs),
          Text('Fecha límite: ${todayDateTime(task.dueAt.toLocal())}'),
          Text('Minutos pendientes: ${task.remainingMinutes}'),
          const Divider(height: CampusSpace.xxl, color: CampusColors.mint),
          Text(
            'Sesión sugerida',
            style: theme.labelLarge?.copyWith(color: CampusColors.lime),
          ),
          Text(
            '${todayTime(slot.startMinute)}–${todayTime(sessionEnd)} · ${recommendation.suggestedMinutes} minutos',
            style: theme.titleLarge?.copyWith(color: CampusColors.surface),
          ),
          const SizedBox(height: CampusSpace.xxs),
          Text(
            'Intervalo disponible: ${todayTime(slot.startMinute)}–${todayTime(slot.endMinute)} (${slot.minutes} minutos)',
          ),
          const SizedBox(height: CampusSpace.sm),
          Text(
            'Por qué se recomienda',
            style: theme.labelLarge?.copyWith(color: CampusColors.lime),
          ),
          Text(recommendation.reason),
          if (decisions != null) ...[
            const SizedBox(height: CampusSpace.md),
            CampusCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RecommendationDecisionControls(
                    controller: decisions,
                    onChoose: (value) =>
                        _controller.choose(recommendation, value),
                    onRetryLookup: _controller.retryDecisionLookup,
                  ),
                  if (canRecord)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          final current = _controller.result;
                          if (_controller.isStale ||
                              current is! RecommendationReady ||
                              !identical(
                                current.recommendation,
                                recommendation,
                              ) ||
                              !decisions.canChoose ||
                              !identical(decisions.decision, decision)) {
                            return;
                          }
                          widget.onRecordStudy?.call(decision!, task.title);
                        },
                        icon: const Icon(Icons.add_task),
                        label: const Text('Registrar avance'),
                      ),
                    ),
                  if (feedback != null &&
                      decision != null &&
                      feedback.decisionId == decision.id) ...[
                    const Divider(height: CampusSpace.xl),
                    RecommendationFeedbackControls(
                      controller: feedback,
                      onRate: (useful) =>
                          _controller.rate(recommendation, decision, useful),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
