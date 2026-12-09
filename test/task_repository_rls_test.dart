import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../lib/data/supabase_task_repository.dart';
import '../lib/domain/models/task_failure.dart';
import '../lib/domain/models/task_item.dart';
import '../lib/domain/models/task_patch.dart';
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

  final afterCutover =
      Platform.environment['CAMPUSFLOW_TEST_TASKS_CUTOVER'] == '1';
  Matcher taskFailure(TaskIssue issue) => throwsA(
        isA<TaskFailure>().having((error) => error.issue, 'issue', issue),
      );
  final denied = throwsA(
    isA<PostgrestException>()
        .having((error) => error.code, 'SQLSTATE', '42501'),
  );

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
        taskFailure(TaskIssue.invalidMinutes),
      );

      final crossUpdate = clientB
          .from('tasks')
          .update({'title': 'Forbidden'})
          .eq('id', created.id)
          .select('id');
      final crossDelete =
          clientB.from('tasks').delete().eq('id', created.id).select('id');
      if (afterCutover) {
        await expectLater(crossUpdate, denied);
        await expectLater(crossDelete, denied);
        await expectLater(
          clientA
              .from('tasks')
              .update({'remaining_minutes': 0}).eq('id', created.id),
          denied,
        );
        await expectLater(
          clientA.from('tasks').delete().eq('id', created.id),
          denied,
        );
        final payload = {
          'user_id': userA.id,
          'subject_id': null,
          'title': 'Forbidden internal column',
          'due_at': '2030-01-01T12:00:00Z',
          'priority': 2,
          'estimated_minutes': 60,
          'remaining_minutes': 45,
          'divisible': true,
          'status': 'pending',
        };
        for (final (column, value) in [
          ('id', created.id),
          ('revision', 2),
          ('deleted_at', null),
          ('created_at', '2030-01-01T12:00:00Z'),
          ('updated_at', '2030-01-01T12:00:00Z'),
        ]) {
          await expectLater(
            clientA.from('tasks').insert({...payload, column: value}),
            denied,
          );
        }
        await expectLater(
          clientA.from('tasks').insert({...payload, 'user_id': userB.id}),
          denied,
        );
      } else {
        expect(await crossUpdate, isEmpty);
        expect(await crossDelete, isEmpty);
      }
      await expectLater(
        repoB.setTaskCompleted(created.id, created.revision, true),
        taskFailure(TaskIssue.notFound),
      );
      await expectLater(
        repoB.patchTask(
          created.id,
          created.revision,
          TaskPatch(title: 'Forbidden'),
        ),
        taskFailure(TaskIssue.notFound),
      );
      await expectLater(
        repoB.softDeleteTask(created.id, created.revision),
        taskFailure(TaskIssue.notFound),
      );
      expect(
        (await repoA.getTasks()).singleWhere((t) => t.id == created.id).title,
        'Synthetic task',
      );

      final edited = await repoA.patchTask(
        created.id,
        created.revision,
        TaskPatch(title: 'Edited task'),
      );
      expect(edited.revision, created.revision + 1);
      expect(edited.remainingMinutes, 45);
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
      await repoA.softDeleteTask(overdue.id, overdue.revision);
      final completed =
          await repoA.setTaskCompleted(edited.id, edited.revision, true);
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
      final reopened =
          await repoA.setTaskCompleted(completed.id, completed.revision, false);
      expect(reopened.remainingMinutes, 45);
      await repoA.softDeleteTask(reopened.id, reopened.revision);
      expect((await repoA.getTasks()).any((t) => t.id == created.id), isFalse);
    },
    skip: !local || anonKey.isEmpty
        ? 'Requires disposable local Supabase URL and anon key in environment.'
        : false,
  );
}
