import 'package:flutter/widgets.dart';

/// Expone si el horario retenido en la navegación está visible.
class ScheduleVisibility extends InheritedWidget {
  const ScheduleVisibility({
    super.key,
    required this.visible,
    required super.child,
  });

  final bool visible;

  static bool isVisibleOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ScheduleVisibility>()
          ?.visible ??
      true;

  @override
  bool updateShouldNotify(ScheduleVisibility oldWidget) =>
      visible != oldWidget.visible;
}
