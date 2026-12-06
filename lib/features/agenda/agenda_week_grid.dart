import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../../design_system/campus_tokens.dart';
import 'agenda_entries.dart';
import 'unified_agenda_controller.dart';

class AgendaWeekGrid extends StatefulWidget {
  const AgendaWeekGrid({
    super.key,
    required this.days,
    required this.entries,
    required this.selected,
    required this.onSelect,
    required this.onOpen,
  });

  final List<DateTime> days;
  final List<List<AgendaEntry>> entries;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;
  final void Function(AgendaEntry, DateTime) onOpen;

  @override
  State<AgendaWeekGrid> createState() => _AgendaWeekGridState();
}

class _AgendaWeekGridState extends State<AgendaWeekGrid> {
  static const _hourHeight = 56.0;
  static const _dayHeight = 24 * _hourHeight;
  static const _endLabelHeight = 28.0;
  static const _minTarget = 48.0;
  static const _eventGutter = 1.0;
  static const _pixelsPerMinute = _hourHeight / 60;
  final _horizontal = ScrollController();
  late final _vertical =
      ScrollController(initialScrollOffset: _initialOffset());

  double _initialOffset() {
    var start = 7;
    for (final entry in widget.entries.expand((day) => day)) {
      start = math.min(start, math.max(0, entry.start ~/ 60 - 1));
    }
    return start * _hourHeight;
  }

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final axisWidth = 54.0 * scale;
          final available = constraints.maxWidth - axisWidth;
          final placements = widget.entries.map(_place).toList();
          final minWidth = placements.expand((day) => day).fold(
                104 * scale,
                (width, item) => math.max(
                  width,
                  item.lanes * (_minTarget + 2 * _eventGutter),
                ),
              );
          final cellWidth = math.max(minWidth, available / 7);
          final gridWidth = 7 * cellWidth;
          final horizontalExtent = math.max(0.0, gridWidth - available);
          final horizontalScroll = horizontalExtent > 0.5;
          final height = MediaQuery.sizeOf(context).height * 0.61;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: CampusColors.surface,
              border: Border.all(color: CampusColors.border),
              borderRadius: BorderRadius.circular(CampusRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 48 * scale,
                  child: Row(
                    children: [
                      SizedBox(
                        width: axisWidth,
                        child: const Icon(Icons.schedule_outlined, size: 18),
                      ),
                      Expanded(
                        child: ClipRect(
                          child: AnimatedBuilder(
                            animation: _horizontal,
                            builder: (context, child) => OverflowBox(
                              alignment: Alignment.centerLeft,
                              minWidth: gridWidth,
                              maxWidth: gridWidth,
                              child: Transform.translate(
                                offset: Offset(
                                  -(_horizontal.hasClients
                                      ? _horizontal.offset
                                          .clamp(0.0, horizontalExtent)
                                      : 0.0),
                                  0,
                                ),
                                child: child,
                              ),
                            ),
                            child: Row(
                              children: [
                                for (final (index, date) in widget.days.indexed)
                                  SizedBox(
                                    width: cellWidth,
                                    child: Focus(
                                      canRequestFocus: false,
                                      skipTraversal: true,
                                      onFocusChange: (focused) {
                                        if (focused && _horizontal.hasClients) {
                                          final start = index * cellWidth;
                                          final end = start + cellWidth;
                                          final offset = _horizontal.offset;
                                          if (start < offset ||
                                              end > offset + available) {
                                            _horizontal.jumpTo(
                                              start.clamp(
                                                0.0,
                                                horizontalExtent,
                                              ),
                                            );
                                          }
                                        }
                                      },
                                      child: TextButton(
                                        onPressed: () => widget.onSelect(date),
                                        style: TextButton.styleFrom(
                                          backgroundColor:
                                              date == widget.selected
                                                  ? CampusColors.mint
                                                  : null,
                                        ),
                                        child: Text(
                                          '${agendaShortDays[date.weekday - 1]} ${date.day}',
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                SizedBox(
                  height: height.clamp(220, 600),
                  child: Scrollbar(
                    controller: _vertical,
                    notificationPredicate: (event) =>
                        event.metrics.axis == Axis.vertical,
                    child: SingleChildScrollView(
                      controller: _vertical,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: axisWidth, child: _hourAxis(context)),
                          Expanded(
                            child: ScrollConfiguration(
                              behavior:
                                  ScrollConfiguration.of(context).copyWith(
                                dragDevices: {
                                  PointerDeviceKind.touch,
                                  PointerDeviceKind.mouse,
                                  PointerDeviceKind.trackpad,
                                  PointerDeviceKind.stylus,
                                },
                              ),
                              child: Scrollbar(
                                controller: _horizontal,
                                notificationPredicate: (event) =>
                                    event.metrics.axis == Axis.horizontal,
                                thumbVisibility: horizontalScroll,
                                child: SingleChildScrollView(
                                  key: const ValueKey('agenda-week-horizontal'),
                                  controller: _horizontal,
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      for (var i = 0; i < 7; i++)
                                        _dayColumn(
                                          widget.days[i],
                                          placements[i],
                                          cellWidth,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (horizontalScroll)
                  const Padding(
                    padding: EdgeInsets.all(CampusSpace.xs),
                    child:
                        Text('Desliza el calendario para ver todos los días.'),
                  ),
              ],
            ),
          );
        },
      );

  Widget _hourAxis(BuildContext context) => SizedBox(
        height: _dayHeight + _endLabelHeight,
        child: Stack(
          children: [
            for (var hour = 0; hour <= 24; hour++)
              Positioned(
                top: hour * _hourHeight,
                right: CampusSpace.xxs,
                child: Text(
                  agendaTime(hour * 60),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
          ],
        ),
      );

  Widget _dayColumn(DateTime day, List<_Placement> placements, double width) {
    return SizedBox(
      width: width,
      height: _dayHeight + _endLabelHeight,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: CampusColors.border)),
        ),
        child: Stack(
          children: [
            for (var hour = 0; hour <= 24; hour++)
              Positioned(
                top: hour * _hourHeight,
                left: 0,
                right: 0,
                child: const Divider(height: 1, color: CampusColors.border),
              ),
            for (final box in placements)
              Positioned(
                top: box.top,
                height: box.bottom - box.top,
                left: width / box.lanes * box.lane + _eventGutter,
                width: width / box.lanes - 2 * _eventGutter,
                child: _EventBlock(
                  key: ValueKey(
                    'agenda-week-event-${box.entry.category.name}-${box.entry.id}',
                  ),
                  entry: box.entry,
                  intervalOffset: box.entry.start * _pixelsPerMinute - box.top,
                  intervalHeight: box.entry.minutes * _pixelsPerMinute,
                  onTap: () => widget.onOpen(box.entry, day),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Separate overlapping hit areas. Short events keep their exact position
  // and duration inside the expanded target.
  static List<_Placement> _place(List<AgendaEntry> entries) {
    final placements = <_Placement>[];
    final laneEnds = <double>[];
    var groupStart = 0;
    var groupEnd = 0.0;
    void finishGroup() {
      for (var i = groupStart; i < placements.length; i++) {
        placements[i].lanes = laneEnds.length;
      }
      groupStart = placements.length;
      groupEnd = 0;
      laneEnds.clear();
    }

    for (final entry in entries) {
      final top =
          math.min(entry.start * _pixelsPerMinute, _dayHeight - _minTarget);
      final bottom = math.max(entry.end * _pixelsPerMinute, top + _minTarget);
      if (top >= groupEnd) finishGroup();
      var lane = laneEnds.indexWhere((end) => end <= top);
      if (lane == -1) {
        lane = laneEnds.length;
        laneEnds.add(bottom);
      } else {
        laneEnds[lane] = bottom;
      }
      groupEnd = math.max(groupEnd, bottom);
      placements.add(_Placement(entry, top, bottom, lane));
    }
    finishGroup();
    return placements;
  }
}

class _Placement {
  _Placement(this.entry, this.top, this.bottom, this.lane);

  final AgendaEntry entry;
  final double top;
  final double bottom;
  final int lane;
  int lanes = 1;
}

class _EventBlock extends StatefulWidget {
  const _EventBlock({
    super.key,
    required this.entry,
    required this.intervalOffset,
    required this.intervalHeight,
    required this.onTap,
  });

  final AgendaEntry entry;
  final double intervalOffset;
  final double intervalHeight;
  final VoidCallback onTap;

  @override
  State<_EventBlock> createState() => _EventBlockState();
}

class _EventBlockState extends State<_EventBlock> {
  var _focused = false;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final intervalHeight = widget.intervalHeight;
    final category = entry.category;
    final label =
        '${entry.title}, ${category.label}, ${agendaTime(entry.start)}–${agendaTime(entry.end)}';
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(CampusRadius.control),
          clipBehavior: Clip.hardEdge,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            child: ExcludeSemantics(
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(CampusRadius.control),
                  border: _focused
                      ? Border.all(color: CampusColors.forest, width: 2)
                      : null,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (intervalHeight < constraints.maxHeight - 0.01) {
                      return Ink(
                        color: category.tone.background,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned(
                              key: const ValueKey('agenda-week-short-interval'),
                              top: widget.intervalOffset,
                              height: intervalHeight,
                              left: 0,
                              right: 0,
                              child:
                                  ColoredBox(color: category.tone.foreground),
                            ),
                            Icon(
                              category.icon,
                              size: 16,
                              color: category.tone.foreground,
                            ),
                          ],
                        ),
                      );
                    }
                    final needsIconOnly = constraints.maxWidth < 52 ||
                        constraints.maxHeight <
                            MediaQuery.textScalerOf(context).scale(14) + 13;
                    if (needsIconOnly) {
                      return Ink(
                        color: category.tone.background,
                        child: Center(
                          child: Icon(
                            category.icon,
                            size: 16,
                            color: category.tone.foreground,
                          ),
                        ),
                      );
                    }
                    return Ink(
                      color: category.tone.background,
                      padding: const EdgeInsets.all(CampusSpace.xxs),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            category.icon,
                            size: 14,
                            color: category.tone.foreground,
                          ),
                          const SizedBox(width: CampusSpace.xxs),
                          Expanded(
                            child: Text(
                              entry.title,
                              maxLines: constraints.maxHeight > 50 ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(
                                    color: category.tone.foreground,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
