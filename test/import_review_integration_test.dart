import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/features/schedule/import_review_controller.dart';
import '../lib/features/schedule/import_review_page.dart';
import '../lib/features/schedule/upsa_pdf_parser.dart';

// HU-03 · Prueba integrada con el parser real (#3).
// Usa el PDF local de pruebas (7 materias, 14 bloques), que NO es el PDF de
// referencia del issue #3 (8 materias, 13 bloques; ver
// upsa_reference_pdf_test.dart).
// El PDF real NO se sube a Git: si no está en tu máquina, el test se salta.
const _pdfPath = 'fixtures/horario_test.pdf';
final _skip = File(_pdfPath).existsSync() && File(_pdfPath).lengthSync() > 0
    ? false
    : 'PDF local no disponible';

void main() {
  testWidgets('el PDF de referencia llega a la vista de revisión', (t) async {
    final result = UpsaPdfParser.parsePdfBytes(File(_pdfPath).readAsBytesSync());
    final c = ImportReviewController.fromParserResult(result);

    expect(c.subjects.length, result.subjects.length);
    expect(c.blocks.length, result.blocks.length);
    // Este PDF tiene 14 bloques: un grupo ocupa dos periodos seguidos el
    // mismo día, y cada periodo es un bloque.
    expect(c.blocks.length, 14);
    expect(c.orphanBlocks, isEmpty);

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