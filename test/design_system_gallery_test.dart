import 'package:dabe_student_planner/design_system/campus_theme.dart';
import 'package:dabe_student_planner/design_system/campus_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/design_system_gallery.dart';

double _contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

void main() {
  test('uses Material 3 and the branded typography, with AA text pairs', () {
    final theme = CampusTheme.light;
    final scheme = theme.colorScheme;
    expect(theme.useMaterial3, isTrue);
    expect(theme.textTheme.headlineLarge!.fontFamily, CampusTheme.headingFont);
    expect(theme.textTheme.bodyMedium!.fontFamily, CampusTheme.interfaceFont);
    expect(theme.scaffoldBackgroundColor, CampusColors.canvas);

    for (final (foreground, background) in [
      (scheme.onPrimary, scheme.primary),
      (scheme.onSecondary, scheme.secondary),
      (scheme.onSurface, scheme.surface),
      (CampusColors.lime, CampusColors.green),
      (CampusColors.forest, CampusColors.lime),
      (CampusColors.secondaryText, CampusColors.canvas),
      for (final tone in CampusTone.values) (tone.foreground, tone.background),
    ]) {
      expect(_contrast(foreground, background), greaterThanOrEqualTo(4.5));
    }
  });

  test('breakpoints include exact tablet and desktop thresholds', () {
    expect(CampusBreakpoints.ofWidth(599), CampusLayout.mobile);
    expect(CampusBreakpoints.ofWidth(600), CampusLayout.tablet);
    expect(CampusBreakpoints.ofWidth(1023), CampusLayout.tablet);
    expect(CampusBreakpoints.ofWidth(1024), CampusLayout.desktop);
  });

  for (final (width, height, scale) in [
    (320.0, 750.0, 2.0),
    (360.0, 780.0, 1.0),
    (390.0, 844.0, 1.0),
    (430.0, 900.0, 1.0),
    (768.0, 900.0, 1.0),
    (1024.0, 760.0, 1.0),
    (1440.0, 960.0, 1.0),
    (844.0, 390.0, 2.0),
  ]) {
    testWidgets('gallery fits $width × $height with text scale $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, height);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(const CampusGalleryApp());
      expect(find.text('Paleta cromática'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Explorar componentes'));
      expect(find.text('Botones y campos'), findsOneWidget);
      final button = find.widgetWithText(FilledButton, 'Guardar ejemplo');
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Navegación y agenda'));
      expect(
        (width >= 1024)
            ? find.byType(NavigationRail)
            : find.byType(NavigationBar),
        findsOneWidget,
      );
      await _tap(tester, find.text('Horario semanal'));
      expect(find.byKey(const ValueKey('gallery-week-scroll')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('validates the demo form and previews recovery and calendar', (
    tester,
  ) async {
    await tester.pumpWidget(const CampusGalleryApp());
    await _tap(tester, find.text('Componentes'));
    await _tap(tester, find.text('Guardar ejemplo'));
    expect(find.text('Escribe un nombre para la actividad.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('gallery-title-field')),
      'Repasar apuntes',
    );
    await tester.enterText(
      find.byKey(const ValueKey('gallery-date-field')),
      '04/12/2026',
    );
    await tester.enterText(
      find.byKey(const ValueKey('gallery-time-field')),
      '09:30',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Ejemplo guardado'), findsOneWidget);

    await _tap(tester, find.text('Estados'));
    await _tap(tester, find.text('Recuperable'));
    expect(find.text('No se pudo confirmar el guardado'), findsOneWidget);
    await _tap(tester, find.text('Reintentar'));
    expect(find.text('Cargando tareas'), findsOneWidget);
    await _tap(tester, find.text('Ver confirmación'));
    expect(find.text('Cambios guardados'), findsOneWidget);

    await _tap(tester, find.text('Navegación y agenda'));
    await _tap(tester, find.text('Tareas'));
    expect(find.text('Destino seleccionado: Tareas'), findsOneWidget);
    await _tap(tester, find.text('Sáb 5'));
    expect(find.text('Sin actividades ese día.'), findsOneWidget);
    await _tap(tester, find.text('Horario semanal'));
    await _tap(tester, find.text('Lunes 30'));
    expect(find.text('Matemáticas II'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
