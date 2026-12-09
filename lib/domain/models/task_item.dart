class TaskItem {
  final String id;
  final String userId;
  final String? subjectId;
  final String title;
  final DateTime dueAt;
  final int priority; // 1 a 3
  final int estimatedMinutes; // > 0
  final int remainingMinutes; // >= 0
  final bool divisible;
  final String status; // 'pending' | 'done'
  final DateTime? createdAt;
  final DateTime? updatedAt;
  /// Revisión gestionada por el servidor (#59). El cliente la envía como
  /// `expectedRevision` al editar, cambiar el estado o eliminar.
  final int revision;

  TaskItem({
    required this.id,
    required this.userId,
    this.subjectId,
    required this.title,
    required this.dueAt,
    this.priority = 2,
    required this.estimatedMinutes,
    required this.remainingMinutes,
    this.divisible = true,
    this.status = 'pending',
    this.createdAt,
    this.updatedAt,
    this.revision = 1,
  }) {
    if (title.trim().isEmpty) {
      throw ArgumentError('El título no puede estar vacío.');
    }
    if (priority < 1 || priority > 3) {
      throw ArgumentError('La prioridad debe estar entre 1 y 3 (recibido: $priority).');
    }
    if (estimatedMinutes <= 0) {
      throw ArgumentError('Los minutos estimados deben ser mayores a 0.');
    }
    if (remainingMinutes < 0) {
      throw ArgumentError('Los minutos restantes no pueden ser negativos.');
    }
    if (status != 'pending' && status != 'done') {
      throw ArgumentError("El status debe ser 'pending' o 'done'.");
    }
  }

  bool get isCompleted => status == 'done';

  TaskItem copyWith({
    String? id,
    String? userId,
    String? subjectId,
    String? title,
    DateTime? dueAt,
    int? priority,
    int? estimatedMinutes,
    int? remainingMinutes,
    bool? divisible,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? revision,
  }) {
    return TaskItem(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      subjectId: subjectId ?? this.subjectId,
      title: title ?? this.title,
      dueAt: dueAt ?? this.dueAt,
      priority: priority ?? this.priority,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      remainingMinutes: remainingMinutes ?? this.remainingMinutes,
      divisible: divisible ?? this.divisible,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      revision: revision ?? this.revision,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id.isNotEmpty) 'id': id,
      'user_id': userId,
      if (subjectId != null) 'subject_id': subjectId,
      'title': title,
      'due_at': dueAt.toIso8601String(),
      'priority': priority,
      'estimated_minutes': estimatedMinutes,
      'remaining_minutes': remainingMinutes,
      'divisible': divisible,
      'status': status,
    };
  }

  factory TaskItem.fromMap(Map<String, dynamic> map) {
    return TaskItem(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      subjectId: map['subject_id'] as String?,
      title: map['title'] as String,
      dueAt: DateTime.parse(map['due_at'] as String),
      priority: map['priority'] as int? ?? 2,
      estimatedMinutes: map['estimated_minutes'] as int? ?? 60,
      remainingMinutes: map['remaining_minutes'] as int? ?? 0,
      divisible: map['divisible'] as bool? ?? true,
      status: map['status'] as String? ?? 'pending',
      createdAt: map['created_at'] != null ? DateTime.parse(map['created_at'] as String) : null,
      updatedAt: map['updated_at'] != null ? DateTime.parse(map['updated_at'] as String) : null,
      revision: (map['revision'] as num?)?.toInt() ?? 1,
    );
  }
}