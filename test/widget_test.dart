import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/design_system/campus_brand.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/domain/models/task_item.dart';
import 'package:dabe_student_planner/domain/models.dart' show StudyPreferences;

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
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        scheduleBuilder: (_) => const SizedBox.shrink(),
      ),
    );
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
    expect(find.byType(StarterHome), findsNothing);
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
    expect(find.byType(StarterHome), findsOneWidget);
    expect(find.byType(CampusLogo), findsOneWidget);
    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Inicia sesión'), findsOneWidget);
    auth.user = const AuthUser('user-b');
    auth.changes.add(auth.user);
    await tester.pumpAndSettle();
    expect(find.byType(StarterHome), findsOneWidget);
    auth.changes.add(null);
    await tester.pumpAndSettle();
    expect(find.byType(StarterHome), findsNothing);
  });
  testWidgets('la navegación autenticada abre tareas', (tester) async {
    final auth = FakeAuth(const AuthUser('user-a'));
    await mount(tester, auth);
    await tester.tap(find.text('Tareas'));
    await tester.pumpAndSettle();
    expect(find.text('Nueva tarea'), findsOneWidget);
    expect(find.text('Aún no tienes tareas.'), findsOneWidget);
  });
  testWidgets('la navegación autenticada abre materias', (tester) async {
    final auth = FakeAuth(const AuthUser('user-a'));
    await mount(tester, auth);
    await tester.tap(find.text('Materias'));
    await tester.pumpAndSettle();
    expect(find.text('Nueva materia'), findsOneWidget);
    expect(find.text('Aún no tienes materias.'), findsOneWidget);
  });

  testWidgets('la navegación autenticada abre agenda', (tester) async {
    final auth = FakeAuth(const AuthUser('user-a'));
    addTearDown(auth.changes.close);
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        scheduleBuilder: (_) => const SizedBox.shrink(),
        agendaBuilder: (_) => const Text('Agenda sintética'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agenda'));
    await tester.pumpAndSettle();
    expect(find.text('Agenda sintética'), findsOneWidget);
  });
  testWidgets('Hoy abre preferencias y guarda en el repositorio inyectado',
      (tester) async {
    final auth = FakeAuth(const AuthUser('user-a'));
    addTearDown(auth.changes.close);
    final preferences = InMemoryStudyPreferencesRepository();
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        scheduleBuilder: (_) => const SizedBox.shrink(),
        studyPreferencesRepositoryFactory: (_) => preferences,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configurar preferencias de estudio'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Configuración pendiente'), findsOneWidget);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '08:00');
    await tester.enterText(fields.at(1), '22:00');
    await tester.enterText(fields.at(2), '20');
    await tester.enterText(fields.at(3), '0');
    await tester.ensureVisible(find.text('Guardar preferencias'));
    await tester.tap(find.text('Guardar preferencias'));
    await tester.pumpAndSettle();
    expect((await preferences.getStudyPreferences())!.bufferMinutes, 0);
  });
  testWidgets('cambio de usuario oculta preferencias de la sesión anterior',
      (tester) async {
    final auth = FakeAuth(const AuthUser('user-a'));
    addTearDown(auth.changes.close);
    final own = InMemoryStudyPreferencesRepository(
      const StudyPreferences(
        startMinute: 600,
        endMinute: 1200,
        minSessionMinutes: 30,
        bufferMinutes: 5,
      ),
    );
    final other = InMemoryStudyPreferencesRepository();
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        scheduleBuilder: (_) => const SizedBox.shrink(),
        studyPreferencesRepositoryFactory: (id) => id == 'user-a' ? own : other,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configurar preferencias de estudio'));
    await tester.pumpAndSettle();
    expect(find.text('Guardar preferencias'), findsOneWidget);
    auth.user = const AuthUser('user-b');
    auth.changes.add(auth.user);
    await tester.pumpAndSettle();
    expect(find.text('Guardar preferencias'), findsNothing);
    expect(find.text('La sesión cambió. Volver a Hoy'), findsOneWidget);
    await tester.tap(find.text('La sesión cambió. Volver a Hoy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configurar preferencias de estudio'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Configuración pendiente'), findsOneWidget);
    expect((await other.getStudyPreferences()), isNull);
  });
  testWidgets('cambiar de usuario retira las tareas de la sesión anterior',
      (tester) async {
    final auth = FakeAuth(const AuthUser('user-a'));
    addTearDown(auth.changes.close);
    final ownTasks = InMemoryTaskRepository('user-a');
    await ownTasks.createTask(
      TaskItem(
        id: '',
        userId: 'user-a',
        title: 'Tarea privada',
        dueAt: DateTime.utc(2026, 11, 30),
        estimatedMinutes: 30,
        remainingMinutes: 30,
      ),
    );
    await tester.pumpWidget(
      StudentPlannerApp(
        repository: auth,
        scheduleBuilder: (_) => const SizedBox.shrink(),
        taskRepositoryFactory: (id) =>
            id == 'user-a' ? ownTasks : InMemoryTaskRepository(id),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tareas'));
    await tester.pumpAndSettle();
    expect(find.text('Tarea privada'), findsOneWidget);
    auth.user = const AuthUser('user-b');
    auth.changes.add(auth.user);
    await tester.pumpAndSettle();
    expect(find.text('Tarea privada'), findsNothing);
    await tester.tap(find.text('Tareas'));
    await tester.pumpAndSettle();
    expect(find.text('Aún no tienes tareas.'), findsOneWidget);
  });
  testWidgets(
      'sesión restaurada permite entrar y error de refresh cierra la vista',
      (tester) async {
    final auth = FakeAuth(const AuthUser('restored'));
    await mount(tester, auth);
    expect(find.byType(StarterHome), findsOneWidget);
    auth.user = null;
    auth.changes.addError(Exception('synthetic'));
    await tester.pumpAndSettle();
    expect(find.text('Inicia sesión'), findsOneWidget);
  });
  testWidgets('error de enlace de confirmación no oculta una sesión válida',
      (tester) async {
    final auth = FakeAuth(const AuthUser('restored'));
    await mount(tester, auth);
    expect(find.byType(StarterHome), findsOneWidget);
    auth.changes.addError(Exception('synthetic consumed callback'));
    await tester.pumpAndSettle();
    expect(find.byType(StarterHome), findsOneWidget);
    expect(find.text('Inicia sesión'), findsNothing);
    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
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
    expect(find.byType(StarterHome), findsNothing);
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
    expect(find.byType(StarterHome), findsOneWidget);
  });
  testWidgets('muestra error seguro de autenticación', (tester) async {
    final auth = FakeAuth()
      ..failure = const AuthFailure('Correo o contraseña incorrectos.');
    await mount(tester, auth);
    await fill(tester);
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
    expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
    expect(find.byType(StarterHome), findsNothing);
  });
}
