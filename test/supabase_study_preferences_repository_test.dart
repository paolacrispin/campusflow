import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../lib/data/in_memory_study_preferences_repository.dart';
import '../lib/data/supabase_study_preferences_repository.dart';
import '../lib/domain/repositories/study_preferences_repository.dart';

/// HU-08 / #9 · Repositorio de preferencias con HTTP simulado (sin red).
void main() {
  const userId = '00000000-0000-0000-0000-000000000001';
  final row = {
    'study_start_minute': 540,
    'study_end_minute': 1200,
    'min_session_minutes': 25,
    'buffer_minutes': 10,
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
  const prefs = StudyPreferences(
    startMinute: 540,
    endMinute: 1200,
    minSessionMinutes: 25,
    bufferMinutes: 10,
  );
  final denied = throwsA(isA<StudyPreferencesAccessDenied>());
  final invalid = throwsA(isA<InvalidStudyPreferences>());
  const invalidValues = [
    StudyPreferences(startMinute: -1),
    StudyPreferences(endMinute: 1441),
    StudyPreferences(startMinute: 600, endMinute: 600),
    StudyPreferences(minSessionMinutes: 0),
    StudyPreferences(bufferMinutes: -1),
  ];

  test('mapea filas en ambos sentidos sin user_id', () {
    expect(studyPreferencesToRow(prefs), row);
    final back = studyPreferencesFromRow(row);
    expect(
      [
        back.startMinute,
        back.endMinute,
        back.minSessionMinutes,
        back.bufferMinutes,
      ],
      [540, 1200, 25, 10],
    );
  });

  test('requiere una sesión autenticada', () async {
    final client =
        SupabaseClient('https://synthetic.supabase.co', 'synthetic-key');
    addTearDown(client.dispose);
    final repo = SupabaseStudyPreferencesRepository(client);
    await expectLater(repo.getStudyPreferences(), denied);
    await expectLater(repo.saveStudyPreferences(prefs), denied);
  });

  test('lee, guarda con upsert y mapea errores sin detalles', () async {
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
    final repo = SupabaseStudyPreferencesRepository(client);

    // Leer: acota al dueño.
    final read = await repo.getStudyPreferences();
    expect(read!.minSessionMinutes, 25);
    expect(last.method, 'GET');
    expect(last.url.path, endsWith('/user_preferences'));
    expect(last.url.queryParameters['user_id'], 'eq.$userId');

    // Sin fila: configuración pendiente, nunca valores por defecto.
    failure = 'empty';
    expect(await repo.getStudyPreferences(), isNull);
    failure = null;

    // Guardar: upsert por user_id, que fija el repositorio.
    final saved = await repo.saveStudyPreferences(prefs);
    expect(saved.bufferMinutes, 10);
    expect(last.method, 'POST');
    expect(last.url.queryParameters['on_conflict'], 'user_id');
    expect(last.headers['Prefer'], contains('resolution=merge-duplicates'));
    final body = jsonDecode(last.body) as Map<String, dynamic>;
    expect(body, {...row, 'user_id': userId});

    // Valores inválidos: no se envía nada.
    final before = requests;
    for (final value in invalidValues) {
      await expectLater(repo.saveStudyPreferences(value), invalid);
    }
    expect(requests, before);

    for (final code in ['23514', '23502']) {
      failure = code;
      await expectLater(repo.saveStudyPreferences(prefs), invalid);
    }
    failure = '42501';
    await expectLater(repo.saveStudyPreferences(prefs), denied);
    await expectLater(repo.getStudyPreferences(), denied);
    for (final code in ['network', 'XX000']) {
      failure = code;
      await expectLater(
        repo.getStudyPreferences(),
        throwsA(isA<StudyPreferencesFailure>()),
      );
    }
  });

  test('en memoria: empieza pendiente y valida al guardar', () async {
    final repo = InMemoryStudyPreferencesRepository();
    expect(await repo.getStudyPreferences(), isNull);
    for (final value in invalidValues) {
      await expectLater(repo.saveStudyPreferences(value), invalid);
    }
    expect(await repo.getStudyPreferences(), isNull);
    await repo.saveStudyPreferences(prefs);
    expect((await repo.getStudyPreferences())!.endMinute, 1200);
  });
}
