// HU-03 · Vista previa SOLO para revisar a mano. No se usa en la app.
// No toca Supabase: confirmar solo muestra un resumen en pantalla.
//
// Ejecutar:  flutter run -d chrome -t tool/import_review_preview.dart
//
// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:typed_data';

import 'package:dabe_student_planner/features/schedule/import_review_controller.dart';
import 'package:dabe_student_planner/features/schedule/import_review_models.dart';
import 'package:dabe_student_planner/features/schedule/import_review_page.dart';
import 'package:dabe_student_planner/features/schedule/upsa_pdf_parser.dart';
import 'package:flutter/material.dart';

void main() => runApp(const MaterialApp(home: _PreviewHome()));

class _PreviewHome extends StatelessWidget {
  const _PreviewHome();

  void _open(BuildContext context, ImportReviewController c) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (ctx) => ImportReviewPage(
        controller: c,
        onConfirm: (r) {
          Navigator.of(ctx).pop();
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Confirmado (no se guardó nada): '
                '${r.subjects.length} materias, ${r.blocks.length} bloques.'),
          ),);
        },
      ),
    ),);
  }

  void _pickPdf(BuildContext context) {
    final input = html.FileUploadInputElement()..accept = '.pdf';
    input.click();
    input.onChange.listen((_) {
      final files = input.files;
      if (files == null || files.isEmpty) return;
      final reader = html.FileReader()..readAsArrayBuffer(files[0]);
      reader.onLoadEnd.listen((_) {
        try {
          final bytes = Uint8List.fromList(reader.result as List<int>);
          final result = UpsaPdfParser.parsePdfBytes(bytes);
          if (context.mounted) {
            _open(context, ImportReviewController.fromParserResult(result));
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Error al leer el PDF: $e')),
            );
          }
        }
      });
    });
  }

  ImportReviewController _example() => ImportReviewController(
        subjects: [
          EditableSubject(uid: 0, courseCode: 'AA100', groupCode: 'A', name: 'Materia Uno', instructor: 'Docente A'),
          EditableSubject(uid: 1, courseCode: 'BB200', groupCode: 'B', name: 'Materia Dos'),
        ],
        blocks: [
          EditableBlock(uid: 2, courseCode: 'AA100', groupCode: 'A', weekday: 1, startText: '08:00', endText: '09:30', room: 'X101'),
          EditableBlock(uid: 3, courseCode: 'AA100', groupCode: 'A', weekday: 3, startText: '08:00', endText: '09:30', room: 'X101'),
          EditableBlock(uid: 4, courseCode: 'BB200', groupCode: 'B', weekday: 1, startText: '09:00', endText: '10:30'),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Prueba HU-03 (sin Supabase)')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton.icon(
              onPressed: () => _pickPdf(context),
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('Cargar PDF de horario'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => _open(context, _example()),
              child: const Text('Abrir con datos de ejemplo'),
            ),
          ],
        ),
      ),
    );
  }
}
