import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import '../lib/features/schedule/upsa_pdf_parser.dart';

// PDF local de pruebas (7 materias, 14 bloques). Es un archivo distinto del
// PDF de referencia del issue #3 (ver upsa_reference_pdf_test.dart).
// No se sube a Git: si no está o está vacío, el test se salta.
// No se imprime nada del PDF (nombres de docentes/estudiantes).
const _pdfPath = 'fixtures/horario_test.pdf';

Object _skip() {
  final f = File(_pdfPath);
  if (!f.existsSync() || f.lengthSync() == 0) {
    return 'PDF local no disponible ($_pdfPath)';
  }
  return false;
}

void main() {
  test('Verificar extraccion completa del horario UPSA', () {
    final bytes = File(_pdfPath).readAsBytesSync();
    final result = UpsaPdfParser.parsePdfBytes(bytes);

    expect(result.subjects.length, 7);
    expect(result.blocks.length, 14);
    expect(result.issues.map((i) => i.toString()), isEmpty,
        reason: 'un PDF UPSA válido no debe generar avisos',);

    final keys =
        result.subjects.map((s) => '${s.courseCode}-${s.groupCode}').toSet();
    for (final b in result.blocks) {
      final label = '${b.courseCode}-${b.groupCode} día ${b.weekday}';
      expect(keys, contains('${b.courseCode}-${b.groupCode}'), reason: label);
      expect(b.weekday, inInclusiveRange(1, 6), reason: label);
      expect(b.startMinute, lessThan(b.endMinute), reason: label);
    }
  }, skip: _skip(),);
}
