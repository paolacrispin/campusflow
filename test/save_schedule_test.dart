import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../lib/data/supabase_schedule_repository.dart';
import '../lib/features/schedule/upsa_pdf_parser.dart';

void main() {
  test('guarda materias y reemplaza solo bloques PDF del usuario', () async {
    const userId = '00000000-0000-0000-0000-000000000001';
    const subjectId = '00000000-0000-0000-0000-000000000002';
    String encode(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    final token = '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode({
          'sub': userId,
          'exp': 4102444800,
          'role': 'authenticated',
        })}.synthetic';
    final subjects = <Map<String, dynamic>>[];
    final blocks = <Map<String, dynamic>>[
      {'id': 'old-pdf', 'source': 'pdf_upsa', 'user_id': userId},
      {'id': 'manual', 'source': 'manual', 'user_id': userId},
    ];
    var deletedPdfBlocks = false;
    final httpClient = MockClient((request) async {
      if (request.url.path.endsWith('/token')) {
        return http.Response(
          jsonEncode({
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
          }),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      if (request.url.path.endsWith('/subjects')) {
        if (request.method == 'POST') {
          final row = {
            ...jsonDecode(request.body) as Map<String, dynamic>,
            'id': subjectId,
          };
          subjects.add(row);
          return http.Response(
            jsonEncode(row),
            201,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        return http.Response(
          jsonEncode(subjects),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      if (request.url.path.endsWith('/schedule_blocks')) {
        if (request.method == 'DELETE') {
          deletedPdfBlocks =
              request.url.queryParameters['source'] == 'eq.pdf_upsa' &&
                  request.url.queryParameters['user_id'] == 'eq.$userId';
          if (deletedPdfBlocks) {
            blocks.removeWhere((row) => row['source'] == 'pdf_upsa');
          }
          return http.Response('', 204, request: request);
        }
        if (request.method == 'POST') {
          blocks.addAll(
            (jsonDecode(request.body) as List<dynamic>)
                .cast<Map<String, dynamic>>(),
          );
          return http.Response('', 201, request: request);
        }
        return http.Response(
          jsonEncode(blocks),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      throw StateError('Unexpected local mock request');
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

    final repo = SupabaseScheduleRepository(client);
    await repo.saveScheduleResult(
      UpsaScheduleResult(
        subjects: [
          ParsedSubject(
            courseCode: 'MAT101',
            groupCode: 'A',
            name: 'Materia sintética',
          ),
        ],
        blocks: [
          ParsedBlock(
            courseCode: 'MAT101',
            groupCode: 'A',
            weekday: 1,
            startMinute: 480,
            endMinute: 540,
            room: 'Aula sintética',
          ),
        ],
      ),
    );

    expect(deletedPdfBlocks, isTrue);
    expect((await repo.getSubjects()).single['name'], 'Materia sintética');
    final savedBlocks = await repo.getScheduleBlocks();
    expect(savedBlocks.length, 2);
    expect(savedBlocks.any((row) => row['id'] == 'old-pdf'), isFalse);
    expect(savedBlocks.any((row) => row['id'] == 'manual'), isTrue);
    final pdfBlock =
        savedBlocks.singleWhere((row) => row['source'] == 'pdf_upsa');
    expect(pdfBlock['subject_id'], subjectId);
    expect(pdfBlock['user_id'], userId);
    expect(pdfBlock['weekday'], 1);
    expect(pdfBlock['start_minute'], 480);
    expect(pdfBlock['end_minute'], 540);
  });
}
