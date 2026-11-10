import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../lib/features/schedule/upsa_pdf_parser.dart';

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

  final file = File('test/fixtures/HORARIO.pdf');
  test(
    'Verificar extraccion completa del horario UPSA',
    () {
      expect(file.existsSync(), isTrue);

      final bytes = file.readAsBytesSync();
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
      expect(result.subjects.length, 7);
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
    skip: !file.existsSync() ? 'PDF local no disponible.' : false,
  );
}
