/// Errores tipados de las operaciones con revisión de Tareas (#59).
enum TaskIssue {
  unauthenticated,
  invalidId,

  /// Estimado o saldo fuera de rango.
  invalidMinutes,

  /// Tarea inexistente, ajena o eliminada: indistinguibles.
  notFound,

  /// La revisión enviada ya no es la vigente. El cliente vuelve a leer la
  /// tarea y deja decidir al estudiante sobre el estado actual.
  staleRevision,

  /// El nuevo estimado queda bajo el saldo vigente y la edición no incluye un
  /// ajuste explícito del saldo.
  remainingAdjustmentRequired,

  /// Título vacío, prioridad, estado, fecha o materia inválidos.
  invalidValue,
  persistence,
}

/// Código estable para el controlador. No lleva diagnósticos del backend.
final class TaskFailure implements Exception {
  final TaskIssue issue;

  const TaskFailure(this.issue);

  @override
  String toString() => 'TaskFailure(${issue.name})';
}
