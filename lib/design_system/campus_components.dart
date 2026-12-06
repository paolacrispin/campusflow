import 'package:flutter/material.dart';

import 'campus_tokens.dart';

/// Superficie de contenido que conserva el espacio y los radios de la marca.
class CampusCard extends StatelessWidget {
  const CampusCard({super.key, required this.child, this.featured = false});

  final Widget child;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final foreground = featured ? CampusColors.surface : CampusColors.forest;
    return Card(
      margin: EdgeInsets.zero,
      color: featured ? CampusColors.green : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          featured ? CampusRadius.featured : CampusRadius.card,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(CampusSpace.lg),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          child: IconTheme.merge(
            data: IconThemeData(color: foreground),
            child: child,
          ),
        ),
      ),
    );
  }
}

class CampusStatusChip extends StatelessWidget {
  const CampusStatusChip({
    super.key,
    required this.label,
    required this.tone,
    required this.icon,
  });

  final String label;
  final CampusTone tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: BorderRadius.circular(CampusRadius.control),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: CampusSpace.sm,
            vertical: CampusSpace.xs,
          ),
          child: Text.rich(
            TextSpan(
              children: [
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsets.only(right: CampusSpace.xs),
                    child: Icon(icon, size: 16, color: tone.foreground),
                  ),
                ),
                TextSpan(text: label),
              ],
            ),
            style: Theme.of(context)
                .textTheme
                .labelLarge!
                .copyWith(color: tone.foreground),
          ),
        ),
      );
}

class CampusProgress extends StatelessWidget {
  const CampusProgress({
    super.key,
    required this.label,
    required this.value,
    required this.valueLabel,
  });

  final String label;
  final double value;
  final String valueLabel;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: CampusSpace.xs,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelLarge),
              Text(valueLabel, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: CampusSpace.xs),
          Semantics(
            label: label,
            value: valueLabel,
            excludeSemantics: true,
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              minHeight: CampusSpace.xs,
              borderRadius: BorderRadius.circular(CampusRadius.control),
              backgroundColor: CampusColors.mint,
              color: CampusColors.emerald,
            ),
          ),
        ],
      );
}

class CampusNotice extends StatelessWidget {
  const CampusNotice({
    super.key,
    required this.title,
    required this.message,
    required this.tone,
    required this.icon,
    this.action,
    this.loading = false,
  });

  final String title;
  final String message;
  final CampusTone tone;
  final IconData icon;
  final Widget? action;
  final bool loading;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: BorderRadius.circular(CampusRadius.card),
        ),
        child: Padding(
          padding: const EdgeInsets.all(CampusSpace.md),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final enlarged = MediaQuery.textScalerOf(context).scale(16) > 20;
              final stack = enlarged && constraints.maxWidth < 280;
              final content = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium!
                              .copyWith(color: tone.foreground),
                        ),
                        const SizedBox(height: CampusSpace.xxs),
                        Text(message),
                      ],
                    ),
                  ),
                  if (action case final control?) ...[
                    const SizedBox(height: CampusSpace.xs),
                    control,
                  ],
                ],
              );
              return Flex(
                direction: stack ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: CampusSpace.sm,
                children: [
                  if (loading)
                    SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(
                        color: tone.foreground,
                        strokeWidth: 2.5,
                      ),
                    )
                  else
                    Icon(icon, color: tone.foreground),
                  if (stack) content else Expanded(child: content),
                ],
              );
            },
          ),
        ),
      );
}

class CampusEvent extends StatelessWidget {
  const CampusEvent({
    super.key,
    required this.title,
    required this.time,
    required this.label,
    required this.icon,
    required this.tone,
  });

  final String title;
  final String time;
  final String label;
  final IconData icon;
  final CampusTone tone;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: BorderRadius.circular(CampusRadius.control),
        ),
        child: Padding(
          padding: const EdgeInsets.all(CampusSpace.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: tone.foreground, size: 18),
              const SizedBox(width: CampusSpace.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleSmall),
                    Text(time, style: Theme.of(context).textTheme.bodySmall),
                    Text(
                      label,
                      style: Theme.of(context)
                          .textTheme
                          .labelMedium!
                          .copyWith(color: tone.foreground),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
