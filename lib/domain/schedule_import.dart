/// HU-04 · Contrato de persistencia de un horario importado y confirmado.
///
/// Dominio puro: sin Flutter, Supabase ni referencias al PDF. Implementa el
/// contrato objetivo de `docs/02_DATA_CONTRACTS.md` (ImportedSubject,
/// ImportedBlock y ScheduleRepository).
library;

import 'models.dart';

class ImportedSubject {
  final String code;
  final String group;
  final String name;
  final String? instructor;

  const ImportedSubject({
    required this.code,
    required this.group,
    required this.name,
    this.instructor,
  });

  /// `code` + `group` identifica un grupo académico.
  String get key => '$code-$group';
}

class ImportedBlock {
  final String code;
  final String group;
  final int weekday; // ISO 1..7
  final int startMinute;
  final int endMinute; // excluyente
  final String? room;
  final int? pageNumber; // solo diagnóstico; no se persiste.

  const ImportedBlock({
    required this.code,
    required this.group,
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
    this.room,
    this.pageNumber,
  });

  String get subjectKey => '$code-$group';

  /// Identidad de un bloque para detectar duplicados (el aula no cuenta).
  String get identity => '$subjectKey|$weekday|$startMinute|$endMinute';
}

/// Lote ya validado y sin duplicados, listo para enviarse al repositorio.
class ConfirmedImport {
  final DateTime validFrom;
  final DateTime validUntil;
  final List<ImportedSubject> subjects;
  final List<ImportedBlock> blocks;

  const ConfirmedImport._(
    this.validFrom,
    this.validUntil,
    this.subjects,
    this.blocks,
  );
}

class InvalidImportException implements Exception {
  final List<String> problems;

  const InvalidImportException(this.problems);

  @override
  String toString() => 'Importación inválida: ${problems.join('; ')}';
}

/// Límite defensivo; un horario UPSA real tiene decenas de bloques.
const kMaxImportedBlocks = 200;
const kMaxImportedSubjects = 50;

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Valida y normaliza un lote confirmado:
/// - recorta espacios; vigencia como fecha local y `validFrom <= validUntil`;
/// - materias con código, grupo y nombre, sin claves repetidas;
/// - bloques válidos según [ScheduleBlock] y asociados a una materia del lote;
/// - elimina bloques idénticos (misma materia, día y horas).
///
/// Lanza [InvalidImportException] con todos los problemas encontrados.
/// La vigencia la decide el estudiante: nunca se infiere aquí.
ConfirmedImport normalizeConfirmedImport({
  required DateTime validFrom,
  required DateTime validUntil,
  required List<ImportedSubject> subjects,
  required List<ImportedBlock> blocks,
}) {
  final problems = <String>[];
  final from = _dateOnly(validFrom);
  final until = _dateOnly(validUntil);
  if (until.isBefore(from)) {
    problems.add('La vigencia termina antes de empezar.');
  }
  if (subjects.isEmpty) problems.add('No hay materias para guardar.');
  if (subjects.length > kMaxImportedSubjects) {
    problems.add('Demasiadas materias (máx. $kMaxImportedSubjects).');
  }
  if (blocks.length > kMaxImportedBlocks) {
    problems.add('Demasiados bloques (máx. $kMaxImportedBlocks).');
  }

  final cleanSubjects = <ImportedSubject>[];
  final keys = <String>{};
  for (final s in subjects) {
    final instructor = s.instructor?.trim();
    final clean = ImportedSubject(
      code: s.code.trim(),
      group: s.group.trim(),
      name: s.name.trim(),
      instructor: (instructor == null || instructor.isEmpty) ? null : instructor,
    );
    if (clean.code.isEmpty || clean.group.isEmpty || clean.name.isEmpty) {
      problems.add('La materia "${clean.key}" está incompleta.');
    }
    if (!keys.add(clean.key)) {
      problems.add('La materia ${clean.key} está repetida.');
    }
    cleanSubjects.add(clean);
  }

  final cleanBlocks = <ImportedBlock>[];
  final seen = <String>{};
  for (final b in blocks) {
    final room = b.room?.trim();
    final clean = ImportedBlock(
      code: b.code.trim(),
      group: b.group.trim(),
      weekday: b.weekday,
      startMinute: b.startMinute,
      endMinute: b.endMinute,
      room: (room == null || room.isEmpty) ? null : room,
      pageNumber: b.pageNumber,
    );
    final label = '${clean.subjectKey} día ${clean.weekday} '
        '${clean.startMinute}-${clean.endMinute}';
    if (clean.weekday < 1 ||
        clean.weekday > 7 ||
        clean.startMinute < 0 ||
        clean.endMinute > 1440 ||
        clean.startMinute >= clean.endMinute) {
      problems.add('El bloque $label es inválido.');
      continue;
    }
    if (!keys.contains(clean.subjectKey)) {
      problems.add('El bloque $label no corresponde a ninguna materia.');
      continue;
    }
    if (seen.add(clean.identity)) cleanBlocks.add(clean);
  }

  if (problems.isNotEmpty) throw InvalidImportException(problems);
  return ConfirmedImport._(
    from,
    until,
    List.unmodifiable(cleanSubjects),
    List.unmodifiable(cleanBlocks),
  );
}

/// Contrato de persistencia de horarios (`docs/02_DATA_CONTRACTS.md`).
abstract interface class ScheduleRepository {
  /// Guarda un horario importado **ya confirmado** por el estudiante.
  ///
  /// Atómico: o se aplica todo o nada. Idempotente: repetir la misma llamada
  /// deja el mismo conjunto de materias y bloques. Reemplaza solo los bloques
  /// `pdf_upsa` cuya vigencia se cruza con `[validFrom, validUntil]`; nunca
  /// borra ni duplica bloques registrados manualmente.
  ///
  /// Lanza [InvalidImportException] si el lote no es válido (sin tocar la
  /// base) y [StateError] si no hay sesión.
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  });

  /// Bloques (manuales e importados) vigentes en la semana ISO que contiene
  /// [referenceDate].
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate);
}

/// Lunes y domingo (fechas locales) de la semana de [referenceDate].
(DateTime, DateTime) isoWeekBounds(DateTime referenceDate) {
  final day = _dateOnly(referenceDate);
  final monday = DateTime(day.year, day.month, day.day - (day.weekday - 1));
  final sunday = DateTime(monday.year, monday.month, monday.day + 6);
  return (monday, sunday);
}
