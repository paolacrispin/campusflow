import 'dart:async';

import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/design_system/campus_form_editor.dart';
import 'package:dabe_student_planner/design_system/campus_theme.dart';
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
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: CampusTheme.light,
      home: StudyPreferencesScreen(repository: repository),
    ),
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
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Guardar preferencias'));
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) =>
    _tap(tester, find.byKey(const ValueKey('save-study-preferences')));

String _fieldText(WidgetTester tester, String key) =>
    tester.widget<TextFormField>(find.byKey(ValueKey(key))).controller!.text;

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
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('save-study-preferences')),
          )
          .onPressed,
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
  testWidgets('el borrador conserva horas y minutos al cambiar de tamaño',
      (tester) async {
    final repository = _TestRepository()..failSave = true;
    await _open(tester, repository);
    await _fill(
      tester,
      start: '09:15',
      end: '23:00',
      minimum: '30',
      buffer: '12',
    );
    await _save(tester);
    expect(find.textContaining('No se pudieron guardar'), findsOneWidget);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(_fieldText(tester, 'study-start'), '09:15');
    expect(_fieldText(tester, 'study-end'), '23:00');
    expect(_fieldText(tester, 'study-minimum'), '30');
    expect(_fieldText(tester, 'study-buffer'), '12');
    expect(repository.saves, 1);

    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    repository.failSave = false;
    await _save(tester);
    expect((await repository.getStudyPreferences())!.bufferMinutes, 12);
    expect(find.text('Preferencias guardadas.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el selector compacto aplica 24:00 solo al fin del borrador',
      (tester) async {
    final repository = _TestRepository();
    await _open(tester, repository, size: const Size(320, 720), scale: 2);
    final input = find.byKey(const ValueKey('study-time-picker-input'));
    final apply = find.byKey(const ValueKey('apply-study-time'));

    await _tap(tester, find.byTooltip('Elegir Hora de inicio'));
    await tester.enterText(input, '24:00');
    await _tap(tester, apply);
    expect(find.textContaining('Escribe una hora válida'), findsWidgets);
    await _tap(tester, find.text('Cancelar'));
    expect(_fieldText(tester, 'study-start'), '');

    await _tap(tester, find.byTooltip('Elegir Hora de fin'));
    await tester.enterText(input, '24:00');
    await _tap(tester, apply);
    expect(_fieldText(tester, 'study-end'), '24:00');
    expect(repository.saves, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('texto al 200 % y teclado virtual mantienen Guardar accesible',
      (tester) async {
    final repository = _TestRepository(const StudyPreferences());
    await _open(tester, repository, size: const Size(320, 720), scale: 2);
    addTearDown(tester.view.resetViewInsets);
    final start = find.byKey(const ValueKey('study-start'));
    final end = find.byKey(const ValueKey('study-end'));
    final startGroup =
        find.ancestor(of: start, matching: find.byType(CampusFormField));
    final endGroup =
        find.ancestor(of: end, matching: find.byType(CampusFormField));
    expect(
      tester.getTopLeft(endGroup).dy - tester.getBottomLeft(startGroup).dy,
      closeTo(16, 0.1),
    );
    final label = find.text('Hora de inicio');
    expect(
      tester.getTopLeft(start).dy,
      greaterThan(tester.getBottomLeft(label).dy),
    );

    final buffer = find.byKey(const ValueKey('study-buffer'));
    await tester.ensureVisible(buffer);
    await tester.enterText(buffer, '8');
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    final save = find.byKey(const ValueKey('save-study-preferences'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    expect(save.hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(save).dy, lessThanOrEqualTo(420));
    expect(repository.saves, 0);
    await _save(tester);
    expect((await repository.getStudyPreferences())!.bufferMinutes, 8);
    expect(tester.takeException(), isNull);
  });

  for (final (width, height) in [
    (320.0, 720.0),
    (360.0, 740.0),
    (390.0, 844.0),
    (430.0, 932.0),
    (768.0, 1024.0),
    (1024.0, 768.0),
    (1440.0, 900.0),
    (844.0, 390.0),
  ]) {
    testWidgets('preferencias a ${width}×$height mantiene acceso al formulario',
        (tester) async {
      await _open(
        tester,
        _TestRepository(const StudyPreferences()),
        size: Size(width, height),
      );
      expect(find.text('Horario disponible para estudiar'), findsOneWidget);
      expect(find.text('Margen entre actividades'), findsOneWidget);
      expect(find.text('Duración mínima de las sesiones'), findsOneWidget);
      final save = find.byKey(const ValueKey('save-study-preferences'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(save.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
