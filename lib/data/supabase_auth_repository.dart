import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;
import '../domain/auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  final SupabaseClient client;
  SupabaseAuthRepository(this.client);

  AuthUser? _user(Session? session) =>
      session == null || session.isExpired ? null : AuthUser(session.user.id);

  @override
  AuthUser? get currentUser => _user(client.auth.currentSession);
  @override
  Stream<AuthUser?> get userChanges =>
      client.auth.onAuthStateChange.map((state) => _user(state.session));

  Future<T> _request<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on AuthException catch (error) {
      final message = switch (error.code) {
        'invalid_credentials' => 'Correo o contraseña incorrectos.',
        'email_not_confirmed' => 'Confirma tu correo antes de ingresar.',
        'weak_password' =>
          'La contraseña no cumple los requisitos de seguridad.',
        'over_request_rate_limit' ||
        'over_email_send_rate_limit' =>
          'Demasiados intentos. Espera un momento y vuelve a intentar.',
        _ =>
          'No se pudo completar la solicitud. Revisa los datos e intenta de nuevo.',
      };
      throw AuthFailure(message);
    } catch (_) {
      throw const AuthFailure(
        'No se pudo conectar. Revisa tu conexión e intenta de nuevo.',
      );
    }
  }

  @override
  Future<void> signIn(String email, String password) => _request(() async {
        await client.auth.signInWithPassword(email: email, password: password);
      });
  @override
  Future<bool> signUp(String email, String password) => _request(() async {
        final response = await client.auth.signUp(
          email: email,
          password: password,
          emailRedirectTo: Uri.base.replace(query: '', fragment: '').toString(),
        );
        return response.session == null;
      });
  @override
  Future<void> signOut() =>
      _request(() => client.auth.signOut(scope: SignOutScope.local));
}
