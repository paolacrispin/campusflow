import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../lib/data/supabase_subject_repository.dart';
import '../lib/domain/models/subject.dart';
import '../lib/domain/repositories/subject_repository.dart';

void main() {
  const userId = '00000000-0000-0000-0000-000000000001';
  const subjectId = '00000000-0000-0000-0000-000000000002';
  final row = {
    'id': subjectId,
    'user_id': userId,
    'course_code': 'MAT101',
    'group_code': 'A',
    'name': 'Matemática',
    'instructor': null,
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

  test('requiere una sesión autenticada', () async {
    final client =
        SupabaseClient('https://synthetic.supabase.co', 'synthetic-key');
    addTearDown(client.dispose);
    expect(
      SupabaseSubjectRepository(client).getSubjects(),
      throwsA(isA<SubjectAccessDenied>()),
    );
  });

  test('mapea CRUD, dueño y errores de Supabase sin filtrar detalles',
      () async {
    String? failure;
    String? lastBody;
    final httpClient = MockClient((request) async {
      if (request.url.path.endsWith('/token')) {
        return http.Response(
          jsonEncode(authPayload),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      lastBody = request.body;
      if (failure == 'network')
        throw const SocketException('private network detail');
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
    final repo = SupabaseSubjectRepository(client);
    expect((await repo.getSubjects()).single.name, 'Matemática');
    final draft = Subject(
      id: '',
      userId: 'forged-user',
      courseCode: 'MAT101',
      groupCode: 'A',
      name: 'Matemática',
    );
    expect((await repo.createSubject(draft)).id, subjectId);
    expect(jsonDecode(lastBody!)['user_id'], userId);
    expect(
      (await repo.updateSubject(
        Subject(
          id: subjectId,
          userId: userId,
          courseCode: 'MAT101',
          groupCode: 'A',
          name: 'Matemática',
        ),
      ))
          .id,
      subjectId,
    );
    await repo.deleteSubject(subjectId);

    failure = 'empty';
    await expectLater(
      repo.updateSubject(
        Subject(
          id: subjectId,
          userId: userId,
          courseCode: 'MAT101',
          groupCode: 'A',
          name: 'Matemática',
        ),
      ),
      throwsA(isA<SubjectAccessDenied>()),
    );
    await expectLater(
      repo.deleteSubject(subjectId),
      throwsA(isA<SubjectAccessDenied>()),
    );

    failure = '23505';
    await expectLater(
      repo.createSubject(draft),
      throwsA(isA<SubjectConflict>()),
    );
    failure = '23503';
    await expectLater(
      repo.deleteSubject(subjectId),
      throwsA(isA<SubjectInUse>()),
    );
    failure = '42501';
    await expectLater(
      repo.updateSubject(
        Subject(
          id: subjectId,
          userId: userId,
          courseCode: 'MAT101',
          groupCode: 'A',
          name: 'Matemática',
        ),
      ),
      throwsA(isA<SubjectAccessDenied>()),
    );
    failure = 'network';
    await expectLater(repo.getSubjects(), throwsA(isA<SubjectFailure>()));
  });
}
