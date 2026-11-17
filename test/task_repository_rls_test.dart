import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../lib/data/supabase_task_repository.dart';
import '../lib/domain/models/task_item.dart';
import 'support/in_memory_auth_storage.dart';

/// Runs only against a disposable local Supabase stack.
void main() {
  final url = Platform.environment['CAMPUSFLOW_TEST_SUPABASE_URL'] ?? '';
  final anonKey =
      Platform.environment['CAMPUSFLOW_TEST_SUPABASE_ANON_KEY'] ?? '';
  final uri = Uri.tryParse(url);
  final local = uri != null &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
      (uri.scheme == 'http' || uri.scheme == 'https');

  test(
    'CRUD persistente de tareas y aislamiento entre dos sesiones locales',
    () async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final password = 'Synthetic-${suffix}x!';
      final clientA = SupabaseClient(
        url,
        anonKey,
        authOptions: AuthClientOptions(pkceAsyncStorage: InMemoryAuthStorage()),
      );
      final clientB = SupabaseClient(
        url,
        anonKey,
        authOptions: AuthClientOptions(pkceAsyncStorage: InMemoryAuthStorage()),
      );
      addTearDown(clientA.dispose);
      addTearDown(clientB.dispose);
      final emailA = 'task-a-$suffix@example.test';
      final emailB = 'task-b-$suffix@example.test';
      await clientA.auth.signUp(email: emailA, password: password);
      await clientB.auth.signUp(email: emailB, password: password);
      final userA = (await clientA.auth
              .signInWithPassword(email: emailA, password: password))
          .user!;
      final userB = (await clientB.auth
              .signInWithPassword(email: emailB, password: password))
          .user!;
      expect(userA.id, isNot(userB.id));

      final repoA = SupabaseTaskRepository(clientA);
      final repoB = SupabaseTaskRepository(clientB);
      final created = await repoA.createTask(
        TaskItem(
          id: '',
          userId: userA.id,
          title: 'Synthetic task',
          dueAt: DateTime.utc(2030, 1, 1, 12),
          estimatedMinutes: 60,
          remainingMinutes: 45,
          priority: 3,
        ),
      );
      expect(created.id, isNotEmpty);
      expect((await repoA.getTasks()).any((t) => t.id == created.id), isTrue);
      expect((await repoB.getTasks()).any((t) => t.id == created.id), isFalse);

      await expectLater(
        repoA.createTask(
          TaskItem(
            id: '',
            userId: userA.id,
            title: 'Invalid remaining time',
            dueAt: DateTime.utc(2030, 1, 1),
            estimatedMinutes: 30,
            remainingMinutes: 31,
          ),
        ),
        throwsA(
          isA<PostgrestException>().having(
            (error) => error.code,
            'database check code',
            '23514',
          ),
        ),
      );

      final crossUpdate = await clientB
          .from('tasks')
          .update({'title': 'Forbidden'})
          .eq('id', created.id)
          .select('id');
      expect(crossUpdate, isEmpty);
      final crossDelete = await clientB
          .from('tasks')
          .delete()
          .eq('id', created.id)
          .select('id');
      expect(crossDelete, isEmpty);
      await expectLater(
        repoB.toggleTaskCompleted(created.id, true),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        repoB
            .updateTask(created.copyWith(userId: userB.id, title: 'Forbidden')),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        repoB.deleteTask(created.id),
        throwsA(isA<StateError>()),
      );
      expect(
        (await repoA.getTasks()).singleWhere((t) => t.id == created.id).title,
        'Synthetic task',
      );

      final edited =
          await repoA.updateTask(created.copyWith(title: 'Edited task'));
      expect(edited.title, 'Edited task');
      expect(edited.dueAt.toUtc(), DateTime.utc(2030, 1, 1, 12));
      final overdue = await repoA.createTask(
        TaskItem(
          id: '',
          userId: userA.id,
          title: 'Overdue synthetic task',
          dueAt: DateTime.utc(2020, 1, 1),
          estimatedMinutes: 20,
          remainingMinutes: 20,
        ),
      );
      expect((await repoA.getTasks()).any((t) => t.id == overdue.id), isTrue);
      await repoA.deleteTask(overdue.id);
      await repoA.toggleTaskCompleted(created.id, true);
      expect(
        (await repoA.getTasks())
            .singleWhere((t) => t.id == created.id)
            .isCompleted,
        isTrue,
      );
      await clientA.auth.signOut();
      await expectLater(repoA.getTasks(), throwsException);
      await clientA.auth.signInWithPassword(email: emailA, password: password);
      expect((await repoA.getTasks()).any((t) => t.id == created.id), isTrue);
      await repoA.deleteTask(created.id);
      expect((await repoA.getTasks()).any((t) => t.id == created.id), isFalse);
    },
    skip: !local || anonKey.isEmpty
        ? 'Requires disposable local Supabase URL and anon key in environment.'
        : false,
  );
}
