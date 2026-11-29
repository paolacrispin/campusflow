import 'dart:async';

import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/domain/repositories/study_preferences_repository.dart';
import 'package:dabe_student_planner/features/study_preferences/study_preferences_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestRepository extends InMemoryStudyPreferencesRepository {
  _TestRepository([super.preferences]);
  int saves = 0;
  bool failLoad = false;
  bool failSave = false;
  Completer<StudyPreferences>? pendingSave;
  Completer<StudyPreferences?>? pendingLoad;

  @override
  Future<StudyPreferences?> getStudyPreferences() async {
    if (failLoad) throw const StudyPreferencesFailure();
    if (pendingLoad != null) return pendingLoad!.future;
    return super.getStudyPreferences();
  }

  @override
  Future<StudyPreferences> saveStudyPreferences(StudyPreferences value) async {
    saves++;
    if (failSave) throw const StudyPreferencesFailure();
    if (pendingSave != null) return pendingSave!.future;
    return super.saveStudyPreferences(value);
  }
}

Future<void> _open(
  WidgetTester tester,
  StudyPreferencesRepository repository, {
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(home: StudyPreferencesScreen(repository: repository)),
  );
  await tester.pumpAndSettle();
}

Future<void> _fill(
  WidgetTester tester, {
  String start = '08:00',
  String end = '22:00',
  String minimum = '20',
  String buffer = '5',
}) async {
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), start);
  await tester.enterText(fields.at(1), end);
  await tester.enterText(fields.at(2), minimum);
  await tester.enterText(fields.at(3), buffer);
  await tester.ensureVisible(find.text('Guardar preferencias'));
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.text('Guardar preferencias'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sin preferencias requiere entrada explícita y no guarda solo',
      (tester) async {
    final repository = _TestRepository();
    await _open(tester, repository);
    expect(find.textContaining('Configuración pendiente'), findsOneWidget);
    expect(repository.saves, 0);
    for (var i = 0; i < 4; i++) {
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(i))
            .controller!
            .text,
        isEmpty,
      );
    }
    await _fill(tester);
    expect(repository.saves, 0);
    await _save(tester);
    expect(repository.saves, 1);
    expect(find.text('Preferencias guardadas.'), findsOneWidget);
  });

  testWidgets('carga y modifica preferencias existentes', (tester) async {
    final repository = _TestRepository(
      const StudyPreferences(
        startMinute: 540,
        endMinute: 1380,
        minSessionMinutes: 35,
        bufferMinutes: 0,
      ),
    );
    await _open(tester, repository);
    final fields = find.byType(TextFormField);
    expect(
      tester.widget<TextFormField>(fields.at(0)).controller!.text,
      '09:00',
    );
    expect(
      tester.widget<TextFormField>(fields.at(1)).controller!.text,
      '23:00',
    );
    expect(tester.widget<TextFormField>(fields.at(2)).controller!.text, '35');
    expect(tester.widget<TextFormField>(fields.at(3)).controller!.text, '0');
    expect(repository.saves, 0);
    await _fill(tester, start: '10:00', end: '24:00', buffer: '0');
    await _save(tester);
    final saved = await repository.getStudyPreferences();
    expect(saved!.startMinute, 600);
    expect(saved.endMinute, 1440);
    expect(saved.bufferMinutes, 0);
  });

  testWidgets('valida horarios y minutos sin añadir límites', (tester) async {
    final repository = _TestRepository();
    await _open(tester, repository);
    for (final invalid in [
      (start: '24:00', end: '24:00', minimum: '20', buffer: '0'),
      (start: '10:00', end: '10:00', minimum: '20', buffer: '0'),
      (start: '11:00', end: '10:00', minimum: '20', buffer: '0'),
      (start: '08:00', end: '25:00', minimum: '20', buffer: '0'),
      (start: '08:00', end: '22:00', minimum: '0', buffer: '0'),
      (start: '08:00', end: '22:00', minimum: '20', buffer: '-1'),
      (start: '', end: '22:00', minimum: '20', buffer: '0'),
      (start: '08:00', end: '', minimum: '20', buffer: '0'),
      (start: '08:00', end: '22:00', minimum: '', buffer: '0'),
      (start: '08:00', end: '22:00', minimum: '20', buffer: ''),
      (start: '08:00', end: '22:00', minimum: '32768', buffer: '0'),
      (start: '08:00', end: '22:00', minimum: '20', buffer: '32768'),
      (
        start: '08:00',
        end: '22:00',
        minimum: '999999999999999999999',
        buffer: '0'
      ),
    ]) {
      await _fill(
        tester,
        start: invalid.start,
        end: invalid.end,
        minimum: invalid.minimum,
        buffer: invalid.buffer,
      );
      await _save(tester);
      expect(repository.saves, 0);
    }
    await _fill(
      tester,
      start: '00:00',
      end: '24:00',
      minimum: '32767',
      buffer: '0',
    );
    await _save(tester);
    expect(repository.saves, 1);
    expect((await repository.getStudyPreferences())!.minSessionMinutes, 32767);
  });

  testWidgets('error de carga permite reintentar', (tester) async {
    final repository = _TestRepository()..failLoad = true;
    await _open(tester, repository);
    expect(find.textContaining('No se pudieron cargar'), findsOneWidget);
    repository.failLoad = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Configuración pendiente'), findsOneWidget);
  });

  testWidgets('acepta espacios alrededor de valores validados', (tester) async {
    final repository = _TestRepository();
    await _open(tester, repository);
    await _fill(
      tester,
      start: ' 08:00 ',
      end: ' 22:00 ',
      minimum: ' 20 ',
      buffer: ' 0 ',
    );
    await _save(tester);
    expect(repository.saves, 1);
    expect(find.text('Preferencias guardadas.'), findsOneWidget);
  });

  testWidgets('error de guardado permite reintentar sin mostrar detalles',
      (tester) async {
    final repository = _TestRepository()..failSave = true;
    await _open(tester, repository);
    await _fill(tester);
    await _save(tester);
    expect(find.textContaining('No se pudieron guardar'), findsOneWidget);
    expect(find.textContaining('Supabase'), findsNothing);
    repository.failSave = false;
    await _save(tester);
    expect(find.text('Preferencias guardadas.'), findsOneWidget);
    expect(repository.saves, 2);
  });

  testWidgets('impide guardados duplicados mientras espera', (tester) async {
    final repository = _TestRepository()
      ..pendingSave = Completer<StudyPreferences>();
    await _open(tester, repository);
    await _fill(tester);
    await tester.tap(find.text('Guardar preferencias'));
    await tester.pump();
    expect(find.text('Guardando…'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField).first).enabled,
      isFalse,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
      isNull,
    );
    expect(repository.saves, 1);
    repository.pendingSave!.complete(const StudyPreferences());
    await tester.pumpAndSettle();
    expect(repository.saves, 1);
  });

  testWidgets('salir durante carga o guardado no produce excepciones',
      (tester) async {
    final load = _TestRepository()
      ..pendingLoad = Completer<StudyPreferences?>();
    await tester.pumpWidget(
      MaterialApp(home: StudyPreferencesScreen(repository: load)),
    );
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    load.pendingLoad!.complete(null);
    await tester.pump();
    expect(tester.takeException(), isNull);

    final save = _TestRepository()..pendingSave = Completer<StudyPreferences>();
    await _open(tester, save);
    await _fill(tester);
    await tester.tap(find.text('Guardar preferencias'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    save.pendingSave!.complete(const StudyPreferences());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('viewport móvil muestra formulario sin overflow', (tester) async {
    await _open(tester, _TestRepository(), size: const Size(320, 640));
    expect(find.text('Preferencias de estudio'), findsOneWidget);
    expect(find.text('Guardar preferencias'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
