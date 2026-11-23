import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/supabase_personal_block_repository.dart';
import '../lib/domain/repositories/personal_block_repository.dart';

void main() {
  const userId = '00000000-0000-0000-0000-000000000001';
  const blockId = '00000000-0000-0000-0000-000000000003';
  final row = {
    'id': blockId,
    'title': 'Gimnasio',
    'weekday': 2,
    'start_minute': 450,
    'end_minute': 540,
    'valid_from': '2027-02-01',
    'valid_until': '2027-06-30',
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
  PersonalBlock draft({String id = ''}) => PersonalBlock(
        id: id,
        title: 'Gimnasio',
        weekday: 2,
        startMinute: 450,
        endMinute: 540,
        validFrom: DateTime(2027, 2, 1),
        validUntil: DateTime(2027, 6, 30),
      );
  final denied = throwsA(isA<PersonalBlockAccessDenied>());

  test('requiere una sesión autenticada', () async {
    final client =
        SupabaseClient('https://synthetic.supabase.co', 'synthetic-key');
    addTearDown(client.dispose);
    final repo = SupabasePersonalBlockRepository(client);
    await expectLater(repo.getPersonalBlocks(), denied);
    await expectLater(repo.createPersonalBlock(draft()), denied);
    await expectLater(repo.updatePersonalBlock(draft(id: blockId)), denied);
    await expectLater(repo.deletePersonalBlock(blockId), denied);
  });

  test('CRUD fija dueño y mapea errores sin detalles', () async {
    String? failure;
    var requests = 0;
    late http.Request last;
    final httpClient = MockClient((request) async {
      http.Response json(Object body, [int status = 200]) => http.Response(
            jsonEncode(body),
            status,
            headers: {'content-type': 'application/json'},
            request: request,
          );
      if (request.url.path.endsWith('/token')) return json(authPayload);
      last = request;
      requests++;
      if (failure == 'network') {
        throw const SocketException('private network detail');
      }
      if (failure != null && failure != 'empty') {
        return json(
          {'code': failure, 'message': 'private SQL detail'},
          failure == '42501' ? 403 : 409,
        );
      }
      if (request.method == 'POST') return json(row);
      return json(failure == 'empty' ? <Map<String, dynamic>>[] : [row]);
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
    final repo = SupabasePersonalBlockRepository(client);

    // Listar: acota al dueño y ordena ascendente por día y hora.
    expect((await repo.getPersonalBlocks()).single.id, blockId);
    expect(last.url.path, endsWith('/personal_blocks'));
    expect(last.url.queryParameters['user_id'], 'eq.$userId');
    expect(
      last.url.queryParameters['order'],
      'weekday.asc.nullslast,start_minute.asc.nullslast',
    );

    // Crear: user_id lo pone el repositorio; el id del llamador se ignora.
    expect((await repo.createPersonalBlock(draft(id: 'otro'))).id, blockId);
    final body = jsonDecode(last.body) as Map<String, dynamic>;
    expect(body['user_id'], userId);
    expect(body['title'], 'Gimnasio');
    expect(body['valid_from'], '2027-02-01');
    expect(body.containsKey('id'), isFalse);

    // Editar: nunca cambia user_id y solo alcanza la fila propia.
    expect((await repo.updatePersonalBlock(draft(id: blockId))).id, blockId);
    expect(last.method, 'PATCH');
    expect(last.url.queryParameters['id'], 'eq.$blockId');
    expect(last.url.queryParameters['user_id'], 'eq.$userId');
    final patch = jsonDecode(last.body) as Map<String, dynamic>;
    expect(patch.containsKey('user_id'), isFalse);

    // Eliminar.
    await repo.deletePersonalBlock(blockId);
    expect(last.method, 'DELETE');
    expect(last.url.queryParameters['id'], 'eq.$blockId');
    expect(last.url.queryParameters['user_id'], 'eq.$userId');

    // Sin id no se envía nada.
    final before = requests;
    await expectLater(repo.updatePersonalBlock(draft()), denied);
    await expectLater(repo.deletePersonalBlock('  '), denied);
    expect(requests, before);

    // 0 filas afectadas (ajena o inexistente).
    failure = 'empty';
    await expectLater(repo.updatePersonalBlock(draft(id: blockId)), denied);
    await expectLater(repo.deletePersonalBlock(blockId), denied);

    for (final code in ['23514', '23502']) {
      failure = code;
      await expectLater(
        repo.createPersonalBlock(draft()),
        throwsA(
          isA<InvalidPersonalBlock>().having(
            (e) => e.issue,
            'issue',
            PersonalBlockIssue.rejectedByDatabase,
          ),
        ),
      );
    }
    failure = '42501';
    await expectLater(repo.createPersonalBlock(draft()), denied);
    failure = '22P02';
    await expectLater(repo.deletePersonalBlock('no-uuid'), denied);
    for (final code in ['network', 'XX000']) {
      failure = code;
      await expectLater(
        repo.getPersonalBlocks(),
        throwsA(isA<PersonalBlockFailure>()),
      );
    }
  });
}
