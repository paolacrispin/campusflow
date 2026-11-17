import 'dart:typed_data';

import 'package:dabe_student_planner/features/schedule/upsa_pdf_parser.dart';
import 'package:flutter_test/flutter_test.dart';

// Datos sintéticos con el formato del horario UPSA. Sin PDF ni datos reales.

// Posición horizontal aproximada de cada columna de la grilla (1 = lunes).
double _col(int day) => 60.0 + (day - 1) * 84.0;

List<PositionedLine> _block(String code, String room, String time, int day) => [
      PositionedLine(code, _col(day)),
      PositionedLine(room, _col(day)),
      PositionedLine(time, _col(day)),
    ];

const _subjectLines = [
  'SIGLA MATERIA DOCENTE',
  'AA100 - A',
  'MATERIA UNO',
  'ING. DOCENTE A',
  'BB200PG - B',
  'MATERIA DOS',
  'LIC. DOCENTE B',
  '*** HORARIO ***',
];

Iterable<String> _messages(UpsaScheduleResult r) => r.issues.map((i) => i.message);

void main() {
  group('siglaRegex', () {
    test('reconoce siglas simples y con letras al final', () {
      final re = UpsaPdfParser.siglaRegex;
      final cases = {
        'HH111 - H': ['HH111', 'H'],
        'SI220 - Z1': ['SI220', 'Z1'],
        'SI515PG - B': ['SI515PG', 'B'],
        'AB123X-A': ['AB123X', 'A'],
      };
      cases.forEach((line, expected) {
        final m = re.firstMatch(line);
        expect(m, isNotNull, reason: line);
        expect([m!.group(1), m.group(2)], expected, reason: line);
      });
    });

    test('no confunde otras líneas del PDF con una sigla', () {
      final re = UpsaPdfParser.siglaRegex;
      for (final line in [
        'SIGLA MATERIA DOCENTE',
        '18:40 - 20:10',
        'SI515PG B',
        'INGENIERÍA DE SISTEMAS (550 - 3)',
      ]) {
        expect(re.hasMatch(line), isFalse, reason: line);
      }
    });
  });

  group('parseText · errores de formato', () {
    test('horario correcto: materias, bloques con su día y sin avisos', () {
      final r = UpsaPdfParser.parseText(
        subjectLines: _subjectLines,
        gridLines: [
          ..._block('AA100 A', 'X101', '07:15 - 08:45', 1),
          ..._block('BB200PG B', 'X202', '18:40 - 20:10', 6),
        ],
      );

      expect(r.subjects.map((s) => '${s.courseCode}-${s.groupCode}'),
          ['AA100-A', 'BB200PG-B'],);
      expect(r.subjects.first.instructor, 'ING. DOCENTE A');
      expect(r.blocks.map((b) => b.weekday), [1, 6]);
      expect(r.blocks.first.startMinute, 7 * 60 + 15);
      expect(r.issues, isEmpty);
      expect(r.requiresReview, isFalse);
    });

    test('sigla con formato desconocido se avisa y sus bloques quedan sin materia', () {
      final r = UpsaPdfParser.parseText(
        subjectLines: ['A1B2C3D - Z', 'MATERIA RARA', '*** HORARIO ***'],
        gridLines: _block('A1B2C3D Z', 'X101', '08:00 - 09:30', 2),
      );

      expect(r.subjects, isEmpty);
      expect(r.requiresReview, isTrue);
      expect(_messages(r), contains(contains('Sigla con formato no reconocido')));
      expect(_messages(r), contains(contains('A1B2C3D-Z no tienen materia')));
      expect(_messages(r), contains(contains('No se encontró ninguna materia')));
      final noSubjects = r.issues.firstWhere(
        (i) => i.message.contains('No se encontró ninguna materia'),
      );
      expect(noSubjects.isError, isTrue);
      expect(noSubjects.location, 'tabla de materias');
    });

    test('bloque ilegible u horario inválido son errores; fuera de columnas es advertencia', () {
      final r = UpsaPdfParser.parseText(
        subjectLines: _subjectLines,
        gridLines: [
          // Falta el grupo en la línea de sigla: no se importa.
          ..._block('AA100', 'X101', '07:15 - 08:45', 1),
          // Inicio después del fin.
          ..._block('AA100 A', 'X101', '10:00 - 09:00', 2),
          // Más a la derecha que la columna del sábado.
          const PositionedLine('BB200PG B', 700),
          const PositionedLine('X202', 700),
          const PositionedLine('18:40 - 20:10', 700),
        ],
      );

      expect(r.blocks.length, 2, reason: 'el bloque ilegible no se importa');
      final errors = r.issues.where((i) => i.isError).map((i) => i.message);
      final warnings = r.issues.where((i) => !i.isError).map((i) => i.message);
      expect(errors, contains(contains('sin sigla y grupo legibles')));
      expect(errors, contains(contains('AA100-A 10:00 - 09:00 tiene un horario inválido')));
      expect(warnings, contains(contains('fuera de las columnas')));
      expect(r.blocks.last.weekday, 6);
    });

    test('materia sin nombre es error y no se importa; un PDF sin horario avisa', () {
      final r = UpsaPdfParser.parseText(
        subjectLines: ['AA100 - A', '*** HORARIO ***'],
        gridLines: const [PositionedLine('Lunes a viernes, de 09:00 a 12:00', 60)],
      );

      expect(r.subjects, isEmpty);
      expect(r.blocks, isEmpty, reason: 'un texto con horas no es un bloque');
      expect(_messages(r), contains(contains('AA100-A no tiene nombre')));
      expect(_messages(r), contains(contains('No se encontró ningún bloque horario')));
    });

    test('archivo vacío o que no es PDF lanza un error de formato claro', () {
      expect(
        () => UpsaPdfParser.parsePdfBytes(Uint8List(0)),
        throwsA(isA<UpsaPdfFormatException>()
            .having((e) => e.message, 'message', contains('vacío')),),
      );
      expect(
        () => UpsaPdfParser.parsePdfBytes(
          Uint8List.fromList('esto no es un pdf'.codeUnits),
        ),
        throwsA(isA<UpsaPdfFormatException>()),
      );
    });
  });
}
