import '../models.dart';

/// HU-07 / #8 · Franja semanal que el estudiante reserva para algo personal.
///
/// Modelo de dominio puro (sin Flutter ni Supabase). Se persiste en
/// `personal_blocks`; no es una clase ni tiene materia.
///
/// Reglas (PROPUESTA; pendiente de aprobación de la líder):
/// - Título obligatorio (se recorta).
/// - Día ISO 1..7, minutos `[inicio, fin)` con `0 <= inicio < fin <= 1440`.
///   Un bloqueo que cruza medianoche se registra como dos.
/// - Vigencia en fechas locales, `validUntil >= validFrom`. La indica el
///   estudiante; nunca se infiere.
/// - Se permiten cruces con clases y con otros bloqueos.
class PersonalBlock {
  final String id;
  final String title;
  final int weekday; // ISO: lunes 1 ... domingo 7.
  final int startMinute; // Minutos desde medianoche local, incluyente.
  final int endMinute; // Excluyente, máximo 1440.
  final DateTime validFrom; // Solo fecha (hora 00:00 local).
  final DateTime validUntil; // Solo fecha (hora 00:00 local), incluyente.

  PersonalBlock._({
    required this.id,
    required this.title,
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
    required this.validFrom,
    required this.validUntil,
  });

  /// Valida y normaliza (recorta textos, descarta la hora de las fechas).
  /// Lanza [InvalidPersonalBlock] con el primer problema encontrado.
  factory PersonalBlock({
    String id = '',
    required String title,
    required int weekday,
    required int startMinute,
    required int endMinute,
    required DateTime validFrom,
    required DateTime validUntil,
  }) {
    final from = _dateOnly(validFrom);
    final until = _dateOnly(validUntil);
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw const InvalidPersonalBlock(PersonalBlockIssue.missingTitle);
    }
    if (weekday < 1 || weekday > 7) {
      throw const InvalidPersonalBlock(PersonalBlockIssue.invalidWeekday);
    }
    if (startMinute < 0 || endMinute > 1440 || startMinute >= endMinute) {
      throw const InvalidPersonalBlock(PersonalBlockIssue.invalidTimeRange);
    }
    if (until.isBefore(from)) {
      throw const InvalidPersonalBlock(PersonalBlockIssue.invalidValidity);
    }
    return PersonalBlock._(
      id: id.trim(),
      title: trimmedTitle,
      weekday: weekday,
      startMinute: startMinute,
      endMinute: endMinute,
      validFrom: from,
      validUntil: until,
    );
  }

  PersonalBlock copyWith({
    String? id,
    String? title,
    int? weekday,
    int? startMinute,
    int? endMinute,
    DateTime? validFrom,
    DateTime? validUntil,
  }) =>
      PersonalBlock(
        id: id ?? this.id,
        title: title ?? this.title,
        weekday: weekday ?? this.weekday,
        startMinute: startMinute ?? this.startMinute,
        endMinute: endMinute ?? this.endMinute,
        validFrom: validFrom ?? this.validFrom,
        validUntil: validUntil ?? this.validUntil,
      );

  /// Intervalo ocupado que `AvailabilityEngine` ya sabe descontar, junto con
  /// las clases. `subjectCode` queda vacío porque no hay materia.
  ///
  /// TODO(líder, #9): decidir si el motor recibe los bloqueos con un tipo
  /// propio; mientras tanto no se cambia su firma.
  ScheduleBlock toScheduleBlock() => ScheduleBlock(
        id: id,
        subjectCode: '',
        subjectName: title,
        weekday: weekday,
        startMinute: startMinute,
        endMinute: endMinute,
        validFrom: validFrom,
        validUntil: validUntil,
      );

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}

/// Motivo por el que un bloqueo no es válido. La UI decide el texto.
enum PersonalBlockIssue {
  missingTitle,
  invalidWeekday,
  invalidTimeRange,
  invalidValidity,

  /// La base de datos rechazó los valores (CHECK / NOT NULL). No debería
  /// ocurrir si el modelo se construyó con el factory; se cubre por defensa.
  rejectedByDatabase,
}

class InvalidPersonalBlock implements Exception {
  final PersonalBlockIssue issue;
  const InvalidPersonalBlock(this.issue);

  @override
  String toString() => 'InvalidPersonalBlock($issue)';
}
