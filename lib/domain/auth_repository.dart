class AuthUser {
  final String id;
  const AuthUser(this.id);
}

abstract interface class AuthRepository {
  AuthUser? get currentUser;
  Stream<AuthUser?> get userChanges;
  Future<void> signIn(String email, String password);

  /// True when email confirmation is required before signing in.
  Future<bool> signUp(String email, String password);
  Future<void> signOut();
}

class AuthFailure implements Exception {
  final String message;
  const AuthFailure(this.message);
}
