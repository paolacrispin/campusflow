import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_manual_class_repository.dart';
import '../lib/domain/repositories/manual_class_repository.dart';

void main() {
  const userId = '00000000-0000-0000-0000-000000000001';
  const subjectId = '00000000-0000-0000-0000-000000000002';
  const blockId = '00000000-0000-0000-0000-000000000003';
  final row = {
    'id': blockId,
    'subject_id': subjectId,
    'weekday': 2,
    'start_minute': 450,
    'end_minute': 540,
    'valid_from': '2027-02-01',
    'valid_until': '2027-06-30',
    'room': 'A-101',
  };
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final token = '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({
        'sub': userId,
        'exp': 4102444800,
        'role': 'authenticated',
      })}.synthetic';
  final authPayload = {
    'access_token': token,
    'refresh_token': 'synthetic-refresh',
    'token_type': 'bearer',
    'expires_in': 3600,
    'user': {
      'id': userId,
      'aud': 'authenticated',
      'email': 'student@example.test',
      'app_metadata': {},
      'user_metadata': {},
      'created_at': '2026-01-01T00:00:00Z',
    },
  };
  ManualClassBlock draft({String id = ''}) => ManualClassBlock(
        id: id,
        subjectId: subjectId,
        weekday: 2,
        startMinute: 450,
        endMinute: 540,
        validFrom: DateTime(2027, 2, 1),
        validUntil: DateTime(2027, 6, 30),
        room: 'A-101',
      );

  test('requiere una sesión autenticada', () async {
    final client =
        SupabaseClient('https://synthetic.supabase.co', 'synthetic-key');
    addTearDown(client.dispose);
    final repo = SupabaseManualClassRepository(client);
    await expectLater(
      repo.getManualClasses(),
      throwsA(isA<ManualClassAccessDenied>()),
    );
    await expectLater(
      repo.createManualClass(draft()),
      throwsA(isA<ManualClassAccessDenied>()),
    );
  });

  test('CRUD solo sobre source=manual, fija dueño y mapea errores sin detalles',
      () async {
    String? failure;
    late http.Request last;
    final httpClient = MockClient((request) async {
      if (request.url.path.endsWith('/token')) {
        return http.Response(
          jsonEncode(authPayload),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      last = request;
      if (failure == 'network') {
        throw const SocketException('private network detail');
      }
      if (failure != null && failure != 'empty') {
        return http.Response(
          jsonEncode({'code': failure, 'message': 'private SQL detail'}),
          failure == '42501' ? 403 : 409,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      final payload = request.method == 'POST'
          ? row
          : failure == 'empty'
              ? <Map<String, dynamic>>[]
              : [row];
      return http.Response(
        jsonEncode(payload),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    });
    final client = SupabaseClient(
      'https://synthetic.supabase.co',
      'synthetic-key',
      httpClient: httpClient,
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(
      email: 'student@example.test',
      password: 'synthetic',
    );
    final repo = SupabaseManualClassRepository(client);

    // Listar: filtra dueño y source=manual.
    final listed = await repo.getManualClasses();
    expect(listed.single.id, blockId);
    expect(last.url.path, endsWith('/schedule_blocks'));
    expect(last.url.queryParameters['source'], 'eq.manual');
    expect(last.url.queryParameters['user_id'], 'eq.$userId');

    // Crear: source y user_id los pone el repositorio.
    final created = await repo.createManualClass(draft());
    expect(created.id, blockId);
    final body = jsonDecode(last.body) as Map<String, dynamic>;
    expect(body['source'], 'manual');
    expect(body['user_id'], userId);
    expect(body['valid_from'], '2027-02-01');
    expect(body['subject_id'], subjectId);

    // Editar: nunca cambia source ni user_id y solo alcanza filas manuales.
    expect((await repo.updateManualClass(draft(id: blockId))).id, blockId);
    expect(last.method, 'PATCH');
    expect(last.url.queryParameters['source'], 'eq.manual');
    expect(last.url.queryParameters['id'], 'eq.$blockId');
    final patch = jsonDecode(last.body) as Map<String, dynamic>;
    expect(patch.containsKey('source'), isFalse);
    expect(patch.containsKey('user_id'), isFalse);

    // Eliminar: solo filas manuales.
    await repo.deleteManualClass(blockId);
    expect(last.method, 'DELETE');
    expect(last.url.queryParameters['source'], 'eq.manual');

    // Sin id no se envía nada.
    await expectLater(
      repo.updateManualClass(draft()),
      throwsA(isA<ManualClassAccessDenied>()),
    );

    // 0 filas afectadas (ajena, importada del PDF o inexistente).
    failure = 'empty';
    await expectLater(
      repo.updateManualClass(draft(id: blockId)),
      throwsA(isA<ManualClassAccessDenied>()),
    );
    await expectLater(
      repo.deleteManualClass(blockId),
      throwsA(isA<ManualClassAccessDenied>()),
    );

    failure = '23503';
    await expectLater(
      repo.createManualClass(draft()),
      throwsA(isA<ManualClassSubjectNotFound>()),
    );
    failure = '23514';
    await expectLater(
      repo.updateManualClass(draft(id: blockId)),
      throwsA(
        isA<InvalidManualClass>().having(
          (e) => e.issue,
          'issue',
          ManualClassIssue.rejectedByDatabase,
        ),
      ),
    );
    failure = '42501';
    await expectLater(
      repo.createManualClass(draft()),
      throwsA(isA<ManualClassAccessDenied>()),
    );
    failure = 'network';
    await expectLater(
      repo.getManualClasses(),
      throwsA(isA<ManualClassFailure>()),
    );
  });
}
