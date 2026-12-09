import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/in_memory_task_repository.dart';
import '../lib/data/supabase_task_repository.dart';
import '../lib/domain/models/task_failure.dart';
import '../lib/domain/models/task_item.dart';
import '../lib/domain/models/task_patch.dart';
import 'support/in_memory_auth_storage.dart';

/// #59 · Revisión y eliminación lógica: partes puras del adaptador Supabase y
/// semántica del repositorio en memoria. Sin red.
void main() {
  const taskId = '20000000-0000-4000-8000-000000000059';

  Matcher failure(TaskIssue issue) =>
      throwsA(isA<TaskFailure>().having((f) => f.issue, 'issue', issue));

  group('TaskPatch', () {
    test('envía solo los campos presentes y la fecha en UTC', () {
      final patch = TaskPatch(
        title: '  Informe  ',
        dueAt: DateTime.parse('2030-03-04T10:00:00-04:00'),
        estimatedMinutes: 30,
        remainingAdjustment: 25,
      );
      expect(patch.toJson(), {
        'title': 'Informe',
        'due_at': '2030-03-04T14:00:00.000Z',
        'estimated_minutes': 30,
        'remaining_minutes': 25,
      });
    });

    test('un cambio de título no lleva saldo', () {
      expect(TaskPatch(title: 'Nuevo').toJson().keys, ['title']);
    });

    test('desvincular la materia envía subject_id nulo', () {
      final json = TaskPatch(clearSubject: true).toJson();
      expect(json.containsKey('subject_id'), isTrue);
      expect(json['subject_id'], isNull);
    });

    test('rechaza parches vacíos o inválidos', () {
      expect(() => TaskPatch(), failure(TaskIssue.invalidValue));
      expect(() => TaskPatch(title: '  '), failure(TaskIssue.invalidValue));
      expect(() => TaskPatch(priority: 4), failure(TaskIssue.invalidValue));
      expect(
        () => TaskPatch(subjectId: 'x', clearSubject: true),
        failure(TaskIssue.invalidValue),
      );
      expect(
        () => TaskPatch(estimatedMinutes: 0),
        failure(TaskIssue.invalidMinutes),
      );
      expect(
        () => TaskPatch(remainingAdjustment: -1),
        failure(TaskIssue.invalidMinutes),
      );
      expect(
        () => TaskPatch(estimatedMinutes: 20, remainingAdjustment: 30),
        failure(TaskIssue.invalidMinutes),
      );
    });
  });

  group('TaskItem.revision', () {
    test('se lee del servidor y no se envía al guardar', () {
      final task = TaskItem.fromMap({
        'id': taskId,
        'user_id': 'u',
        'title': 'Tarea',
        'due_at': '2030-03-04T14:00:00Z',
        'estimated_minutes': 60,
        'remaining_minutes': 45,
        'revision': 7,
      });
      expect(task.revision, 7);
      expect(task.toMap().containsKey('revision'), isFalse);
      expect(task.copyWith(title: 'Otra').revision, 7);
    });

    test('filas anteriores sin revisión equivalen a 1', () {
      final task = TaskItem.fromMap({
        'id': taskId,
        'user_id': 'u',
        'title': 'Tarea',
        'due_at': '2030-03-04T14:00:00Z',
      });
      expect(task.revision, 1);
    });
  });

  group('requireTaskRef', () {
    test('acepta UUID y revisión positiva', () {
      expect(() => requireTaskRef(taskId, 1), returnsNormally);
      expect(() => requireTaskRef('local-1', 1), failure(TaskIssue.invalidId));
      expect(() => requireTaskRef(taskId, 0), failure(TaskIssue.invalidValue));
    });
  });

  group('taskFailureFrom', () {
    PostgrestException pg(String code) =>
        PostgrestException(message: 'detalle SQL interno', code: code);

    final cases = {
      'CFA01': TaskIssue.unauthenticated,
      'PGRST301': TaskIssue.unauthenticated,
      '42501': TaskIssue.unauthenticated,
      'CFA02': TaskIssue.invalidId,
      '22P02': TaskIssue.invalidId,
      'CFA03': TaskIssue.invalidMinutes,
      'CFA04': TaskIssue.notFound,
      'CFA06': TaskIssue.invalidValue,
      'CFA07': TaskIssue.staleRevision,
      'CFA08': TaskIssue.remainingAdjustmentRequired,
      '23514': TaskIssue.persistence,
      '08006': TaskIssue.persistence,
    };
    for (final MapEntry(key: code, value: issue) in cases.entries) {
      test('$code → ${issue.name}', () {
        expect(taskFailureFrom(pg(code)).issue, issue);
      });
    }

    test('red y errores desconocidos → persistence', () {
      expect(
        taskFailureFrom(Exception('socket')).issue,
        TaskIssue.persistence,
      );
    });
  });

  group('SupabaseTaskRepository sin sesión', () {
    final client = SupabaseClient(
      'http://127.0.0.1:1',
      'sin-clave',
      authOptions: AuthClientOptions(pkceAsyncStorage: InMemoryAuthStorage()),
    );
    tearDownAll(client.dispose);
    final repo = SupabaseTaskRepository(client);

    test('las operaciones con revisión no llaman a la red', () async {
      await expectLater(
        repo.patchTask(taskId, 1, TaskPatch(title: 'x')),
        failure(TaskIssue.unauthenticated),
      );
      await expectLater(
        repo.setTaskCompleted(taskId, 1, true),
        failure(TaskIssue.unauthenticated),
      );
      await expectLater(
        repo.softDeleteTask(taskId, 1),
        failure(TaskIssue.unauthenticated),
      );
    });
  });

  test('el alta respeta las columnas del corte y editar usa la RPC', () async {
    const userId = '10000000-0000-4000-8000-000000000059';
    const dueAt = '2030-03-04T14:00:00.000Z';
    String part(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    final token = '${part({'alg': 'HS256'})}.${part({
          'sub': userId,
          'exp': 4102444800,
          'role': 'authenticated',
        })}.synthetic';
    final now = DateTime.utc(2026, 12, 9);
    final createPayload = {
      'user_id': userId,
      'subject_id': null,
      'title': 'Tarea sintética',
      'due_at': dueAt,
      'priority': 2,
      'estimated_minutes': 60,
      'remaining_minutes': 35,
      'divisible': true,
      'status': 'pending',
    };
    final requests = <List<Object?>>[];
    final httpClient = MockClient((request) async {
      final path = request.url.path;
      Object? body;
      if (path == '/auth/v1/token') {
        body = {
          'access_token': token,
          'refresh_token': 'synthetic',
          'token_type': 'bearer',
          'expires_in': 3600,
          'user': {
            'id': userId,
            'aud': 'authenticated',
            'app_metadata': {},
            'user_metadata': {},
            'created_at': now.toIso8601String(),
          },
        };
      } else {
        expect(request.method, 'POST');
        requests.add([path, jsonDecode(request.body)]);
        final row = {
          ...createPayload,
          'id': taskId,
          'revision': requests.length,
        };
        body = switch (path) {
          '/rest/v1/tasks' => row,
          '/rest/v1/rpc/patch_task' => [
              {...row, 'title': 'Título nuevo'},
            ],
          '/rest/v1/rpc/set_task_status' => [
              {...row, 'status': 'done'},
            ],
          '/rest/v1/rpc/soft_delete_task' => null,
          _ => fail('Ruta inesperada: $path'),
        };
      }
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    });
    final client = SupabaseClient(
      'https://synthetic.supabase.co',
      'synthetic-key',
      httpClient: httpClient,
      authOptions: AuthClientOptions(
        autoRefreshToken: false,
        pkceAsyncStorage: InMemoryAuthStorage(),
      ),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(
      email: 'test@example.test',
      password: 'synthetic',
    );
    final repo = SupabaseTaskRepository(client);
    final created = await repo.createTask(
      TaskItem(
        id: 'un-id-en-el-borrador',
        userId: 'otro-usuario',
        title: 'Tarea sintética',
        dueAt: DateTime.parse('2030-03-04T10:00:00-04:00'),
        estimatedMinutes: 60,
        remainingMinutes: 35,
        revision: 99,
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(created.revision, 1);
    expect(created.userId, userId);
    final patched = await repo.patchTask(
      created.id,
      created.revision,
      TaskPatch(title: 'Título nuevo'),
    );
    expect(patched.revision, 2);
    final completed = await repo.setTaskCompleted(
      patched.id,
      patched.revision,
      true,
    );
    expect(completed.isCompleted, isTrue);
    expect(completed.remainingMinutes, 35);
    await repo.softDeleteTask(completed.id, completed.revision);
    expect(requests, [
      ['/rest/v1/tasks', createPayload],
      [
        '/rest/v1/rpc/patch_task',
        {
          'p_task_id': taskId,
          'p_expected_revision': 1,
          'p_patch': {'title': 'Título nuevo'},
        }
      ],
      [
        '/rest/v1/rpc/set_task_status',
        {
          'p_task_id': taskId,
          'p_expected_revision': 2,
          'p_status': 'done',
        }
      ],
      [
        '/rest/v1/rpc/soft_delete_task',
        {
          'p_task_id': taskId,
          'p_expected_revision': 3,
        }
      ],
    ]);
  });

  group('InMemoryTaskRepository', () {
    late InMemoryTaskRepository repo;
    late TaskItem task;

    setUp(() async {
      repo = InMemoryTaskRepository('u');
      task = await repo.createTask(
        TaskItem(
          id: '',
          userId: 'u',
          title: 'Tarea',
          dueAt: DateTime.utc(2030, 3, 4),
          estimatedMinutes: 60,
          remainingMinutes: 45,
          revision: 9,
        ),
      );
    });

    test('el alta fija la revisión 1', () {
      expect(task.revision, 1);
    });

    test('editar el título conserva el saldo e incrementa la revisión',
        () async {
      final saved = await repo.patchTask(task.id, 1, TaskPatch(title: 'Otra'));
      expect(saved.title, 'Otra');
      expect(saved.remainingMinutes, 45);
      expect(saved.revision, 2);
    });

    test('revisión obsoleta', () async {
      await repo.patchTask(task.id, 1, TaskPatch(title: 'Otra'));
      await expectLater(
        repo.patchTask(task.id, 1, TaskPatch(title: 'Vieja')),
        failure(TaskIssue.staleRevision),
      );
      await expectLater(
        repo.setTaskCompleted(task.id, 1, true),
        failure(TaskIssue.staleRevision),
      );
      await expectLater(
        repo.softDeleteTask(task.id, 1),
        failure(TaskIssue.staleRevision),
      );
    });

    test('estimado bajo el saldo exige ajuste explícito', () async {
      await expectLater(
        repo.patchTask(task.id, 1, TaskPatch(estimatedMinutes: 30)),
        failure(TaskIssue.remainingAdjustmentRequired),
      );
      final saved = await repo.patchTask(
        task.id,
        1,
        TaskPatch(estimatedMinutes: 30, remainingAdjustment: 20),
      );
      expect(saved.estimatedMinutes, 30);
      expect(saved.remainingMinutes, 20);
      await expectLater(
        repo.patchTask(task.id, 2, TaskPatch(remainingAdjustment: 31)),
        failure(TaskIssue.invalidMinutes),
      );
    });

    test('completar y reabrir no cambian el saldo', () async {
      final done = await repo.setTaskCompleted(task.id, 1, true);
      expect(done.isCompleted, isTrue);
      expect(done.remainingMinutes, 45);
      final reopened = await repo.setTaskCompleted(task.id, 2, false);
      expect(reopened.isCompleted, isFalse);
      expect(reopened.revision, 3);
    });

    test('la eliminación lógica oculta la tarea y rechaza escrituras',
        () async {
      await repo.softDeleteTask(task.id, 1);
      expect(await repo.getTasks(), isEmpty);
      await expectLater(
        repo.patchTask(task.id, 2, TaskPatch(title: 'x')),
        failure(TaskIssue.notFound),
      );
      await expectLater(
        repo.setTaskCompleted(task.id, 2, true),
        failure(TaskIssue.notFound),
      );
      await expectLater(
        repo.softDeleteTask(task.id, 2),
        failure(TaskIssue.notFound),
      );
    });

    test('un parche confirmado invalida la revisión para cambios de estado',
        () async {
      final saved = await repo.patchTask(
        task.id,
        task.revision,
        TaskPatch(title: 'Editada'),
      );
      expect(saved.revision, 2);
      await expectLater(
        repo.setTaskCompleted(task.id, task.revision, true),
        failure(TaskIssue.staleRevision),
      );
      final completed =
          await repo.setTaskCompleted(saved.id, saved.revision, true);
      expect(completed.revision, 3);
      expect(completed.remainingMinutes, task.remainingMinutes);
    });
  });
}
