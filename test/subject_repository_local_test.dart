import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../lib/data/supabase_schedule_repository.dart';
import '../lib/data/supabase_subject_repository.dart';
import '../lib/data/supabase_task_repository.dart';
import '../lib/domain/models/subject.dart';
import '../lib/domain/models/task_item.dart';
import '../lib/domain/repositories/subject_repository.dart';
import 'support/in_memory_auth_storage.dart';

void main() {
  final url = Platform.environment['CAMPUSFLOW_TEST_SUPABASE_URL'] ?? '';
  final anonKey =
      Platform.environment['CAMPUSFLOW_TEST_SUPABASE_ANON_KEY'] ?? '';
  final uri = Uri.tryParse(url);
  final local = uri != null &&
      (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
      (uri.scheme == 'http' || uri.scheme == 'https');

  test(
    'materias persistentes, vínculos y RLS con dos usuarios locales',
    () async {
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final password = 'Synthetic-${suffix}x!';
      final emailA = 'subject-a-$suffix@example.test';
      final emailB = 'subject-b-$suffix@example.test';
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
      await clientA.auth.signUp(email: emailA, password: password);
      await clientB.auth.signUp(email: emailB, password: password);
      final userA = (await clientA.auth
              .signInWithPassword(email: emailA, password: password))
          .user!;
      final userB = (await clientB.auth
              .signInWithPassword(email: emailB, password: password))
          .user!;
      expect(userA.id, isNot(userB.id));

      final repoA = SupabaseSubjectRepository(clientA);
      final repoB = SupabaseSubjectRepository(clientB);
      final tasksA = SupabaseTaskRepository(clientA);
      final created = await repoA.createSubject(
        Subject(
          id: '',
          userId: userB.id,
          courseCode: 'MAT101',
          groupCode: 'A',
          name: 'Matemática',
        ),
      );
      expect(created.userId, userA.id);
      expect(
        (await repoA.getSubjects()).any((s) => s.id == created.id),
        isTrue,
      );
      expect(
        (await repoB.getSubjects()).any((s) => s.id == created.id),
        isFalse,
      );
      expect(
        (await SupabaseScheduleRepository(clientA).getSubjects())
            .any((row) => row['id'] == created.id),
        isTrue,
      );

      final crossUpdate = await clientB
          .from('subjects')
          .update({'name': 'Forbidden'})
          .eq('id', created.id)
          .select('id');
      expect(crossUpdate, isEmpty);
      final crossDelete = await clientB
          .from('subjects')
          .delete()
          .eq('id', created.id)
          .select('id');
      expect(crossDelete, isEmpty);
      await expectLater(
        repoB.updateSubject(
          Subject(
            id: created.id,
            userId: userB.id,
            courseCode: 'MAT101',
            groupCode: 'A',
            name: 'Forbidden',
          ),
        ),
        throwsA(isA<SubjectAccessDenied>()),
      );
      await expectLater(
        repoB.deleteSubject(created.id),
        throwsA(isA<SubjectAccessDenied>()),
      );

      await expectLater(
        repoA.createSubject(
          Subject(
            id: '',
            userId: userA.id,
            courseCode: 'MAT101',
            groupCode: 'A',
            name: 'Duplicate',
          ),
        ),
        throwsA(isA<SubjectConflict>()),
      );
      final results = await Future.wait(
        [0, 1].map((i) async {
          try {
            await repoA.createSubject(
              Subject(
                id: '',
                userId: userA.id,
                courseCode: 'PHY101',
                groupCode: 'B',
                name: 'Concurrent $i',
              ),
            );
            return true;
          } on SubjectConflict {
            return false;
          }
        }),
      );
      expect(results.where((ok) => ok).length, 1);

      final edited = await repoA.updateSubject(
        Subject(
          id: created.id,
          userId: userA.id,
          courseCode: 'MAT101',
          groupCode: 'A',
          name: 'Matemática I',
        ),
      );
      expect(edited.name, 'Matemática I');
      final task = await tasksA.createTask(
        TaskItem(
          id: '',
          userId: userA.id,
          subjectId: created.id,
          title: 'Synthetic linked task',
          dueAt: DateTime.utc(2030, 1, 1, 12),
          estimatedMinutes: 60,
          remainingMinutes: 60,
        ),
      );
      await expectLater(
        repoA.deleteSubject(created.id),
        throwsA(isA<SubjectInUse>()),
      );
      await tasksA.updateTask(
        TaskItem(
          id: task.id,
          userId: userA.id,
          title: task.title,
          dueAt: task.dueAt,
          estimatedMinutes: task.estimatedMinutes,
          remainingMinutes: task.remainingMinutes,
        ),
      );
      expect(
        (await tasksA.getTasks()).singleWhere((t) => t.id == task.id).subjectId,
        isNull,
      );

      final block = await clientA
          .from('schedule_blocks')
          .insert({
            'user_id': userA.id,
            'subject_id': created.id,
            'weekday': 1,
            'start_minute': 480,
            'end_minute': 540,
            'valid_from': '2030-01-01',
            'valid_until': '2030-06-30',
          })
          .select('id')
          .single();
      await expectLater(
        repoA.deleteSubject(created.id),
        throwsA(isA<SubjectInUse>()),
      );
      await clientA.from('schedule_blocks').delete().eq('id', block['id']);

      await clientA.auth.signOut();
      await expectLater(
        repoA.getSubjects(),
        throwsA(isA<SubjectAccessDenied>()),
      );
      await clientA.auth.signInWithPassword(email: emailA, password: password);
      expect(
        (await repoA.getSubjects()).any((s) => s.id == created.id),
        isTrue,
      );
      await repoA.deleteSubject(created.id);
      expect(
        (await repoA.getSubjects()).any((s) => s.id == created.id),
        isFalse,
      );
      await tasksA.deleteTask(task.id);
    },
    skip: !local || anonKey.isEmpty
        ? 'Requires disposable local Supabase URL and anon key in environment.'
        : false,
  );
}
