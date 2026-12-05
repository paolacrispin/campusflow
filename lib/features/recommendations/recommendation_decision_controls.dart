import 'package:flutter/material.dart';

import '../../design_system/campus_theme.dart';
import '../../domain/models/interaction_failure.dart';
import '../../domain/models/recommendation_interaction.dart';
import 'recommendation_decisions_controller.dart';

class RecommendationDecisionControls extends StatelessWidget {
  const RecommendationDecisionControls({
    super.key,
    required this.controller,
    required this.onChoose,
    required this.onRetryLookup,
  });

  final RecommendationDecisionsController controller;
  final ValueChanged<RecommendationDecisionValue> onChoose;
  final VoidCallback onRetryLookup;

  @override
  Widget build(BuildContext context) {
    final confirmed = controller.decision?.value;
    final pendingHere =
        controller.pendingRequest?.identity == controller.identity &&
            controller.pendingRequest != null;
    final lookupIssue = controller.lookupIssue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tu decisión', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (controller.loading)
          const _Progress('Consultando decisión…')
        else if (lookupIssue != null)
          _DecisionMessage(
            _lookupMessage(lookupIssue),
            action: controller.identity == null ? null : onRetryLookup,
            actionLabel: 'Reintentar consulta',
          )
        else if (confirmed != null)
          Semantics(
            liveRegion: true,
            child: Text(
              confirmed == RecommendationDecisionValue.accepted
                  ? 'Recomendación aceptada'
                  : 'Recomendación rechazada',
            ),
          )
        else if (!pendingHere)
          const Text('Sin decisión'),
        if (pendingHere) PendingRecommendationDecision(controller: controller),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              style: CampusTheme.featuredButton,
              key: const ValueKey('accept-recommendation'),
              onPressed: controller.canChoose &&
                      confirmed != RecommendationDecisionValue.accepted
                  ? () => onChoose(RecommendationDecisionValue.accepted)
                  : null,
              icon: const Icon(Icons.check),
              label: const Text('Aceptar'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('reject-recommendation'),
              onPressed: controller.canChoose &&
                      confirmed != RecommendationDecisionValue.rejected
                  ? () => onChoose(RecommendationDecisionValue.rejected)
                  : null,
              icon: const Icon(Icons.close),
              label: const Text('Rechazar'),
            ),
          ],
        ),
      ],
    );
  }
}

class PendingRecommendationDecision extends StatelessWidget {
  const PendingRecommendationDecision({super.key, required this.controller});

  final RecommendationDecisionsController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.saving) {
      return _Progress(
        controller.checkingReceipt
            ? 'Consultando la decisión actual…'
            : 'Guardando decisión…',
      );
    }
    final issue = controller.pendingIssue;
    if (issue == null) return const SizedBox.shrink();
    final retry = controller.canRetryWrite;
    final checking = controller.checkingReceipt;
    final current = controller.pendingRequest?.identity == controller.identity;
    return _DecisionMessage(
      checking
          ? 'El envío se confirmó, pero no se pudo consultar la decisión actual.'
          : _writeMessage(issue),
      action: retry ? controller.retryWrite : controller.dismissWriteError,
      actionLabel: retry
          ? (checking ? 'Reintentar consulta' : 'Reintentar guardado')
          : (current ? 'Volver a consultar' : 'Cerrar aviso'),
    );
  }
}

class _DecisionMessage extends StatelessWidget {
  const _DecisionMessage(
    this.message, {
    this.action,
    required this.actionLabel,
  });

  final String message;
  final VoidCallback? action;
  final String actionLabel;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(liveRegion: true, child: Text(message)),
          if (action != null)
            TextButton.icon(
              onPressed: action,
              icon: const Icon(Icons.refresh),
              label: Text(actionLabel),
            ),
        ],
      );
}

class _Progress extends StatelessWidget {
  const _Progress(this.label);

  final String label;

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
            Expanded(child: Text(label)),
          ],
        ),
      );
}

String _lookupMessage(InteractionIssue issue) => switch (issue) {
      InteractionIssue.unauthenticated =>
        'Vuelve a iniciar sesión para consultar tu decisión.',
      InteractionIssue.invalidId ||
      InteractionIssue.invalidMinutes =>
        'No se puede identificar esta recomendación. Actualízala e inténtalo de nuevo.',
      _ => 'No se pudo consultar la decisión.',
    };

String _writeMessage(InteractionIssue issue) => switch (issue) {
      InteractionIssue.persistence => 'No se pudo confirmar el guardado.',
      InteractionIssue.unauthenticated =>
        'Vuelve a iniciar sesión para guardar tu decisión.',
      InteractionIssue.notFound => 'La recomendación ya no está disponible.',
      InteractionIssue.operationConflict =>
        'No se guardó este cambio. Consulta la decisión actual.',
      _ => 'No se pudo guardar la decisión.',
    };
