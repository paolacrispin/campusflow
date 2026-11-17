import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/features/schedule/import_review_controller.dart';
import '../lib/features/schedule/import_review_page.dart';
import '../lib/features/schedule/upsa_pdf_parser.dart';

// HU-03 · Prueba integrada con el parser real (#3).
// El PDF real NO se sube a Git: si no está en tu máquina, el test se salta.
const _pdfPath = 'fixtures/horario_test.pdf';
final _skip = File(_pdfPath).existsSync() ? false : 'PDF local no disponible';

void main() {
  testWidgets('el PDF de referencia llega a la vista de revisión', (t) async {
    final result = UpsaPdfParser.parsePdfBytes(File(_pdfPath).readAsBytesSync());
    final c = ImportReviewController.fromParserResult(result);

    expect(c.subjects.length, result.subjects.length);
    expect(c.blocks.length, result.blocks.length);
    // El PDF de referencia tiene 14 bloques: SI220-B ocupa dos periodos
    // seguidos el lunes (18:40-20:10 y 20:15-21:45).
    expect(c.blocks.length, 14);

    t.view.physicalSize = const Size(1400, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: ImportReviewPage(controller: c, onConfirm: (_) {}),
    ),);

    expect(find.text('Revisar horario importado'), findsOneWidget);
    expect(t.takeException(), isNull);
  }, skip: _skip != false,);
}