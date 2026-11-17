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

class UpsaScheduleResult {
  final List<ParsedSubject> subjects;
  final List<ParsedBlock> blocks;

  UpsaScheduleResult({
    required this.subjects,
    required this.blocks,
  });
}

class UpsaPdfParser {
  /// Línea de la tabla de materias: SIGLA - GRUPO.
  /// La sigla puede llevar letras al final (ej: HH111 - H, SI515PG - B).
  static final siglaRegex =
      RegExp(r'^([A-Z]{2,4}\d{3}[A-Z]{0,3})\s*-\s*([A-Z0-9]+)$');

  static int timeToMinutes(String time) {
    final parts = time.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }

  static UpsaScheduleResult parsePdfBytes(Uint8List bytes) {
    final PdfDocument document = PdfDocument(inputBytes: bytes);
    final List<ParsedSubject> subjects = [];
    final List<ParsedBlock> blocks = [];

    // 1. Extraer materias por líneas consecutivas
    final fullText = PdfTextExtractor(document).extractText();
    final lines = fullText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    for (int i = 0; i < lines.length; i++) {
      final siglaMatch = siglaRegex.firstMatch(lines[i]);
      if (siglaMatch != null) {
        final courseCode = siglaMatch.group(1)!;
        final groupCode = siglaMatch.group(2)!;
        String name = '';
        String? instructor;

        // Si la siguiente línea es el nombre de la materia
        if (i + 1 < lines.length && !lines[i + 1].contains('***')) {
          name = lines[i + 1];
        }
        // Si la subsiguiente es el docente (ej: LIC., ING., MGS., DR.)
        if (i + 2 < lines.length &&
            RegExp(r'^(LIC|ING|MGS|DR|DRA)\.').hasMatch(lines[i + 2])) {
          instructor = lines[i + 2];
        }

        if (name.isNotEmpty) {
          subjects.add(
            ParsedSubject(
              courseCode: courseCode,
              groupCode: groupCode,
              name: name,
              instructor: instructor,
            ),
          );
        }
      }
    }

    // 2. Extraer bloques con cálculo de coordenadas para el día
    final textLines =
        PdfTextExtractor(document).extractTextLines(startPageIndex: 0);

    // Ajuste de márgenes según la grilla UPSA en página A4
    const double tableLeft = 45.0;
    const double tableRight = 550.0;
    const double colWidth = (tableRight - tableLeft) / 6.0;

    final timeRegex = RegExp(r'^(\d{2}:\d{2})\s*-\s*(\d{2}:\d{2})$');

    for (int i = 0; i < textLines.length; i++) {
      final currentLine = textLines[i].text.trim();
      final timeMatch = timeRegex.firstMatch(currentLine);

      if (timeMatch != null && i >= 2) {
        final lineCode = textLines[i - 2].text.trim();
        final lineRoom = textLines[i - 1].text.trim();

        final codeParts = lineCode.split(RegExp(r'\s+'));
        if (codeParts.length >= 2) {
          final x = textLines[i].bounds.left;

          int day = ((x - tableLeft) / colWidth).floor() + 1;
          if (day < 1) day = 1;
          if (day > 6) day = 6;

          blocks.add(
            ParsedBlock(
              courseCode: codeParts[0],
              groupCode: codeParts[1],
              room: lineRoom,
              startMinute: timeToMinutes(timeMatch.group(1)!),
              endMinute: timeToMinutes(timeMatch.group(2)!),
              weekday: day,
            ),
          );
        }
      }
    }

    document.dispose();
    return UpsaScheduleResult(
      subjects: subjects,
      blocks: blocks,
    );
  }
}