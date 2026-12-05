import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../domain/models/recommendation_interaction.dart';
import '../../domain/recommendation_service.dart';
import 'recommendation_decision_controls.dart';
import 'recommendation_decisions_controller.dart';
import 'recommendation_feedback_controller.dart';
import 'recommendation_feedback_controls.dart';
import 'recommendations_controller.dart';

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
  });

  final RecommendationService service;
  final RecommendationDecisionsController? decisions;
  final RecommendationFeedbackController? feedback;
  final void Function(RecommendationDecision, String)? onRecordStudy;
  final DateTime Function() clock;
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
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                key: const ValueKey('recommendations-today'),
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    'Hoy',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _date(today),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _configure,
                        icon: const Icon(Icons.tune),
                        label: const Text('Configurar preferencias de estudio'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            _controller.loading ? null : _controller.load,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Actualizar recomendación'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (decisions != null &&
                      pending != null &&
                      (!isVisible || pending.identity != decisions.identity))
                    _pendingDecision(decisions),
                  if (feedback != null &&
                      pendingFeedback != null &&
                      (!isVisible ||
                          pendingFeedback.decisionId !=
                              decisions?.decision?.id))
                    _pendingFeedback(feedback),
                  if (_controller.loading ||
                      (stale && _controller.day != today))
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Row(
                          children: [
                            CircularProgressIndicator(
                              semanticsLabel: 'Cargando recomendación',
                            ),
                            SizedBox(width: 16),
                            Expanded(
                              child: Text('Buscando una recomendación…'),
                            ),
                          ],
                        ),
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
              ),
            ),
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
              Icon(icon, size: 32, semanticLabel: message),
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
            Text('${_dateTime(start)} · ${identity.suggestedMinutes} min'),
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
            Text('${_dateTime(start)} · ${identity.suggestedMinutes} min'),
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
    final priority =
        switch (task.priority) { 3 => 'Alta', 2 => 'Media', _ => 'Baja' };
    return Card(
      key: const ValueKey('recommendation-ready'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tarea recomendada',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Text(task.title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            Text('Prioridad: $priority'),
            Text('Fecha límite: ${_dateTime(task.dueAt.toLocal())}'),
            Text('Minutos pendientes: ${task.remainingMinutes}'),
            const Divider(height: 32),
            Text(
              'Sesión sugerida',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              '${_time(slot.startMinute)}–${_time(sessionEnd)} · ${recommendation.suggestedMinutes} minutos',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text('Inicio sugerido: ${_time(slot.startMinute)}'),
            Text('Fin sugerido: ${_time(sessionEnd)}'),
            const SizedBox(height: 12),
            Text(
              'Intervalo disponible: ${_time(slot.startMinute)}–${_time(slot.endMinute)} (${slot.minutes} minutos)',
            ),
            const Divider(height: 32),
            Text(
              'Por qué se recomienda',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(recommendation.reason),
            if (decisions != null) ...[
              const Divider(height: 32),
              RecommendationDecisionControls(
                controller: decisions,
                onChoose: (value) => _controller.choose(recommendation, value),
                onRetryLookup: _controller.retryDecisionLookup,
              ),
              if (canRecord)
                TextButton.icon(
                  onPressed: () {
                    final current = _controller.result;
                    if (_controller.isStale ||
                        current is! RecommendationReady ||
                        !identical(current.recommendation, recommendation) ||
                        !decisions.canChoose ||
                        !identical(decisions.decision, decision)) {
                      return;
                    }
                    widget.onRecordStudy?.call(decision!, task.title);
                  },
                  icon: const Icon(Icons.add_task),
                  label: const Text('Registrar avance'),
                ),
            ],
            if (feedback != null &&
                decision != null &&
                feedback.decisionId == decision.id) ...[
              const Divider(height: 32),
              RecommendationFeedbackControls(
                controller: feedback,
                onRate: (useful) =>
                    _controller.rate(recommendation, decision, useful),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _date(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

String _dateTime(DateTime date) =>
    '${_date(date)} ${_time(date.hour * 60 + date.minute)}';

String _time(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
