import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../lib/features/schedule/upsa_pdf_parser.dart';

// Los PDFs reales NO se suben a Git: si no están o están vacíos, se saltan.
// No se imprime nada del PDF (nombres de docentes/estudiantes).

/// PDF de referencia del issue #3 (8 materias, 13 bloques).
const _referencePath = 'test/fixtures/HORARIO.pdf';

/// PDF local de pruebas, distinto del de referencia (7 materias, 14 bloques).
const _localPath = 'fixtures/horario_test.pdf';

Object _skipIfMissing(String path) {
  final f = File(path);
  if (!f.existsSync() || f.lengthSync() == 0) {
    return 'PDF local no disponible ($path)';
  }
  return false;
}

void main() {
  test('un PDF sintético vacío no inventa materias ni clases', () {
    final document = PdfDocument();
    document.pages.add();
    final bytes = document.saveSync();
    document.dispose();

    final result = UpsaPdfParser.parsePdfBytes(Uint8List.fromList(bytes));
    expect(result.subjects, isEmpty);
    expect(result.blocks, isEmpty);
  });

  test(
    'Verificar extraccion completa del horario UPSA',
    () {
      final bytes = File(_referencePath).readAsBytesSync();
      final document = PdfDocument(inputBytes: bytes);
      final text = PdfTextExtractor(document).extractText();
      document.dispose();
      expect(
        text.trim(),
        isNotEmpty,
        reason: 'El PDF debe contener texto seleccionable.',
      );
      final result = UpsaPdfParser.parsePdfBytes(bytes);

      expect(result.subjects.isNotEmpty, isTrue);
      expect(result.blocks.isNotEmpty, isTrue);
      expect(result.subjects.length, 8);
      expect(result.blocks.length, 13);
      expect(
        result.subjects.every(
          (s) =>
              s.courseCode.isNotEmpty &&
              s.groupCode.isNotEmpty &&
              s.name.isNotEmpty,
        ),
        isTrue,
      );
      expect(
        result.blocks.every(
          (b) =>
              b.courseCode.isNotEmpty &&
              b.groupCode.isNotEmpty &&
              b.weekday >= 1 &&
              b.weekday <= 6 &&
              b.startMinute >= 0 &&
              b.endMinute <= 1440 &&
              b.startMinute < b.endMinute,
        ),
        isTrue,
      );
    },
    skip: _skipIfMissing(_referencePath),
  );

  test(
    'PDF local de pruebas: 7 materias, 14 bloques y sin avisos',
    () {
      final bytes = File(_localPath).readAsBytesSync();
      final result = UpsaPdfParser.parsePdfBytes(bytes);

      expect(result.subjects.length, 7);
      expect(result.blocks.length, 14);
      expect(
        result.issues.map((i) => i.toString()),
        isEmpty,
        reason: 'un PDF UPSA válido no debe generar avisos',
      );

      final keys =
          result.subjects.map((s) => '${s.courseCode}-${s.groupCode}').toSet();
      for (final b in result.blocks) {
        final label = '${b.courseCode}-${b.groupCode} día ${b.weekday}';
        expect(keys, contains('${b.courseCode}-${b.groupCode}'), reason: label);
        expect(b.weekday, inInclusiveRange(1, 6), reason: label);
        expect(b.startMinute, lessThan(b.endMinute), reason: label);
      }
    },
    skip: _skipIfMissing(_localPath),
  );
}
