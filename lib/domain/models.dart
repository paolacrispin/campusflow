/// Modelos de dominio: sin dependencia de Flutter, red ni Supabase.
class ScheduleBlock {
  final String id;
  final String subjectCode;
  final String? subjectName;
  final String? groupCode;
  final String? room;
  final int weekday; // ISO: lunes 1 ... domingo 7.
  final int startMinute; // Minutos desde medianoche local, 0..1439.
  final int endMinute; // Excluyente, 1..1440.
  final DateTime? validFrom; // Inicio del semestre, fecha local.
  final DateTime? validUntil; // Fin del semestre, fecha local.

  ScheduleBlock({
    required this.id,
    required this.subjectCode,
    this.subjectName,
    this.groupCode,
    this.room,
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
    this.validFrom,
    this.validUntil,
  }) {
    if (weekday < 1 ||
        weekday > 7 ||
        startMinute < 0 ||
        endMinute > 1440 ||
        startMinute >= endMinute) {
      throw ArgumentError('Bloque horario inválido');
    }
  }

  bool activeOn(DateTime day) {
    final date = DateTime(day.year, day.month, day.day);
    final from = validFrom == null
        ? null
        : DateTime(validFrom!.year, validFrom!.month, validFrom!.day);
    final until = validUntil == null
        ? null
        : DateTime(validUntil!.year, validUntil!.month, validUntil!.day);
    return weekday == day.weekday &&
        (from == null || !date.isBefore(from)) &&
        (until == null || !date.isAfter(until));
  }
}

class TaskItem {
  final String id;
  final String title;
  final DateTime dueAt;
  final int remainingMinutes;
  final int priority; // 1 baja, 2 media, 3 alta.
  final bool divisible;
  final bool completed;

  TaskItem({
    required this.id,
    required this.title,
    required this.dueAt,
    required this.remainingMinutes,
    required this.priority,
    this.divisible = true,
    this.completed = false,
  }) {
    if (remainingMinutes < 0 || priority < 1 || priority > 3) {
      throw ArgumentError('Tarea inválida');
    }
  }
}

class StudyPreferences {
  final int startMinute;
  final int endMinute;
  final int minSessionMinutes;
  final int bufferMinutes;

  const StudyPreferences({
    this.startMinute = 8 * 60,
    this.endMinute = 22 * 60,
    this.minSessionMinutes = 20,
    this.bufferMinutes = 5,
  });
}

class FreeSlot {
  final DateTime day;
  final int startMinute;
  final int endMinute;

  const FreeSlot(this.day, this.startMinute, this.endMinute);

  int get minutes => endMinute - startMinute;
}

class Recommendation {
  final TaskItem task;
  final FreeSlot slot;
  final int suggestedMinutes;
  final String reason;

  const Recommendation({
    required this.task,
    required this.slot,
    required this.suggestedMinutes,
    required this.reason,
  });
}
