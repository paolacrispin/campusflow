import '../models.dart';

export '../models.dart' show StudyPreferences;

/// Sin sesión o sesión expirada (RLS oculta las filas ajenas).
class StudyPreferencesAccessDenied implements Exception {
  const StudyPreferencesAccessDenied();
}

/// Los valores no cumplen las reglas de `user_preferences` (o la base los
/// rechazó). La UI decide el texto.
class InvalidStudyPreferences implements Exception {
  const InvalidStudyPreferences();
}

/// Error inesperado (red, servidor). No expone detalles internos.
class StudyPreferencesFailure implements Exception {
  const StudyPreferencesFailure();
}

/// Mismas reglas que los CHECK de `user_preferences` y que
/// `AvailabilityEngine`: `0 <= inicio < fin <= 1440`, sesión mínima > 0 y
/// buffer >= 0.
bool areValidStudyPreferences(StudyPreferences p) =>
    p.startMinute >= 0 &&
    p.endMinute <= 1440 &&
    p.startMinute < p.endMinute &&
    p.minSessionMinutes > 0 &&
    p.bufferMinutes >= 0;

/// HU-08 / #9 · Preferencias de estudio persistidas del usuario autenticado.
///
/// Decisión de la líder (#9): las preferencias salen de datos persistidos,
/// nunca de valores supuestos. Los valores por defecto de la tabla o de
/// [StudyPreferences] **no** cuentan como preferencias del estudiante.
abstract interface class StudyPreferencesRepository {
  /// Preferencias guardadas, o `null` si el estudiante aún no las configuró
  /// (no existe su fila). Nunca devuelve valores por defecto en su lugar.
  Future<StudyPreferences?> getStudyPreferences();

  /// Crea o reemplaza las preferencias del usuario y devuelve lo guardado.
  /// Lanza [InvalidStudyPreferences] sin tocar la red si no son válidas.
  Future<StudyPreferences> saveStudyPreferences(StudyPreferences preferences);
}
