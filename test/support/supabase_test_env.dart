import 'dart:io';

/// Credenciales para los tests que hablan con Supabase real.
///
/// Se leen SOLO de variables de entorno; nunca se escriben en el código.
/// Si falta alguna, el test se salta (así CI no falla ni necesita secretos).
///
/// PowerShell:
///   $env:SUPABASE_URL = "https://<proyecto>.supabase.co"
///   $env:SUPABASE_PUBLISHABLE_KEY = "sb_publishable_..."
///   $env:TEST_USER_A_EMAIL = "..."; $env:TEST_USER_A_PASSWORD = "..."
///   $env:TEST_USER_B_EMAIL = "..."; $env:TEST_USER_B_PASSWORD = "..."
class SupabaseTestEnv {
  SupabaseTestEnv._();

  static String? _get(String name) {
    final v = Platform.environment[name]?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  static String get url => _get('SUPABASE_URL')!;
  static String get publishableKey => _get('SUPABASE_PUBLISHABLE_KEY')!;
  static String get emailA => _get('TEST_USER_A_EMAIL')!;
  static String get passwordA => _get('TEST_USER_A_PASSWORD')!;
  static String get emailB => _get('TEST_USER_B_EMAIL')!;
  static String get passwordB => _get('TEST_USER_B_PASSWORD')!;

  /// Devuelve `false` si están todas, o un texto con lo que falta
  /// (para usar directo en `skip:`).
  static Object skipUnless(List<String> names) {
    final missing = names.where((n) => _get(n) == null).toList();
    return missing.isEmpty ? false : 'Faltan variables: ${missing.join(', ')}';
  }

  static const base = ['SUPABASE_URL', 'SUPABASE_PUBLISHABLE_KEY'];
  static const userA = ['TEST_USER_A_EMAIL', 'TEST_USER_A_PASSWORD'];
  static const userB = ['TEST_USER_B_EMAIL', 'TEST_USER_B_PASSWORD'];
}
