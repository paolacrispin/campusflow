import 'dart:io';

import 'package:dabe_student_planner/features/schedule/upsa_pdf_parser.dart';
import 'package:flutter_test/flutter_test.dart';

// Issue #3 · Validación con el PDF UPSA de referencia (8 materias, 13 bloques).
//
// El PDF real NO se sube a Git (`*.pdf` está ignorado) ni a CI: si no está
// en tu máquina, o está vacío, el test se salta.
// Para correrlo: copia el PDF de referencia a `fixtures/horario_referencia.pdf`.
//
// Solo se comparan siglas, días y horas; no se imprime nada del PDF.
const _pdfPath = 'fixtures/horario_referencia.pdf';

Object _skip() {
  final f = File(_pdfPath);
  if (!f.existsSync()) return 'PDF de referencia no disponible ($_pdfPath)';
  if (f.lengthSync() == 0) return 'PDF de referencia vacío ($_pdfPath)';
  return false;
}

void main() {
  group('PDF UPSA de referencia', () {
    late UpsaScheduleResult result;
    late Set<String> subjectKeys;

    setUpAll(() {
      if (_skip() != false) return;
      result = UpsaPdfParser.parsePdfBytes(File(_pdfPath).readAsBytesSync());
      subjectKeys =
          result.subjects.map((s) => '${s.courseCode}-${s.groupCode}').toSet();
    });

    test('extrae 8 materias, incluida la sigla con sufijo SI515PG', () {
      expect(result.subjects.length, 8);
      expect(subjectKeys.length, 8, reason: 'no debe haber materias repetidas');
      expect(subjectKeys, contains('SI515PG-B'));
      for (final s in result.subjects) {
        expect(s.name.trim(), isNotEmpty, reason: '${s.courseCode}-${s.groupCode}');
      }
    });

    test('extrae 13 bloques, todos asociados a su materia', () {
      expect(result.blocks.length, 13);
      final orphans = result.blocks
          .where((b) => !subjectKeys.contains('${b.courseCode}-${b.groupCode}'))
          .map((b) => '${b.courseCode}-${b.groupCode}')
          .toList();
      expect(orphans, isEmpty, reason: 'bloques sin materia: $orphans');
      expect(
        result.blocks.where((b) => b.courseCode == 'SI515PG').length,
        2,
      );
    });

    test('no genera avisos de formato', () {
      expect(result.issues.map((i) => i.toString()), isEmpty);
      expect(result.requiresReview, isFalse);
    });

    test('bloques con día y horas válidos; la página de recordatorios no crea clases', () {
      for (final b in result.blocks) {
        final label = '${b.courseCode}-${b.groupCode} día ${b.weekday}';
        expect(b.weekday, inInclusiveRange(1, 6), reason: label);
        expect(b.startMinute, lessThan(b.endMinute), reason: label);
        expect(b.room.trim(), isNotEmpty, reason: label);
      }
      // La página 2 menciona "de 09:00 a 12:00 y de 14:00 a 18:30":
      // ningún bloque debe salir de ahí.
      expect(
        result.blocks.where((b) =>
            (b.startMinute == 9 * 60 && b.endMinute == 12 * 60) ||
            (b.startMinute == 14 * 60 && b.endMinute == 18 * 60 + 30),),
        isEmpty,
      );
    });
  }, skip: _skip(),);
}
