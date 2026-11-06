import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import '../lib/features/schedule/upsa_pdf_parser.dart';

void main() {
  test('Verificar extraccion completa del horario UPSA', () {
    final file = File('fixtures/horario_test.pdf');
    expect(file.existsSync(), isTrue);

    final bytes = file.readAsBytesSync();
    final result = UpsaPdfParser.parsePdfBytes(bytes);

    print('\n=== MATERIAS DETECTADAS: ${result.subjects.length} ===');
    for (final s in result.subjects) {
      print('• [${s.courseCode}-${s.groupCode}] ${s.name} (${s.instructor})');
    }

    print('\n=== BLOQUES HORARIOS: ${result.blocks.length} ===');
    const dayNames = [
      '',
      'Lunes',
      'Martes',
      'Miercoles',
      'Jueves',
      'Viernes',
      'Sabado',
    ];
    for (final b in result.blocks) {
      final start =
          '${(b.startMinute ~/ 60).toString().padLeft(2, '0')}:${(b.startMinute % 60).toString().padLeft(2, '0')}';
      final end =
          '${(b.endMinute ~/ 60).toString().padLeft(2, '0')}:${(b.endMinute % 60).toString().padLeft(2, '0')}';
      print(
        '• ${dayNames[b.weekday]}: ${b.courseCode} ${b.groupCode} en ${b.room} ($start - $end)',
      );
    }

    expect(result.subjects.isNotEmpty, isTrue);
    expect(result.blocks.isNotEmpty, isTrue);
  });
}