/// HU-03 · Modelos editables para revisar un horario importado.
///
/// Viven SOLO en memoria. Nada de este archivo toca Supabase ni `lib/data/`.
/// No reemplazan al contrato del parser (#3): se construyen a partir de él
/// en `ImportReviewController.fromParserResult`.

const kDayNames = [
  '',
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

String dayName(int weekday) =>
    weekday >= 1 && weekday <= 7 ? kDayNames[weekday] : 'Día $weekday';

enum IssueSeverity { error, warning }

class ReviewIssue {
  final IssueSeverity severity;
  final String message;

  const ReviewIssue(this.severity, this.message);

  bool get isError => severity == IssueSeverity.error;
}

/// "07:30" -> 450. Devuelve null si el formato no es HH:MM válido.
/// Acepta "24:00" (1440) como fin excluyente, igual que ScheduleBlock.
int? parseHhMm(String text) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(text.trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (min > 59 || h > 24 || (h == 24 && min != 0)) return null;
  return h * 60 + min;
}

String formatHhMm(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

/// Materia/grupo editable. `uid` es estable para las keys de los widgets.
class EditableSubject {
  EditableSubject({
    required this.uid,
    required this.courseCode,
    required this.groupCode,
    required this.name,
    this.instructor = '',
  });

  final int uid;
  String courseCode;
  String groupCode;
  String name;
  String instructor;

  String get key => '${courseCode.trim()}-${groupCode.trim()}';
}

/// Bloque horario editable. Las horas se guardan como texto mientras el
/// usuario escribe; se validan y convierten a minutos al confirmar.
class EditableBlock {
  EditableBlock({
    required this.uid,
    required this.courseCode,
    required this.groupCode,
    required this.weekday,
    required this.startText,
    required this.endText,
    this.room = '',
  });

  final int uid;
  String courseCode;
  String groupCode;
  int weekday;
  String startText;
  String endText;
  String room;

  String get subjectKey => '${courseCode.trim()}-${groupCode.trim()}';
  int? get startMinute => parseHhMm(startText);
  int? get endMinute => parseHhMm(endText);

  String get label => '$subjectKey (${dayName(weekday)} $startText–$endText)';
}

// ---------- Resultado que se entrega al confirmar (lo consume HU-04) ----------

class ConfirmedSubject {
  final String courseCode;
  final String groupCode;
  final String name;
  final String instructor;

  const ConfirmedSubject({
    required this.courseCode,
    required this.groupCode,
    required this.name,
    required this.instructor,
  });
}

class ConfirmedBlock {
  final String courseCode;
  final String groupCode;
  final int weekday; // ISO 1..7
  final int startMinute;
  final int endMinute; // excluyente
  final String room;

  const ConfirmedBlock({
    required this.courseCode,
    required this.groupCode,
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
    required this.room,
  });
}

/// Lo que la pantalla entrega en `onConfirm`. HU-04 lo convierte a
/// `ScheduleBlock` (que necesita `id`) y lo guarda sin duplicados.
class ImportReviewResult {
  final List<ConfirmedSubject> subjects;
  final List<ConfirmedBlock> blocks;

  const ImportReviewResult({required this.subjects, required this.blocks});
}

// ---------------------------- Validación ----------------------------

/// Reglas de la vista previa. Los errores bloquean "Confirmar";
/// las advertencias solo se muestran.
List<ReviewIssue> validateReview(
  List<EditableSubject> subjects,
  List<EditableBlock> blocks,
) {
  final issues = <ReviewIssue>[];
  void error(String m) => issues.add(ReviewIssue(IssueSeverity.error, m));
  void warning(String m) => issues.add(ReviewIssue(IssueSeverity.warning, m));

  if (subjects.isEmpty) error('No hay materias para importar.');

  final keys = <String>{};
  for (final s in subjects) {
    final label = s.courseCode.trim().isEmpty ? '(sin código)' : s.key;
    if (s.courseCode.trim().isEmpty) error('Una materia no tiene código.');
    if (s.groupCode.trim().isEmpty) error('La materia $label no tiene grupo.');
    if (s.name.trim().isEmpty) error('La materia $label no tiene nombre.');
    if (!keys.add(s.key)) error('La materia ${s.key} está repetida.');
    if (s.instructor.trim().isEmpty) {
      warning('La materia $label no tiene docente.');
    }
    if (!blocks.any((b) => b.subjectKey == s.key)) {
      warning('La materia $label no tiene bloques horarios.');
    }
  }

  for (final b in blocks) {
    if (!keys.contains(b.subjectKey)) {
      error('El bloque ${b.label} no corresponde a ninguna materia.');
    }
    if (b.weekday < 1 || b.weekday > 7) {
      error('El bloque ${b.label} tiene un día inválido.');
    }
    final start = b.startMinute;
    final end = b.endMinute;
    if (start == null || end == null) {
      error('El bloque ${b.label} tiene una hora inválida (usa HH:MM).');
    } else if (start >= end) {
      error('En el bloque ${b.label} la hora de inicio debe ser menor que la de fin.');
    }
    if (b.room.trim().isEmpty) warning('El bloque ${b.label} no tiene aula.');
  }

  // Duplicados exactos (error) y cruces de horario (advertencia).
  final valid = blocks
      .where((b) =>
          b.startMinute != null &&
          b.endMinute != null &&
          b.startMinute! < b.endMinute!,)
      .toList();
  for (var i = 0; i < valid.length; i++) {
    for (var j = i + 1; j < valid.length; j++) {
      final a = valid[i], c = valid[j];
      if (a.weekday != c.weekday) continue;
      final sameTime =
          a.startMinute == c.startMinute && a.endMinute == c.endMinute;
      if (sameTime && a.subjectKey == c.subjectKey) {
        error('El bloque ${a.label} está duplicado.');
      } else if (a.startMinute! < c.endMinute! &&
          c.startMinute! < a.endMinute!) {
        warning('Los bloques ${a.label} y ${c.label} se cruzan.');
      }
    }
  }

  return issues;
}