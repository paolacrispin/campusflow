import 'dart:async';

import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/design_system/campus_brand.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test.dart' show FakeAuth;

const _draft = ValueKey('draft-in-weekly-view');
const _destinations = ['Hoy', 'Tareas', 'Agenda', 'Materias'];

class _DelayedSignIn extends FakeAuth {
  final completion = Completer<void>();

  @override
  Future<void> signIn(String email, String password) async {
    calls++;
    await completion.future;
    user = const AuthUser('user-a');
    changes.add(user);
  }
}

class _DelayedSignOut extends FakeAuth {
  _DelayedSignOut() : super(const AuthUser('user-a'));

  final completion = Completer<void>();

  @override
  Future<void> signOut() => completion.future;
}

Future<void> _mount(WidgetTester tester, FakeAuth auth) async {
  addTearDown(auth.changes.close);
  await tester.pumpWidget(
    StudentPlannerApp(
      repository: auth,
      agendaBuilder: (_) =>
          const Center(child: Text('Disponibilidad de prueba')),
      scheduleBuilder: (_) => const Center(
        child: TextField(key: _draft),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder control) async {
  await tester.ensureVisible(control);
  await tester.pump();
  await tester.tap(control);
  await tester.pumpAndSettle();
}

Finder _nav(String label) => find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is NavigationBar || widget is NavigationRail,
      ),
      matching: find.text(label),
    );

void _viewport(WidgetTester tester, Size size, {double scale = 1}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  for (final (size, scale) in [
    (const Size(320, 760), 2.0),
    (const Size(360, 740), 1.0),
    (const Size(390, 844), 1.0),
    (const Size(430, 900), 1.0),
    (const Size(768, 900), 1.0),
    (const Size(1024, 760), 1.0),
    (const Size(1440, 960), 1.0),
    (const Size(844, 390), 2.0),
  ]) {
    testWidgets(
        'autenticación y navegación ajustan a ${size.width} × ${size.height} con escala $scale',
        (tester) async {
      _viewport(tester, size, scale: scale);
      final auth = FakeAuth();
      await _mount(tester, auth);
      expect(find.byType(CampusLogo), findsOneWidget);
      expect(find.text('Tu vida universitaria, a tu ritmo.'), findsOneWidget);
      await _tap(tester, find.text('Crear una cuenta'));
      expect(find.text('Crea tu cuenta'), findsOneWidget);
      expect(tester.takeException(), isNull);

      auth.user = const AuthUser('user-a');
      auth.changes.add(auth.user);
      await tester.pumpAndSettle();
      final desktop = size.width >= 1024;
      if (desktop) {
        final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
        expect(
          rail.destinations.map((item) => (item.label as Text).data),
          _destinations,
        );
        expect(find.byType(NavigationBar), findsNothing);
      } else {
        final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(
          bar.destinations
              .cast<NavigationDestination>()
              .map((item) => item.label),
          _destinations,
        );
      }

      await _tap(tester, _nav('Agenda'));
      expect(find.text('Disponibilidad de prueba'), findsOneWidget);
      await _tap(tester, find.text('Horario semanal'));
      expect(find.byKey(_draft), findsOneWidget);
      await _tap(tester, find.text('Mi día'));
      expect(find.text('Disponibilidad de prueba'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'conserva el borrador semanal y el destino al cambiar de ancho y volver',
      (tester) async {
    _viewport(tester, const Size(390, 844));
    await _mount(tester, FakeAuth(const AuthUser('user-a')));
    await _tap(tester, _nav('Agenda'));
    await _tap(tester, find.text('Horario semanal'));
    await tester.enterText(find.byKey(_draft), 'Borrador sintético');
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Borrador sintético'), findsOneWidget);
    await _tap(tester, _nav('Materias'));
    expect(find.text('Nueva materia'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Borrador sintético'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Disponibilidad de prueba'), findsOneWidget);
    expect(find.byKey(_draft), findsNothing);

    await _tap(tester, find.text('Horario semanal'));
    expect(find.text('Borrador sintético'), findsOneWidget);
    await _tap(tester, find.text('Perfil'));
    await _tap(tester, find.text('Preferencias de estudio'));
    expect(find.text('Guardar preferencias'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Tu cuenta'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Borrador sintético'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'el teclado envía en móvil y el estado de carga bloquea otra solicitud',
      (tester) async {
    _viewport(tester, const Size(320, 720), scale: 2);
    final auth = _DelayedSignIn();
    await _mount(tester, auth);
    tester.view.viewInsets = const FakeViewPadding(bottom: 310);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.ensureVisible(fields.first);
    await tester.enterText(fields.first, 'estudiante@example.test');
    await tester.ensureVisible(fields.last);
    await tester.enterText(fields.last, 'ejemplo-privado');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Espera…'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Espera…'))
          .onPressed,
      isNull,
    );
    expect(auth.calls, 1);
    expect(tester.takeException(), isNull);

    auth.completion.complete();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.byType(StarterHome), findsOneWidget);
    expect(find.text('Espera…'), findsNothing);
  });

  testWidgets('la respuesta tardía de cierre conserva la nueva sesión',
      (tester) async {
    final auth = _DelayedSignOut();
    await _mount(tester, auth);
    await _tap(tester, find.text('Perfil'));
    await _tap(tester, find.text('Cerrar sesión'));
    auth.user = const AuthUser('user-b');
    auth.changes.add(auth.user);
    await tester.pumpAndSettle();
    auth.completion.complete();
    await tester.pumpAndSettle();
    expect(
      tester.widget<StarterHome>(find.byType(StarterHome)).userId,
      'user-b',
    );
    expect(find.text('Inicia sesión'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
