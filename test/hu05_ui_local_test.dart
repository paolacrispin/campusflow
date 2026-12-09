import 'dart:io';
import '../lib/domain/repositories/subject_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../lib/app_shell.dart';
import '../lib/data/supabase_auth_repository.dart';
import '../lib/data/supabase_subject_repository.dart';
import '../lib/data/supabase_task_repository.dart';
import 'support/in_memory_auth_storage.dart';

class LocalNetworkTestBinding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  final url = Platform.environment['CAMPUSFLOW_TEST_SUPABASE_URL'] ?? '';
  final anonKey =
      Platform.environment['CAMPUSFLOW_TEST_SUPABASE_ANON_KEY'] ?? '';
  final uri = Uri.tryParse(url);
  final local = uri != null &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
      (uri.scheme == 'http' || uri.scheme == 'https');
  if (local && anonKey.isNotEmpty) LocalNetworkTestBinding();

  testWidgets(
    'UI persiste materias y tareas y limpia datos al cambiar de sesión',
    (tester) async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final password = 'Synthetic-${suffix}x!';
      final emailA = 'ui-a-$suffix@example.test';
      final emailB = 'ui-b-$suffix@example.test';
      final client = SupabaseClient(
        url,
        anonKey,
        authOptions: AuthClientOptions(pkceAsyncStorage: InMemoryAuthStorage()),
      );
      addTearDown(client.dispose);
      await client.auth.signUp(email: emailA, password: password);
      await client.auth.signUp(email: emailB, password: password);
      await client.auth.signInWithPassword(email: emailA, password: password);
      await tester.pumpWidget(
        StudentPlannerApp(
          repository: SupabaseAuthRepository(client),
          scheduleBuilder: (_) => const SizedBox.shrink(),
          taskRepositoryFactory: (_) => SupabaseTaskRepository(client),
          subjectRepositoryFactory: (_, __) =>
              SupabaseSubjectRepository(client),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Materias'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nueva materia'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'UI101');
      await tester.enterText(find.byType(TextFormField).at(1), 'A');
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'Materia sintética',
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Materia sintética'), findsOneWidget);
      final subject = (await SupabaseSubjectRepository(client).getSubjects())
          .singleWhere((s) => s.courseCode == 'UI101');

      await tester.tap(find.text('Tareas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nueva tarea'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Tarea sintética',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '40');
      await tester.enterText(find.byType(TextFormField).at(2), '25');
      final subjectField = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(subjectField);
      await tester.pumpAndSettle();
      await tester.tap(subjectField);
      await tester.pumpAndSettle();
      await tester.tap(find.text('UI101 · A · Materia sintética').last);
      await tester.pumpAndSettle();
      final dueField = find.text('Elegir fecha y hora límite');
      await tester.ensureVisible(dueField);
      await tester.pumpAndSettle();
      await tester.tap(dueField);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK').last);
      await tester.pumpAndSettle();
      final saveTask = find.text('Guardar');
      await tester.ensureVisible(saveTask);
      await tester.pumpAndSettle();
      await tester.tap(saveTask);
      await tester.pumpAndSettle();
      expect(find.text('Tarea sintética'), findsOneWidget);
      final task = (await SupabaseTaskRepository(client).getTasks())
          .singleWhere((t) => t.title == 'Tarea sintética');
      expect(task.subjectId, subject.id);

      await client.auth.signOut();
      await tester.pumpAndSettle();
      await client.auth.signInWithPassword(email: emailB, password: password);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Materias'));
      await tester.pumpAndSettle();
      expect(find.text('Materia sintética'), findsNothing);
      expect(find.text('Aún no tienes materias.'), findsOneWidget);
      await tester.tap(find.text('Tareas'));
      await tester.pumpAndSettle();
      expect(find.text('Tarea sintética'), findsNothing);
      expect(find.text('Aún no tienes tareas.'), findsOneWidget);

      await client.auth.signOut();
      await tester.pumpAndSettle();
      await client.auth.signInWithPassword(email: emailA, password: password);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tareas'));
      await tester.pumpAndSettle();
      expect(find.text('Tarea sintética'), findsOneWidget);
      final tasks = SupabaseTaskRepository(client);
      await tasks.softDeleteTask(task.id, task.revision);
      expect(
        (await tasks.getTasks()).any((item) => item.id == task.id),
        isFalse,
      );
      await expectLater(
        SupabaseSubjectRepository(client).deleteSubject(subject.id),
        throwsA(isA<SubjectInUse>()),
      );
    },
    skip: !local || anonKey.isEmpty,
  );
}
