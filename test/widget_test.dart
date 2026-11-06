import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dabe_student_planner/main.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';

class FakeAuth implements AuthRepository {
  final changes = StreamController<AuthUser?>.broadcast();
  AuthUser? user;
  int calls = 0;
  bool confirmation = true;
  AuthFailure? failure;
  FakeAuth([this.user]);
  @override
  AuthUser? get currentUser => user;
  @override
  Stream<AuthUser?> get userChanges => changes.stream;
  @override
  Future<void> signIn(String email, String password) async {
    calls++;
    if (failure != null) throw failure!;
    user = const AuthUser('user-a');
    changes.add(user);
  }

  @override
  Future<bool> signUp(String email, String password) async {
    calls++;
    if (failure != null) throw failure!;
    if (!confirmation) {
      user = const AuthUser('user-a');
      changes.add(user);
    }
    return confirmation;
  }

  @override
  Future<void> signOut() async {
    user = null;
    changes.add(null);
  }
}

void main() {
  Future<void> mount(WidgetTester tester, FakeAuth auth) async {
    addTearDown(auth.changes.close);
    await tester.pumpWidget(StudentPlannerApp(repository: auth));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'student@example.test',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'synthetic-password',
    );
  }

  testWidgets('sin sesión no muestra agenda y valida el formulario',
      (tester) async {
    final auth = FakeAuth();
    await mount(tester, auth);
    expect(find.text('Inicia sesión'), findsOneWidget);
    expect(find.text('DABE · Student Planner'), findsNothing);
    await tester.tap(find.text('Ingresar'));
    await tester.pump();
    expect(find.text('Ingresa un correo válido.'), findsOneWidget);
    expect(auth.calls, 0);
  });
  testWidgets('login, logout y cambio de usuario retiran el contenido privado',
      (tester) async {
    final auth = FakeAuth();
    await mount(tester, auth);
    await fill(tester);
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
    expect(find.text('DABE · Student Planner'), findsOneWidget);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Inicia sesión'), findsOneWidget);
    auth.changes.add(const AuthUser('user-b'));
    await tester.pumpAndSettle();
    expect(find.text('DABE · Student Planner'), findsOneWidget);
    auth.changes.add(null);
    await tester.pumpAndSettle();
    expect(find.text('DABE · Student Planner'), findsNothing);
  });
  testWidgets(
      'sesión restaurada permite entrar y error de refresh cierra la vista',
      (tester) async {
    final auth = FakeAuth(const AuthUser('restored'));
    await mount(tester, auth);
    expect(find.text('DABE · Student Planner'), findsOneWidget);
    auth.user = null;
    auth.changes.addError(Exception('synthetic'));
    await tester.pumpAndSettle();
    expect(find.text('Inicia sesión'), findsOneWidget);
  });
  testWidgets('error de enlace de confirmación no oculta una sesión válida',
      (tester) async {
    final auth = FakeAuth(const AuthUser('restored'));
    await mount(tester, auth);
    expect(find.text('DABE · Student Planner'), findsOneWidget);
    auth.changes.addError(Exception('synthetic consumed callback'));
    await tester.pumpAndSettle();
    expect(find.text('DABE · Student Planner'), findsOneWidget);
    expect(find.text('Inicia sesión'), findsNothing);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Inicia sesión'), findsOneWidget);
  });
  testWidgets('registro solicita confirmación sin abrir agenda',
      (tester) async {
    final auth = FakeAuth();
    await mount(tester, auth);
    await tester.tap(find.text('Crear una cuenta'));
    await tester.pumpAndSettle();
    await fill(tester);
    await tester.tap(find.text('Crear cuenta'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Revisa tu correo para confirmar tu cuenta y luego inicia sesión.',
      ),
      findsOneWidget,
    );
    expect(find.text('DABE · Student Planner'), findsNothing);
    expect(auth.calls, 1);
  });
  testWidgets('registro con sesión activa entra sin confirmar', (tester) async {
    final auth = FakeAuth()..confirmation = false;
    await mount(tester, auth);
    await tester.tap(find.text('Crear una cuenta'));
    await tester.pumpAndSettle();
    await fill(tester);
    await tester.tap(find.text('Crear cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('DABE · Student Planner'), findsOneWidget);
  });
  testWidgets('muestra error seguro de autenticación', (tester) async {
    final auth = FakeAuth()
      ..failure = const AuthFailure('Correo o contraseña incorrectos.');
    await mount(tester, auth);
    await fill(tester);
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
    expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
    expect(find.text('DABE · Student Planner'), findsNothing);
  });
}
