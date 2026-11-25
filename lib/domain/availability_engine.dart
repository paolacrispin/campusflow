import 'models.dart';

/// Calcula franjas disponibles para un día local. Intervalos semiabiertos [inicio, fin).
///
/// Limitación aprobada para el MVP (líder, #9): el buffer se aplica solo
/// dentro del día calculado. No se extiende al día anterior ni al siguiente:
/// una clase que termina a las 23:55 no reduce el tiempo libre de las 00:00
/// del día siguiente, y una que empieza a las 00:05 no afecta al día previo.
class AvailabilityEngine {
  static List<FreeSlot> calculate({
    required DateTime day,
    required DateTime now,
    required List<ScheduleBlock> schedule,
    required StudyPreferences preferences,
  }) {
    if (preferences.startMinute < 0 || preferences.endMinute > 1440 ||
        preferences.startMinute >= preferences.endMinute ||
        preferences.bufferMinutes < 0 || preferences.minSessionMinutes <= 0) {
      throw ArgumentError('Preferencias inválidas');
    }

    final normalizedDay = DateTime(day.year, day.month, day.day);
    final normalizedNow = DateTime(now.year, now.month, now.day);
    if (normalizedDay.isBefore(normalizedNow)) return [];

    var from = preferences.startMinute;
    if (normalizedDay == normalizedNow) {
      // Redondea a minuto siguiente si ya hay segundos transcurridos.
      final minute = now.hour * 60 + now.minute + (now.second > 0 || now.millisecond > 0 ? 1 : 0);
      if (minute > from) from = minute;
    }
    final to = preferences.endMinute;
    if (from >= to) return [];

    final busy = <(int, int)>[];
    for (final block in schedule) {
      if (!block.activeOn(day)) continue;
      final start = (block.startMinute - preferences.bufferMinutes).clamp(from, to).toInt();
      final end = (block.endMinute + preferences.bufferMinutes).clamp(from, to).toInt();
      if (end > start) busy.add((start, end));
    }
    busy.sort((a, b) => a.$1.compareTo(b.$1));

    final available = <FreeSlot>[];
    var cursor = from;
    for (final (start, end) in busy) {
      if (start > cursor && start - cursor >= preferences.minSessionMinutes) {
        available.add(FreeSlot(normalizedDay, cursor, start));
      }
      if (end > cursor) cursor = end;
    }
    if (to - cursor >= preferences.minSessionMinutes) {
      available.add(FreeSlot(normalizedDay, cursor, to));
    }
    return available;
  }
}
