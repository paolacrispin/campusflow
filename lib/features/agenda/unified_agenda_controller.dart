import 'package:flutter/foundation.dart';

import '../../domain/availability_service.dart';
import '../../domain/models.dart';
import '../../domain/repositories/manual_class_repository.dart';
import '../../domain/repositories/personal_block_repository.dart';
import '../../domain/schedule_import.dart';

enum AgendaCategory { imported, manual, unclassified, personal, free }

/// Read-only projection for the agenda. The original records keep their types.
class AgendaEntry {
  AgendaEntry.classBlock(
    ScheduleBlock block, {
    required this.category,
    this.manual,
  })  : title = block.subjectName ??
            (block.subjectCode.isEmpty
                ? 'Clase universitaria'
                : block.subjectCode),
        id = block.id,
        academic = block,
        personal = null,
        start = block.startMinute,
        end = block.endMinute;

  AgendaEntry.activity(PersonalBlock block)
      : category = AgendaCategory.personal,
        id = block.id,
        title = block.title,
        academic = null,
        manual = null,
        personal = block,
        start = block.startMinute,
        end = block.endMinute;

  AgendaEntry.slot(FreeSlot slot)
      : category = AgendaCategory.free,
        id = 'slot-${slot.startMinute}',
        title = 'Tiempo para estudiar',
        academic = null,
        manual = null,
        personal = null,
        start = slot.startMinute,
        end = slot.endMinute;

  final String id;
  final String title;
  final AgendaCategory category;
  final ScheduleBlock? academic;
  final ManualClassBlock? manual;
  final PersonalBlock? personal;
  final int start;
  final int end;

  int get minutes => end - start;
}

class UnifiedAgendaController extends ChangeNotifier {
  UnifiedAgendaController({
    required this.availability,
    required this.manualClasses,
    required this.clock,
    required this.isSessionCurrent,
  });

  final AvailabilityService availability;
  final ManualClassRepository manualClasses;
  final DateTime Function() clock;
  final bool Function() isSessionCurrent;

  DateTime? week;
  bool loadingWeek = false;
  bool classesFailed = false;
  bool personalFailed = false;
  bool sourcesFailed = false;
  List<ScheduleBlock> _classes = const [];
  List<PersonalBlock> _personal = const [];
  Map<String, ManualClassBlock> _manual = const {};

  DateTime? availabilityDay;
  bool loadingDay = false;
  AvailabilityResult? dailyResult;
  int _weekGeneration = 0;
  int _dayGeneration = 0;
  bool _disposed = false;

  bool get _active => !_disposed && isSessionCurrent();

  List<AgendaEntry> entriesFor(DateTime date) {
    final entries = [
      for (final block in _classes)
        if (block.activeOn(date))
          AgendaEntry.classBlock(
            block,
            category: sourcesFailed
                ? AgendaCategory.unclassified
                : _manual.containsKey(block.id)
                    ? AgendaCategory.manual
                    : AgendaCategory.imported,
            manual: _manual[block.id],
          ),
      for (final block in _personal)
        if (block.weekday == date.weekday &&
            !date.isBefore(block.validFrom) &&
            !date.isAfter(block.validUntil))
          AgendaEntry.activity(block),
    ];
    return entries..sort(compareEntries);
  }

  Future<void> loadWeek(DateTime selected) async {
    if (!_active) return;
    final generation = ++_weekGeneration;
    final monday = isoWeekBounds(selected).$1;
    week = monday;
    loadingWeek = true;
    classesFailed = false;
    personalFailed = false;
    sourcesFailed = false;
    _classes = const [];
    _personal = const [];
    _manual = const {};
    notifyListeners();

    final classes = _read(() => availability.classes.listForWeek(monday));
    final personal = _read(availability.personalBlocks.getPersonalBlocks);
    final manual = _read(manualClasses.getManualClasses);
    final loadedClasses = await classes;
    final loadedPersonal = await personal;
    final loadedManual = await manual;
    if (!_active || generation != _weekGeneration) return;
    classesFailed = loadedClasses == null;
    personalFailed = loadedPersonal == null;
    sourcesFailed = loadedManual == null;
    _classes = {
      for (final block in loadedClasses ?? <ScheduleBlock>[]) block.id: block,
    }.values.toList();
    _personal = loadedPersonal ?? const [];
    _manual = {
      for (final item in loadedManual ?? <ManualClassBlock>[]) item.id: item,
    };
    loadingWeek = false;
    notifyListeners();
  }

  Future<void> loadDay(DateTime day) async {
    if (!_active) return;
    final generation = ++_dayGeneration;
    final now = clock().toLocal();
    availabilityDay = day;
    dailyResult = null;
    loadingDay = !day.isBefore(DateTime(now.year, now.month, now.day));
    notifyListeners();
    if (!loadingDay) return;
    final result = await _read(
      () => availability.freeSlotsForDay(day: day, now: now),
    );
    if (!_active || generation != _dayGeneration) return;
    dailyResult = result ??
        const AvailabilityLoadFailed(
          AvailabilitySource.preferences,
          'Availability computation failed',
        );
    loadingDay = false;
    notifyListeners();
  }

  void invalidateDay() {
    _dayGeneration++;
    availabilityDay = null;
    loadingDay = false;
    dailyResult = null;
  }

  static Future<T?> _read<T>(Future<T> Function() read) async {
    try {
      return await read();
    } catch (_) {
      return null;
    }
  }

  static int compareEntries(AgendaEntry a, AgendaEntry b) {
    final start = a.start.compareTo(b.start);
    if (start != 0) return start;
    final end = a.end.compareTo(b.end);
    if (end != 0) return end;
    final category = a.category.index.compareTo(b.category.index);
    return category == 0 ? a.id.compareTo(b.id) : category;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
