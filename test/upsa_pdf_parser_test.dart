import 'package:dabe_student_planner/features/schedule/upsa_pdf_parser.dart';
import 'package:flutter_test/flutter_test.dart';

// Siglas sintéticas con el formato de la tabla de materias UPSA.
void main() {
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
}
