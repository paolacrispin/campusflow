import 'package:flutter/material.dart';

import 'campus_form_editor.dart';
import 'campus_tokens.dart';

/// Keeps a modal tied to the page that opened it, including on session change.
class CampusDialogHost {
  Route<dynamic>? _route;

  Future<T?> show<T>(
    BuildContext context,
    WidgetBuilder builder, {
    bool dismissible = true,
  }) async {
    if (_route != null) return null;
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<T>(
      context: context,
      builder: builder,
      barrierDismissible: dismissible,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
    );
    _route = route;
    try {
      return await navigator.push(route);
    } finally {
      if (identical(_route, route)) _route = null;
    }
  }

  void dispose() {
    final route = _route;
    _route = null;
    if (route == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = route.navigator;
      if (navigator != null && navigator.mounted && route.isActive) {
        navigator.removeRoute(route);
      }
    });
  }

  Future<DateTime?> pickLocalDate(
    BuildContext context, {
    required DateTime initial,
    required DateTime firstDate,
    required DateTime lastDate,
    required String title,
  }) {
    final day = _dayInRange(initial, firstDate, lastDate);
    final compact = _compact(context);
    return show<DateTime>(
      context,
      (_) => compact
          ? _LocalDateTimeDialog(
              initial: day,
              firstDate: firstDate,
              lastDate: lastDate,
              dateTitle: title,
            )
          : DatePickerDialog(
              initialDate: day,
              firstDate: firstDate,
              lastDate: lastDate,
              helpText: title,
            ),
    );
  }

  static bool _compact(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final height = size.height - MediaQuery.viewInsetsOf(context).bottom;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return size.width < 400 || height < 580 || scale > 1.25;
  }

  static DateTime _dayInRange(
    DateTime initial,
    DateTime firstDate,
    DateTime lastDate,
  ) {
    final day = DateUtils.dateOnly(initial);
    if (day.isBefore(firstDate)) return firstDate;
    if (day.isAfter(lastDate)) return lastDate;
    return day;
  }

  /// On compact viewports the scrollable input dialog keeps every control
  /// reachable while the keyboard is visible or text is enlarged.
  Future<DateTime?> pickLocalDateTime(
    BuildContext context, {
    required DateTime initial,
    required DateTime firstDate,
    required DateTime lastDate,
    required bool Function() isCurrent,
  }) async {
    final day = _dayInRange(initial, firstDate, lastDate);
    final initialTime = TimeOfDay.fromDateTime(initial);

    if (_compact(context)) {
      return show<DateTime>(
        context,
        (_) => _LocalDateTimeDialog(
          initial: _combine(day, initialTime),
          firstDate: firstDate,
          lastDate: lastDate,
        ),
      );
    }

    final date = await show<DateTime>(
      context,
      (_) => DatePickerDialog(
        initialDate: day,
        firstDate: firstDate,
        lastDate: lastDate,
      ),
    );
    if (date == null || !context.mounted || !isCurrent()) return null;
    final time = await show<TimeOfDay>(
      context,
      (_) => TimePickerDialog(initialTime: initialTime),
    );
    return time == null ? null : _combine(date, time);
  }
}

DateTime _combine(DateTime date, TimeOfDay time) =>
    DateTime(date.year, date.month, date.day, time.hour, time.minute);

String campusLocalDateTimeLabel(DateTime value) =>
    '${_date(value)} · ${_time(value)}';

String _date(DateTime value) =>
    '${_two(value.day)}/${_two(value.month)}/${value.year.toString().padLeft(4, '0')}';

String _time(DateTime value) => '${_two(value.hour)}:${_two(value.minute)}';

String _two(int value) => value.toString().padLeft(2, '0');

class _LocalDateTimeDialog extends StatefulWidget {
  const _LocalDateTimeDialog({
    required this.initial,
    required this.firstDate,
    required this.lastDate,
    this.dateTitle,
  });

  final DateTime initial;
  final DateTime firstDate;
  final DateTime lastDate;
  final String? dateTitle;

  @override
  State<_LocalDateTimeDialog> createState() => _LocalDateTimeDialogState();
}

class _LocalDateTimeDialogState extends State<_LocalDateTimeDialog> {
  final _form = GlobalKey<FormState>();
  late final _dateInput = TextEditingController(text: _date(widget.initial));
  late final _timeInput = TextEditingController(text: _time(widget.initial));

  @override
  void dispose() {
    _dateInput.dispose();
    _timeInput.dispose();
    super.dispose();
  }

  DateTime? _parseDate(String value) {
    final match =
        RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(value.trim());
    if (match == null) return null;
    final day = int.parse(match[1]!);
    final month = int.parse(match[2]!);
    final year = int.parse(match[3]!);
    final date = DateTime(year, month, day);
    if (date.day != day ||
        date.month != month ||
        date.year != year ||
        date.isBefore(widget.firstDate) ||
        date.isAfter(widget.lastDate)) {
      return null;
    }
    return date;
  }

  TimeOfDay? _parseTime(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) return null;
    final hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    if (hour > 23 || minute > 59) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  void _confirm() {
    if (_form.currentState?.validate() != true) return;
    final date = _parseDate(_dateInput.text)!;
    Navigator.of(context).pop(
      widget.dateTitle != null
          ? date
          : _combine(date, _parseTime(_timeInput.text)!),
    );
  }

  @override
  Widget build(BuildContext context) => Dialog(
        insetPadding: const EdgeInsets.all(CampusSpace.sm),
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(CampusSpace.lg),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.dateTitle ?? 'Fecha y hora local',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: CampusSpace.md),
                CampusFormField(
                  label: 'Fecha (DD/MM/AAAA)',
                  child: TextFormField(
                    key: const ValueKey('campus-local-date'),
                    controller: _dateInput,
                    textInputAction: widget.dateTitle == null
                        ? TextInputAction.next
                        : TextInputAction.done,
                    onFieldSubmitted:
                        widget.dateTitle == null ? null : (_) => _confirm(),
                    validator: (value) => _parseDate(value ?? '') == null
                        ? 'Ingresa una fecha válida.'
                        : null,
                  ),
                ),
                if (widget.dateTitle == null) ...[
                  const SizedBox(height: CampusSpace.md),
                  CampusFormField(
                    label: 'Hora (HH:MM)',
                    child: TextFormField(
                      key: const ValueKey('campus-local-time'),
                      controller: _timeInput,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _confirm(),
                      validator: (value) => _parseTime(value ?? '') == null
                          ? 'Ingresa una hora entre 00:00 y 23:59.'
                          : null,
                    ),
                  ),
                ],
                const SizedBox(height: CampusSpace.md),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: CampusSpace.xs,
                  runSpacing: CampusSpace.xs,
                  children: [
                    TextButton(
                      onPressed: Navigator.of(context).pop,
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: _confirm,
                      child: Text(
                        widget.dateTitle == null
                            ? 'Confirmar fecha y hora'
                            : 'Confirmar fecha',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}
