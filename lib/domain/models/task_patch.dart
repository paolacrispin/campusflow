import 'task_failure.dart';

/// Edición parcial de una tarea (#59). Solo lleva los campos que el usuario
/// cambió; un campo ausente no se toca.
///
/// El saldo solo cambia con [remainingAdjustment], que expresa una intención
/// explícita del usuario: un valor prellenado o devuelto a su valor original
/// no es un ajuste. Si el nuevo [estimatedMinutes] queda por debajo del saldo
/// vigente, la edición debe incluir el ajuste en la misma operación.
final class TaskPatch {
  final String? title;

  /// Nueva materia. Para desvincular la tarea, usar [clearSubject].
  final String? subjectId;
  final bool clearSubject;
  final DateTime? dueAt;
  final int? priority;
  final int? estimatedMinutes;
  final bool? divisible;
  final int? remainingAdjustment;

  TaskPatch({
    this.title,
    this.subjectId,
    this.clearSubject = false,
    this.dueAt,
    this.priority,
    this.estimatedMinutes,
    this.divisible,
    this.remainingAdjustment,
  }) {
    if (title == null &&
        subjectId == null &&
        !clearSubject &&
        dueAt == null &&
        priority == null &&
        estimatedMinutes == null &&
        divisible == null &&
        remainingAdjustment == null) {
      throw const TaskFailure(TaskIssue.invalidValue);
    }
    if ((clearSubject && subjectId != null) ||
        (title != null && title!.trim().isEmpty) ||
        (subjectId != null && subjectId!.trim().isEmpty) ||
        (priority != null && (priority! < 1 || priority! > 3))) {
      throw const TaskFailure(TaskIssue.invalidValue);
    }
    if ((estimatedMinutes != null && estimatedMinutes! <= 0) ||
        (remainingAdjustment != null && remainingAdjustment! < 0) ||
        (estimatedMinutes != null &&
            remainingAdjustment != null &&
            remainingAdjustment! > estimatedMinutes!)) {
      throw const TaskFailure(TaskIssue.invalidMinutes);
    }
  }

  /// Carga de `patch_task`: solo las claves presentes. Puro: se prueba sin red.
  Map<String, dynamic> toJson() => {
        if (title != null) 'title': title!.trim(),
        if (subjectId != null) 'subject_id': subjectId!.trim(),
        if (clearSubject) 'subject_id': null,
        if (dueAt != null) 'due_at': dueAt!.toUtc().toIso8601String(),
        if (priority != null) 'priority': priority,
        if (estimatedMinutes != null) 'estimated_minutes': estimatedMinutes,
        if (divisible != null) 'divisible': divisible,
        if (remainingAdjustment != null)
          'remaining_minutes': remainingAdjustment,
      };
}
