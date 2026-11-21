import 'package:dabe_student_planner/features/schedule/import_review_controller.dart';
import 'package:dabe_student_planner/features/schedule/import_review_models.dart';
import 'package:dabe_student_planner/features/schedule/import_review_page.dart';
import 'package:dabe_student_planner/features/schedule/upsa_pdf_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// HU-03 · Vista previa editable del horario importado.
// Datos sintéticos: no se usa el PDF real ni datos personales.

ImportReviewController _controller({
  String name = 'Materia Uno',
  String instructor = 'Docente A',
  List<EditableBlock>? blocks,
}) {
  return ImportReviewController(
    subjects: [
      EditableSubject(
        uid: 0,
        courseCode: 'AA100',
        groupCode: 'A',
        name: name,
        instructor: instructor,
      ),
    ],
    blocks: blocks ??
        [
          EditableBlock(
            uid: 1,
            courseCode: 'AA100',
            groupCode: 'A',
            weekday: 1,
            startText: '08:00',
            endText: '09:30',
            room: 'X101',
          ),
        ],
  );
}

EditableBlock _block(int uid, {int weekday = 1, String start = '08:00', String end = '09:30'}) =>
    EditableBlock(
      uid: uid,
      courseCode: 'AA100',
      groupCode: 'A',
      weekday: weekday,
      startText: start,
      endText: end,
      room: 'X101',
    );

Future<void> _pump(
  WidgetTester t,
  ImportReviewController c, {
  ValueChanged<ImportReviewResult>? onConfirm,
  VoidCallback? onCancel,
}) async {
  t.view.physicalSize = const Size(1400, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: ImportReviewPage(
      controller: c,
      onConfirm: onConfirm ?? (_) {},
      onCancel: onCancel ?? () {},
    ),
  ),);
}

bool _confirmEnabled(WidgetTester t) =>
    t.widget<FilledButton>(find.byKey(const ValueKey('confirm-button'))).onPressed != null;

void main() {
  testWidgets('muestra materias y bloques con sus datos editables', (t) async {
    await _pump(t, _controller());

    expect(find.text('Revisar horario importado'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'AA100'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Materia Uno'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '08:00'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '09:30'), findsOneWidget);
    expect(find.text('Lunes'), findsOneWidget);
    expect(_confirmEnabled(t), isTrue);
  });

  testWidgets('materia sin nombre muestra error y bloquea confirmar', (t) async {
    final c = _controller();
    await _pump(t, c);

    await t.enterText(find.byKey(const ValueKey('subject-name-0')), '  ');
    await t.pump();

    expect(find.text('La materia AA100-A no tiene nombre.'), findsOneWidget);
    expect(c.hasErrors, isTrue);
    expect(_confirmEnabled(t), isFalse);
  });

  testWidgets('hora con formato inválido es error', (t) async {
    final c = _controller();
    await _pump(t, c);

    await t.enterText(find.byKey(const ValueKey('block-start-1')), '8h');
    await t.pump();

    expect(find.textContaining('tiene una hora inválida'), findsOneWidget);
    expect(_confirmEnabled(t), isFalse);
  });

  testWidgets('inicio mayor o igual que fin es error', (t) async {
    final c = _controller();
    await _pump(t, c);

    await t.enterText(find.byKey(const ValueKey('block-end-1')), '07:00');
    await t.pump();

    expect(find.textContaining('la hora de inicio debe ser menor'), findsOneWidget);
    expect(_confirmEnabled(t), isFalse);
  });

  testWidgets('bloque duplicado es error; cruce de horario es solo advertencia',
      (t) async {
    final dup = _controller(blocks: [_block(1), _block(2)]);
    expect(dup.validationIssues.where((i) => i.isError).map((i) => i.message),
        contains(contains('está duplicado')),);
    expect(dup.hasErrors, isTrue);

    final overlap = _controller(
      blocks: [_block(1), _block(2, start: '09:00', end: '10:00')],
    );
    expect(overlap.hasErrors, isFalse);
    expect(overlap.validationIssues.map((i) => i.message),
        contains(contains('se cruzan')),);

    await _pump(t, overlap);
    expect(find.textContaining('se cruzan'), findsOneWidget);
    expect(_confirmEnabled(t), isTrue);
  });

  testWidgets('cambiar código de materia arrastra sus bloques; quitarla los elimina',
      (t) async {
    final c = _controller(blocks: [_block(1), _block(2, weekday: 3)]);
    await _pump(t, c);

    await t.enterText(find.byKey(const ValueKey('subject-code-0')), 'BB200');
    await t.pump();

    expect(c.blocks.every((b) => b.courseCode == 'BB200'), isTrue);
    expect(c.orphanBlocks, isEmpty);
    expect(c.hasErrors, isFalse);

    await t.tap(find.byKey(const ValueKey('delete-subject-0')));
    await t.pump();

    expect(c.subjects, isEmpty);
    expect(c.blocks, isEmpty);
    expect(find.text('No hay materias para importar.'), findsOneWidget);
    expect(_confirmEnabled(t), isFalse);
  });

  testWidgets('bloques sin materia: "Crear materia" la crea y pide el nombre',
      (t) async {
    final c = _controller(blocks: [
      _block(1),
      EditableBlock(uid: 2, courseCode: 'CC300PG', groupCode: 'B', weekday: 2,
          startText: '18:40', endText: '20:10', room: 'X101',),
      EditableBlock(uid: 3, courseCode: 'CC300PG', groupCode: 'B', weekday: 4,
          startText: '18:40', endText: '20:10', room: 'X101',),
    ],);
    await _pump(t, c);

    expect(find.textContaining('no corresponde a ninguna materia'), findsNWidgets(2));
    expect(_confirmEnabled(t), isFalse);

    // Un solo botón aunque haya dos bloques del mismo grupo.
    final create = find.byKey(const ValueKey('create-subject-CC300PG-B'));
    expect(create, findsOneWidget);
    await t.tap(create);
    await t.pump();

    expect(c.orphanBlocks, isEmpty);
    expect(c.blocksOf(c.subjects.last).length, 2);
    expect(find.text('La materia CC300PG-B no tiene nombre.'), findsOneWidget);
    expect(_confirmEnabled(t), isFalse);

    final uid = c.subjects.last.uid;
    await t.enterText(find.byKey(ValueKey('subject-name-$uid')), 'Materia Tres');
    await t.pump();
    expect(c.hasErrors, isFalse);
    expect(_confirmEnabled(t), isTrue);
  });

  testWidgets('los avisos del lector de PDF se muestran en la revisión',
      (t) async {
    final parsed = UpsaPdfParser.parseText(
      subjectLines: const ['AA100 - A', 'MATERIA UNO', 'A1B2C3D - Z', 'X'],
      gridLines: const [
        PositionedLine('AA100 A', 60),
        PositionedLine('X101', 60),
        PositionedLine('08:00 - 09:30', 60),
      ],
    );
    final c = ImportReviewController.fromParserResult(parsed);
    await _pump(t, c);

    expect(find.text('Avisos del lector de PDF'), findsOneWidget);
    expect(find.textContaining('Sigla con formato no reconocido'), findsOneWidget);
    // Los avisos del parser se muestran pero no bloquean por sí solos.
    expect(_confirmEnabled(t), isTrue);
  });

  testWidgets('cancelar con cambios pide confirmación y no confirma nada',
      (t) async {
    var cancelled = 0;
    var confirmed = 0;
    final c = _controller();
    await _pump(t, c, onCancel: () => cancelled++, onConfirm: (_) => confirmed++);

    await t.enterText(find.byKey(const ValueKey('subject-name-0')), 'Otro nombre');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('cancel-button')));
    await t.pumpAndSettle();

    expect(find.text('¿Descartar cambios?'), findsOneWidget);
    await t.tap(find.text('Seguir revisando'));
    await t.pumpAndSettle();
    expect(cancelled, 0);

    await t.tap(find.byKey(const ValueKey('cancel-button')));
    await t.pumpAndSettle();
    await t.tap(find.text('Descartar'));
    await t.pumpAndSettle();

    expect(cancelled, 1);
    expect(confirmed, 0);
  });

  testWidgets('confirmar pide confirmación explícita y entrega el resultado limpio',
      (t) async {
    ImportReviewResult? result;
    final c = _controller(name: '  Materia Uno  ');
    await _pump(t, c, onConfirm: (r) => result = r);

    await t.tap(find.byKey(const ValueKey('confirm-button')));
    await t.pumpAndSettle();
    expect(find.text('¿Importar este horario?'), findsOneWidget);

    await t.tap(find.text('Revisar de nuevo'));
    await t.pumpAndSettle();
    expect(result, isNull);

    await t.tap(find.byKey(const ValueKey('confirm-button')));
    await t.pumpAndSettle();
    await t.tap(find.text('Sí, importar'));
    await t.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.subjects.single.name, 'Materia Uno');
    final b = result!.blocks.single;
    expect(b.weekday, 1);
    expect(b.startMinute, 8 * 60);
    expect(b.endMinute, 9 * 60 + 30);
    expect(b.room, 'X101');
  });
}
