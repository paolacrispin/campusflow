import 'package:flutter/material.dart';

import '../../design_system/campus_components.dart';
import '../../design_system/campus_tokens.dart';
import '../../domain/availability_service.dart';
import 'today_dashboard_service.dart';

class TodaySummary extends StatelessWidget {
  const TodaySummary({
    super.key,
    required this.dashboard,
    required this.loading,
  });

  final TodayDashboardData? dashboard;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final count = dashboard?.pendingCount;
    final availability = dashboard?.availability;
    final minutes = switch (availability) {
      AvailabilityReady(:final slots) =>
        slots.fold(0, (total, slot) => total + slot.minutes),
      _ => null,
    };
    final taskValue = switch (count) {
      final count? => '$count',
      _ when loading => 'Cargando…',
      _ when dashboard != null => 'No se pudo cargar',
      _ => 'Sin datos',
    };
    final timeValue = switch (availability) {
      AvailabilityReady() => _duration(minutes!),
      AvailabilityNeedsPreferences() => 'Configura tus preferencias',
      AvailabilityLoadFailed() => 'No se pudo calcular',
      _ when loading => 'Calculando…',
      _ => 'Sin datos',
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final sideBySide = constraints.maxWidth >=
            344 * MediaQuery.textScalerOf(context).scale(16) / 16;
        final cards = [
          _Metric(
            label: 'Tareas pendientes',
            value: taskValue,
            icon: Icons.assignment_outlined,
            tone: CampusTone.success,
          ),
          _Metric(
            label: 'Disponible hoy',
            value: timeValue,
            icon: Icons.schedule_outlined,
            tone: CampusTone.neutral,
          ),
        ];
        if (!sideBySide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cards.first,
              const SizedBox(height: CampusSpace.sm),
              cards.last,
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards.first),
              const SizedBox(width: CampusSpace.sm),
              Expanded(child: cards.last),
            ],
          ),
        );
      },
    );
  }

  static String _duration(int minutes) {
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    if (hours == 0) return '$rest min';
    return rest == 0 ? '$hours h' : '$hours h $rest min';
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.icon,
    required this.tone,
  });

  final String label;
  final String value;
  final IconData icon;
  final CampusTone tone;

  @override
  Widget build(BuildContext context) => CampusCard(
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: tone.background,
                borderRadius: BorderRadius.circular(CampusRadius.control),
              ),
              child: Padding(
                padding: const EdgeInsets.all(CampusSpace.xs),
                child: Icon(icon, color: tone.foreground, size: 18),
              ),
            ),
            const SizedBox(width: CampusSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.labelLarge),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      value,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class TodayUpcomingTasks extends StatelessWidget {
  const TodayUpcomingTasks({
    super.key,
    required this.dashboard,
    required this.loading,
    required this.onOpenTasks,
  });

  final TodayDashboardData? dashboard;
  final bool loading;
  final VoidCallback onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final tasks = dashboard?.upcoming ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Text('Próximas tareas', style: theme.titleLarge),
            ),
            TextButton(
              onPressed: onOpenTasks,
              child: const Text('Ver todas las tareas'),
            ),
          ],
        ),
        const SizedBox(height: CampusSpace.xs),
        if (tasks.isEmpty)
          CampusCard(
            child: Text(
              loading
                  ? 'Cargando próximas tareas…'
                  : dashboard?.pendingCount == null
                      ? 'Próximas tareas no disponibles.'
                      : 'No hay más tareas con un próximo vencimiento.',
            ),
          ),
        for (final task in tasks) ...[
          CampusCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(task.title, style: theme.titleMedium),
                if (dashboard!.subjectNames[task.id] case final subject?)
                  Text(subject),
                const SizedBox(height: CampusSpace.xs),
                Text('Vence el ${todayDateTime(task.dueAt.toLocal())}'),
                Text('${task.remainingMinutes} min pendientes'),
                const SizedBox(height: CampusSpace.xs),
                CampusStatusChip(
                  label:
                      'Prioridad ${todayPriority(task.priority).toLowerCase()}',
                  tone: todayPriorityTone(task.priority),
                  icon: Icons.flag_outlined,
                ),
              ],
            ),
          ),
          const SizedBox(height: CampusSpace.xs),
        ],
      ],
    );
  }
}

String todayPriority(int priority) =>
    switch (priority) { 3 => 'Alta', 2 => 'Media', _ => 'Baja' };

CampusTone todayPriorityTone(int priority) => switch (priority) {
      3 => CampusTone.danger,
      2 => CampusTone.warning,
      _ => CampusTone.neutral,
    };

String todaySpanishDate(DateTime date) {
  const weekdays = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];
  const months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  return '${weekdays[date.weekday - 1]}, ${date.day} de ${months[date.month - 1]}';
}

String todayDateTime(DateTime date) =>
    '${_two(date.day)}/${_two(date.month)}/${date.year} ${todayTime(date.hour * 60 + date.minute)}';

String todayTime(int minute) => '${_two(minute ~/ 60)}:${_two(minute % 60)}';

String _two(int value) => value.toString().padLeft(2, '0');
