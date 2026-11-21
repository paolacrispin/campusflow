import 'dart:async';
import 'dart:typed_data';

import 'package:dabe_student_planner/domain/models.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:dabe_student_planner/features/schedule/pdf_selection.dart';
import 'package:dabe_student_planner/features/schedule/schedule_screen.dart';
import 'package:dabe_student_planner/features/schedule/upsa_pdf_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _bytes = Uint8List.fromList('%PDF-synthetic'.codeUnits);

class _Repo implements ScheduleRepository {
  int writes = 0;
  DateTime? from;
  DateTime? until;
  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {
    writes++;
    from = validFrom;
    until = validUntil;
  }

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async => [];
}

PdfSelection _selection({
  String name = 'horario.pdf',
  int? size,
  Future<Uint8List> Function()? read,
}) =>
    PdfSelection(
      name: name,
      size: size ?? _bytes.length,
      readBytes: read ?? () async => _bytes,
    );

UpsaScheduleResult _draft({List<ImportIssue> issues = const []}) =>
    UpsaScheduleResult(
      subjects: [
        ParsedSubject(
          courseCode: 'AA100',
          groupCode: 'A',
          name: 'Materia sintética',
        ),
      ],
      blocks: [
        ParsedBlock(
          courseCode: 'AA100',
          groupCode: 'A',
          weekday: 1,
          startMinute: 480,
          endMinute: 570,
          room: 'X101',
        ),
      ],
      issues: issues,
    );

Future<void> _mount(
  WidgetTester t,
  _Repo repo, {
  required PickPdf picker,
  ParsePdf? parser,
  Size size = const Size(800, 700),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ScheduleScreen(
          repository: repo,
          pickPdf: picker,
          parsePdf: parser ?? (_) async => _draft(),
          loadSavedBlocks: () async => [],
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('inicio sin archivo y cancelación del selector conservan estado',
      (t) async {
    final repo = _Repo();
    await _mount(t, repo, picker: () async => null);
    expect(find.textContaining('Sin archivo seleccionado'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('pick-pdf')));
    await t.pumpAndSettle();
    expect(find.textContaining('Sin archivo seleccionado'), findsOneWidget);
    expect(repo.writes, 0);
  });

  testWidgets(
      'PDF válido muestra cantidades, abre revisión editable y cancelar no guarda',
      (t) async {
    final repo = _Repo();
    await _mount(t, repo, picker: () async => _selection());
    await t.tap(find.byKey(const ValueKey('pick-pdf')));
    await t.pumpAndSettle();
    expect(find.textContaining('1 materias y 1 bloques'), findsOneWidget);
    expect(repo.writes, 0);
    await t.tap(find.byKey(const ValueKey('review-pdf')));
    await t.pumpAndSettle();
    expect(find.text('Revisar horario importado'), findsOneWidget);
    expect(find.byKey(const ValueKey('subject-name-0')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('cancel-button')));
    await t.pumpAndSettle();
    expect(repo.writes, 0);
    expect(find.textContaining('Sin archivo seleccionado'), findsOneWidget);
  });

  testWidgets('cancelar una segunda selección conserva el borrador', (t) async {
    final repo = _Repo();
    var calls = 0;
    await _mount(t, repo, picker: () async {
      calls++;
      return calls == 1 ? _selection() : null;
    },);
    await t.tap(find.byKey(const ValueKey('pick-pdf')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pick-pdf')));
    await t.pumpAndSettle();
    expect(find.textContaining('1 materias y 1 bloques'), findsOneWidget);
    expect(repo.writes, 0);
  });

  testWidgets(
      'archivo incompatible, vacío y bytes no PDF se rechazan sin parsear',
      (t) async {
    final repo = _Repo();
    var calls = 0;
    final selections = [
      _selection(name: 'imagen.png'),
      _selection(size: 0),
      _selection(read: () async => Uint8List.fromList([1, 2, 3])),
    ];
    await _mount(
      t,
      repo,
      picker: () async => selections.removeAt(0),
      parser: (_) async {
        calls++;
        return _draft();
      },
    );
    for (final expected in [
      'Selecciona un archivo PDF',
      'archivo está vacío',
      'no es un PDF',
    ]) {
      await t.tap(find.byKey(const ValueKey('pick-pdf')));
      await t.pumpAndSettle();
      expect(find.textContaining(expected), findsOneWidget);
    }
    expect(calls, 0);
    expect(repo.writes, 0);
  });

  testWidgets('error de lectura permite reintentar sin mostrar excepción',
      (t) async {
    final repo = _Repo();
    await _mount(
      t,
      repo,
      picker: () async => _selection(
        read: () async => throw StateError('private path'),
      ),
    );
    await t.tap(find.byKey(const ValueKey('pick-pdf')));
    await t.pumpAndSettle();
    expect(find.textContaining('No se pudo leer'), findsOneWidget);
    expect(find.textContaining('private path'), findsNothing);
    expect(find.text('Reintentar o elegir otro archivo'), findsOneWidget);
    expect(repo.writes, 0);
  });

  testWidgets('error de formato y error inesperado del parser son seguros',
      (t) async {
    final repo = _Repo();
    var calls = 0;
    await _mount(
      t,
      repo,
      picker: () async => _selection(),
      parser: (_) async {
        calls++;
        if (calls == 1) throw const UpsaPdfFormatException('private data');
        throw StateError('private data');
      },
    );
    await t.tap(find.byKey(const ValueKey('pick-pdf')));
    await t.pumpAndSettle();
    expect(
      find.textContaining('dañado o tiene un formato incompatible'),
      findsOneWidget,
    );
    await t.tap(find.byKey(const ValueKey('pick-pdf')));
    await t.pumpAndSettle();
    expect(find.textContaining('No se pudo procesar'), findsOneWidget);
    expect(find.textContaining('private data'), findsNothing);
    expect(repo.writes, 0);
  });

  testWidgets('muestra advertencias y errores del parser', (t) async {
    final repo = _Repo();
    await _mount(
      t,
      repo,
      picker: () async => _selection(),
      parser: (_) async => _draft(
        issues: const [
          ImportIssue(ImportIssueSeverity.warning, 'Revisa el día'),
          ImportIssue(ImportIssueSeverity.error, 'Bloque ilegible'),
        ],
      ),
    );
    await t.tap(find.byKey(const ValueKey('pick-pdf')));
    await t.pumpAndSettle();
    expect(find.text('Revisa el día'), findsOneWidget);
    expect(find.text('Bloque ilegible'), findsOneWidget);
    expect(repo.writes, 0);
  });

  testWidgets('no duplica acciones mientras lee y no guarda antes de fechas',
      (t) async {
    final repo = _Repo();
    final reading = Completer<Uint8List>();
    var picks = 0;
    await _mount(
      t,
      repo,
      picker: () async {
        picks++;
        return _selection(read: () => reading.future);
      },
    );
    await t.tap(find.byKey(const ValueKey('pick-pdf')));
    await t.pump();
    expect(find.text('Archivo seleccionado.'), findsOneWidget);
    expect(find.textContaining('Leyendo y procesando'), findsOneWidget);
    expect(
      t.widget<FilledButton>(find.byKey(const ValueKey('pick-pdf'))).onPressed,
      isNull,
    );
    expect(picks, 1);
    reading.complete(_bytes);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('review-pdf')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('confirm-button')));
    await t.pumpAndSettle();
    await t.tap(find.text('Sí, importar'));
    await t.pumpAndSettle();
    expect(repo.writes, 0);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(repo.writes, 0);
  });

  testWidgets('pantalla móvil no desborda', (t) async {
    final repo = _Repo();
    await _mount(
      t,
      repo,
      size: const Size(320, 640),
      picker: () async => _selection(),
    );
    await t.tap(find.byKey(const ValueKey('pick-pdf')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byKey(const ValueKey('review-pdf')), findsOneWidget);
  });

  testWidgets('solo guarda tras confirmar revisión y elegir ambas fechas',
      (t) async {
    final repo = _Repo();
    await _mount(t, repo, picker: () async => _selection());
    await t.tap(find.byKey(const ValueKey('pick-pdf')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('review-pdf')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('confirm-button')));
    await t.pumpAndSettle();
    expect(repo.writes, 0);
    await t.tap(find.text('Sí, importar'));
    await t.pumpAndSettle();
    expect(repo.writes, 0);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(repo.writes, 0);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(repo.writes, 1);
    expect(repo.from, isNotNull);
    expect(repo.until, isNotNull);
    expect(find.text('Horario importado correctamente.'), findsOneWidget);
  });
}
