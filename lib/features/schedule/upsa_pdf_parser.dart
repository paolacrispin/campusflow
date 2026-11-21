import 'dart:typed_data';
import 'package:syncfusion_flutter_pdf/pdf.dart';

class ParsedSubject {
  final String courseCode;
  final String groupCode;
  final String name;
  final String? instructor;

  ParsedSubject({
    required this.courseCode,
    required this.groupCode,
    required this.name,
    this.instructor,
  });
}

class ParsedBlock {
  final String courseCode;
  final String groupCode;
  final int weekday; // 1 = Lunes ... 6 = Sábado
  final int startMinute;
  final int endMinute;
  final String room;

  ParsedBlock({
    required this.courseCode,
    required this.groupCode,
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
    required this.room,
  });
}

/// Gravedad de un aviso del lector de PDF.
/// - error: algo del PDF no se pudo leer; el horario queda incompleto.
/// - warning: se leyó, pero conviene revisarlo.
enum ImportIssueSeverity { error, warning }

/// Aviso del lector de PDF (docs/02_DATA_CONTRACTS.md · `ImportIssue`).
/// Los mensajes no incluyen datos personales: solo siglas, horas y ubicación.
class ImportIssue {
  final ImportIssueSeverity severity;
  final String message;

  /// Dónde se encontró, p. ej. "tabla de materias" o "grilla de horario".
  final String? location;

  const ImportIssue(this.severity, this.message, {this.location});

  bool get isError => severity == ImportIssueSeverity.error;

  @override
  String toString() =>
      location == null ? message : '$message ($location)';
}

class UpsaScheduleResult {
  final List<ParsedSubject> subjects;
  final List<ParsedBlock> blocks;

  /// Errores de formato y advertencias detectados al leer el PDF.
  final List<ImportIssue> issues;

  UpsaScheduleResult({
    required this.subjects,
    required this.blocks,
    this.issues = const [],
  });

  /// true si hay algún aviso que la persona debería revisar.
  bool get requiresReview => issues.isNotEmpty;
}

/// El archivo no se pudo abrir como PDF (vacío, dañado o no es PDF).
class UpsaPdfFormatException implements Exception {
  final String message;
  const UpsaPdfFormatException(this.message);

  @override
  String toString() => message;
}

/// Línea de texto de la grilla con su posición horizontal en la página.
/// Permite probar la lectura de la grilla sin un PDF real.
class PositionedLine {
  final String text;
  final double left;

  const PositionedLine(this.text, this.left);
}

class UpsaPdfParser {
  /// Línea de la tabla de materias: SIGLA - GRUPO.
  /// La sigla puede llevar letras al final (ej: HH111 - H, SI515PG - B).
  static final siglaRegex =
      RegExp(r'^([A-Z]{2,4}\d{3}[A-Z]{0,3})\s*-\s*([A-Z0-9]+)$');

  /// Algo con forma de "CÓDIGO - GRUPO" que no cumple [siglaRegex]:
  /// probablemente una sigla con un formato nuevo.
  static final _looseSiglaRegex = RegExp(r'^([A-Z0-9]{2,})\s*-\s*([A-Z0-9]+)$');

  static final _timeRegex = RegExp(r'^(\d{2}:\d{2})\s*-\s*(\d{2}:\d{2})$');
  static final _instructorRegex = RegExp(r'^(LIC|ING|MGS|DR|DRA)\.');

  // Márgenes de la grilla UPSA en página A4.
  static const double _tableLeft = 45.0;
  static const double _tableRight = 550.0;
  static const double _colWidth = (_tableRight - _tableLeft) / 6.0;

  static const _subjectsLocation = 'tabla de materias';
  static const _gridLocation = 'grilla de horario';

  static int timeToMinutes(String time) {
    final parts = time.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }

  static UpsaScheduleResult parsePdfBytes(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const UpsaPdfFormatException('El archivo está vacío.');
    }
    final PdfDocument document;
    try {
      document = PdfDocument(inputBytes: bytes);
    } catch (_) {
      throw const UpsaPdfFormatException(
        'El archivo no es un PDF válido o está dañado.',
      );
    }

    try {
      final fullText = PdfTextExtractor(document).extractText();
      final textLines =
          PdfTextExtractor(document).extractTextLines(startPageIndex: 0);
      return parseText(
        subjectLines: fullText.split('\n'),
        gridLines: [
          for (final l in textLines) PositionedLine(l.text, l.bounds.left),
        ],
      );
    } finally {
      document.dispose();
    }
  }

  /// Lógica del lector sin depender del PDF: recibe el texto ya extraído.
  static UpsaScheduleResult parseText({
    required List<String> subjectLines,
    required List<PositionedLine> gridLines,
  }) {
    final issues = <ImportIssue>[];
    final subjects = _parseSubjects(subjectLines, issues);
    final blocks = _parseBlocks(gridLines, issues);

    if (subjects.isEmpty) {
      issues.add(const ImportIssue(
        ImportIssueSeverity.error,
        'No se encontró ninguna materia. ¿Es un horario UPSA?',
        location: _subjectsLocation,
      ),);
    }
    if (blocks.isEmpty) {
      issues.add(const ImportIssue(
        ImportIssueSeverity.error,
        'No se encontró ningún bloque horario.',
        location: _gridLocation,
      ),);
    }

    // Bloques cuya sigla-grupo no está en la tabla de materias.
    final keys = {for (final s in subjects) '${s.courseCode}-${s.groupCode}'};
    final reported = <String>{};
    for (final b in blocks) {
      final key = '${b.courseCode}-${b.groupCode}';
      if (!keys.contains(key) && reported.add(key)) {
        issues.add(ImportIssue(
          ImportIssueSeverity.warning,
          'Los bloques de $key no tienen materia en la tabla de materias.',
          location: _gridLocation,
        ),);
      }
    }

    return UpsaScheduleResult(
      subjects: subjects,
      blocks: blocks,
      issues: issues,
    );
  }

  // 1. Materias: línea "SIGLA - GRUPO", luego nombre y (opcional) docente.
  static List<ParsedSubject> _parseSubjects(
    List<String> rawLines,
    List<ImportIssue> issues,
  ) {
    final lines =
        rawLines.map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    final subjects = <ParsedSubject>[];

    for (int i = 0; i < lines.length; i++) {
      final siglaMatch = siglaRegex.firstMatch(lines[i]);
      if (siglaMatch == null) {
        if (_looseSiglaRegex.hasMatch(lines[i])) {
          issues.add(ImportIssue(
            ImportIssueSeverity.warning,
            'Sigla con formato no reconocido: "${lines[i]}".',
            location: _subjectsLocation,
          ),);
        }
        continue;
      }

      final courseCode = siglaMatch.group(1)!;
      final groupCode = siglaMatch.group(2)!;
      String name = '';
      String? instructor;

      // La siguiente línea es el nombre de la materia.
      if (i + 1 < lines.length && !lines[i + 1].contains('***')) {
        name = lines[i + 1];
      }
      // La subsiguiente es el docente (LIC., ING., MGS., DR.).
      if (i + 2 < lines.length && _instructorRegex.hasMatch(lines[i + 2])) {
        instructor = lines[i + 2];
      }

      if (name.isEmpty) {
        issues.add(ImportIssue(
          ImportIssueSeverity.error,
          'La materia $courseCode-$groupCode no tiene nombre; no se importó.',
          location: _subjectsLocation,
        ),);
        continue;
      }
      subjects.add(
        ParsedSubject(
          courseCode: courseCode,
          groupCode: groupCode,
          name: name,
          instructor: instructor,
        ),
      );
    }
    return subjects;
  }

  // 2. Bloques: tres líneas seguidas "SIGLA GRUPO", "AULA", "HH:MM - HH:MM".
  //    El día sale de la columna según la posición horizontal de la hora.
  static List<ParsedBlock> _parseBlocks(
    List<PositionedLine> lines,
    List<ImportIssue> issues,
  ) {
    final blocks = <ParsedBlock>[];

    for (int i = 0; i < lines.length; i++) {
      final timeText = lines[i].text.trim();
      final timeMatch = _timeRegex.firstMatch(timeText);
      if (timeMatch == null) continue;

      if (i < 2) {
        issues.add(ImportIssue(
          ImportIssueSeverity.error,
          'Bloque $timeText sin sigla ni aula; no se importó.',
          location: _gridLocation,
        ),);
        continue;
      }

      final codeParts = lines[i - 2].text.trim().split(RegExp(r'\s+'));
      final room = lines[i - 1].text.trim();
      if (codeParts.length < 2) {
        issues.add(ImportIssue(
          ImportIssueSeverity.error,
          'Bloque $timeText sin sigla y grupo legibles; no se importó.',
          location: _gridLocation,
        ),);
        continue;
      }
      final courseCode = codeParts[0];
      final groupCode = codeParts[1];
      final label = '$courseCode-$groupCode $timeText';

      final start = timeToMinutes(timeMatch.group(1)!);
      final end = timeToMinutes(timeMatch.group(2)!);
      if (start >= end || end > 24 * 60) {
        issues.add(ImportIssue(
          ImportIssueSeverity.error,
          'El bloque $label tiene un horario inválido.',
          location: _gridLocation,
        ),);
      }

      final rawDay = ((lines[i].left - _tableLeft) / _colWidth).floor() + 1;
      final day = rawDay.clamp(1, 6);
      if (rawDay != day) {
        issues.add(ImportIssue(
          ImportIssueSeverity.warning,
          'El bloque $label está fuera de las columnas de la grilla; '
          'revisa el día.',
          location: _gridLocation,
        ),);
      }

      blocks.add(
        ParsedBlock(
          courseCode: courseCode,
          groupCode: groupCode,
          room: room,
          startMinute: start,
          endMinute: end,
          weekday: day,
        ),
      );
    }
    return blocks;
  }
}
