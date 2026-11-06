import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:dabe_student_planner/data/supabase_auth_repository.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart'
    show AuthFailure;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('SDK persiste sesión, restaura al reiniciar y borra al salir', () async {
    SharedPreferences.setMockInitialValues({});
    const id = '00000000-0000-0000-0000-000000000001';
    String part(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    final token = '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({
          'sub': id,
          'exp': 4102444800,
          'role': 'authenticated',
        })}.synthetic';
    final payload = {
      'access_token': token,
      'refresh_token': 'synthetic-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': id,
        'aud': 'authenticated',
        'email': 'student@example.test',
        'app_metadata': {},
        'user_metadata': {},
        'created_at': '2026-01-01T00:00:00Z',
      },
    };
    bool invalid = false;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/logout')) return http.Response('{}', 200);
      if (request.url.path.endsWith('/signup'))
        return http.Response(jsonEncode(payload['user']), 200);
      if (invalid)
        return http.Response(
          jsonEncode({
            'msg': 'private raw detail',
            'error_code': 'invalid_credentials',
          }),
          400,
        );
      return http.Response(jsonEncode(payload), 200);
    });
    Future<Supabase> start() => Supabase.initialize(
          url: 'https://synthetic.supabase.co',
          publishableKey: 'sb_publishable_synthetic',
          httpClient: client,
          debug: false,
          authOptions: const FlutterAuthClientOptions(
            autoRefreshToken: false,
            detectSessionInUri: false,
          ),
        );
    var sdk = await start();
    var repo = SupabaseAuthRepository(sdk.client);
    expect(repo.currentUser, isNull);
    expect(
      await repo.signUp('student@example.test', 'synthetic-password'),
      isTrue,
    );
    expect(repo.currentUser, isNull);
    await repo.signIn('student@example.test', 'synthetic-password');
    await Future<void>.delayed(Duration.zero);
    expect(repo.currentUser?.id, id);
    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getKeys().any((key) => key.endsWith('auth-token')),
      isTrue,
    );
    await sdk.dispose();
    sdk = await start();
    // Let the SDK finish its asynchronous startup recovery before user actions.
    await Future<void>.delayed(Duration.zero);
    repo = SupabaseAuthRepository(sdk.client);
    expect(repo.currentUser?.id, id);
    await repo.signOut();
    await Future<void>.delayed(Duration.zero);
    expect(repo.currentUser, isNull);
    expect(
      preferences.getKeys().any((key) => key.endsWith('auth-token')),
      isFalse,
    );
    invalid = true;
    await expectLater(
      repo.signIn('student@example.test', 'bad'),
      throwsA(
        isA<AuthFailure>().having(
          (e) => e.message,
          'message',
          'Correo o contraseña incorrectos.',
        ),
      ),
    );
    await sdk.dispose();
    sdk = await start();
    expect(SupabaseAuthRepository(sdk.client).currentUser, isNull);
    await sdk.dispose();
  });
}
