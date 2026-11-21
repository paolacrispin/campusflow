/// HU-15 / #30 · Clase registrada manualmente por el estudiante.
///
/// Modelo de dominio puro (sin Flutter ni Supabase). Se persiste en
/// `schedule_blocks` con `source = 'manual'`; la reimportación de un PDF
/// nunca borra ni modifica estos bloques.
///
/// Reglas (aprobadas por la líder, nov-2026):
/// - La materia (y por tanto el grupo) es obligatoria: `subjectId` no vacío.
/// - Día ISO 1..7, minutos `[inicio, fin)` con `0 <= inicio < fin <= 1440`.
/// - Vigencia en fechas locales, `validUntil >= validFrom`. La indica el
///   estudiante; nunca se infiere.
/// - Se permiten clases que se crucen con otras (no se rechazan choques).
class ManualClassBlock {
  final String id;
  final String subjectId;
  final int weekday; // ISO: lunes 1 ... domingo 7.
  final int startMinute; // Minutos desde medianoche local, incluyente.
  final int endMinute; // Excluyente, máximo 1440.
  final DateTime validFrom; // Solo fecha (hora 00:00 local).
  final DateTime validUntil; // Solo fecha (hora 00:00 local), incluyente.
  final String? room;

  ManualClassBlock._({
    required this.id,
    required this.subjectId,
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
    required this.validFrom,
    required this.validUntil,
    required this.room,
  });

  /// Valida y normaliza (recorta textos, descarta la hora de las fechas).
  /// Lanza [InvalidManualClass] con el primer problema encontrado.
  factory ManualClassBlock({
    String id = '',
    required String subjectId,
    required int weekday,
    required int startMinute,
    required int endMinute,
    required DateTime validFrom,
    required DateTime validUntil,
    String? room,
  }) {
    final from = _dateOnly(validFrom);
    final until = _dateOnly(validUntil);
    final subject = subjectId.trim();
    if (subject.isEmpty) {
      throw const InvalidManualClass(ManualClassIssue.missingSubject);
    }
    if (weekday < 1 || weekday > 7) {
      throw const InvalidManualClass(ManualClassIssue.invalidWeekday);
    }
    if (startMinute < 0 || endMinute > 1440 || startMinute >= endMinute) {
      throw const InvalidManualClass(ManualClassIssue.invalidTimeRange);
    }
    if (until.isBefore(from)) {
      throw const InvalidManualClass(ManualClassIssue.invalidValidity);
    }
    final trimmedRoom = room?.trim();
    return ManualClassBlock._(
      id: id.trim(),
      subjectId: subject,
      weekday: weekday,
      startMinute: startMinute,
      endMinute: endMinute,
      validFrom: from,
      validUntil: until,
      room: (trimmedRoom == null || trimmedRoom.isEmpty) ? null : trimmedRoom,
    );
  }

  ManualClassBlock copyWith({
    String? id,
    String? subjectId,
    int? weekday,
    int? startMinute,
    int? endMinute,
    DateTime? validFrom,
    DateTime? validUntil,
    String? room,
    bool clearRoom = false,
  }) =>
      ManualClassBlock(
        id: id ?? this.id,
        subjectId: subjectId ?? this.subjectId,
        weekday: weekday ?? this.weekday,
        startMinute: startMinute ?? this.startMinute,
        endMinute: endMinute ?? this.endMinute,
        validFrom: validFrom ?? this.validFrom,
        validUntil: validUntil ?? this.validUntil,
        room: clearRoom ? null : (room ?? this.room),
      );

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}

/// Motivo por el que una clase manual no es válida. La UI decide el texto.
enum ManualClassIssue {
  missingSubject,
  invalidWeekday,
  invalidTimeRange,
  invalidValidity,

  /// La base de datos rechazó los valores (CHECK). No debería ocurrir si el
  /// modelo se construyó con el factory, pero se cubre por defensa.
  rejectedByDatabase,
}

class InvalidManualClass implements Exception {
  final ManualClassIssue issue;
  const InvalidManualClass(this.issue);

  @override
  String toString() => 'InvalidManualClass($issue)';
}
