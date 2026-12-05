import 'package:flutter/material.dart';

import '../../domain/models/interaction_failure.dart';
import 'recommendation_feedback_controller.dart';

class RecommendationFeedbackControls extends StatelessWidget {
  const RecommendationFeedbackControls({
    super.key,
    required this.controller,
    required this.onRate,
  });

  final RecommendationFeedbackController controller;
  final ValueChanged<bool> onRate;

  @override
  Widget build(BuildContext context) {
    final pending = controller.pendingRequest;
    final pendingHere =
        pending != null && pending.decisionId == controller.decisionId;
    final useful = controller.feedback?.useful;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '¿Te pareció útil esta recomendación?',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (controller.loading)
          const _FeedbackProgress('Consultando valoración…')
        else if (controller.lookupIssue case final issue?)
          _FeedbackStatus(
            _lookupMessage(issue),
            actionLabel: 'Reintentar consulta de valoración',
            action: controller.retryLookup,
          )
        else if (controller.feedback != null)
          _FeedbackStatus(
            switch (useful) {
              null => 'Sin valoración',
              true => 'Valoración guardada: útil',
              false => 'Valoración guardada: no fue útil',
            },
          ),
        if (pendingHere) PendingRecommendationFeedback(controller: controller),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              key: const ValueKey('useful-recommendation'),
              onPressed: controller.canRate && useful != true
                  ? () => onRate(true)
                  : null,
              icon: const Icon(Icons.thumb_up_outlined),
              label: const Text('Sí, útil'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('not-useful-recommendation'),
              onPressed: controller.canRate && useful != false
                  ? () => onRate(false)
                  : null,
              icon: const Icon(Icons.thumb_down_outlined),
              label: const Text('No fue útil'),
            ),
          ],
        ),
      ],
    );
  }
}

class PendingRecommendationFeedback extends StatelessWidget {
  const PendingRecommendationFeedback({super.key, required this.controller});

  final RecommendationFeedbackController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.saving) {
      return _FeedbackProgress(
        controller.checkingReceipt
            ? 'Consultando la valoración vigente…'
            : 'Guardando valoración…',
      );
    }
    final issue = controller.pendingIssue;
    if (issue == null) return const SizedBox.shrink();
    final checking = controller.checkingReceipt;
    final retry = controller.canRetry;
    final current =
        controller.pendingRequest?.decisionId == controller.decisionId;
    return _FeedbackStatus(
      checking
          ? 'El guardado se confirmó, pero no se pudo consultar la valoración vigente.'
          : _writeMessage(issue),
      actionLabel: retry
          ? (checking
              ? 'Reintentar consulta de valoración'
              : 'Reintentar guardado de valoración')
          : (current ? 'Volver a consultar valoración' : 'Cerrar aviso'),
      action: retry ? controller.retryWrite : controller.dismissWriteError,
    );
  }
}

class _FeedbackStatus extends StatelessWidget {
  const _FeedbackStatus(this.message, {this.actionLabel, this.action});

  final String message;
  final String? actionLabel;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(liveRegion: true, child: Text(message)),
          if (actionLabel case final label?)
            TextButton.icon(
              onPressed: action,
              icon: const Icon(Icons.refresh),
              label: Text(label),
            ),
        ],
      );
}

class _FeedbackProgress extends StatelessWidget {
  const _FeedbackProgress(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Row(
          children: [
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
      );
}

String _lookupMessage(InteractionIssue issue) => switch (issue) {
      InteractionIssue.unauthenticated =>
        'Vuelve a iniciar sesión para consultar tu valoración.',
      InteractionIssue.notFound =>
        'La valoración de esta recomendación no está disponible.',
      _ => 'No se pudo consultar la valoración.',
    };

String _writeMessage(InteractionIssue issue) => switch (issue) {
      InteractionIssue.persistence =>
        'No se pudo confirmar el guardado de la valoración.',
      InteractionIssue.unauthenticated =>
        'Vuelve a iniciar sesión para guardar tu valoración.',
      InteractionIssue.notFound => 'La recomendación ya no está disponible.',
      InteractionIssue.operationConflict =>
        'No se guardó este cambio. Vuelve a consultar la valoración.',
      _ => 'No se pudo guardar la valoración.',
    };
