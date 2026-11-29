import '../domain/repositories/study_preferences_repository.dart';

/// Adaptador temporal para desarrollar la UI sin Supabase. Empieza sin
/// preferencias (configuración pendiente) salvo que se indiquen.
class InMemoryStudyPreferencesRepository implements StudyPreferencesRepository {
  StudyPreferences? _preferences;

  InMemoryStudyPreferencesRepository([this._preferences]);

  @override
  Future<StudyPreferences?> getStudyPreferences() async => _preferences;

  @override
  Future<StudyPreferences> saveStudyPreferences(
    StudyPreferences preferences,
  ) async {
    if (!areValidStudyPreferences(preferences)) {
      throw const InvalidStudyPreferences();
    }
    return _preferences = preferences;
  }
}
