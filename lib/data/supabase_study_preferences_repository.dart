import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/repositories/study_preferences_repository.dart';

const _table = 'user_preferences';
const _columns =
    'study_start_minute, study_end_minute, min_session_minutes, buffer_minutes';

/// Columnas editables. Puro: se prueba sin red. `user_id` lo fija el
/// repositorio, nunca el llamador.
Map<String, dynamic> studyPreferencesToRow(StudyPreferences p) => {
      'study_start_minute': p.startMinute,
      'study_end_minute': p.endMinute,
      'min_session_minutes': p.minSessionMinutes,
      'buffer_minutes': p.bufferMinutes,
    };

/// Fila de `user_preferences` → [StudyPreferences]. Puro: se prueba sin red.
StudyPreferences studyPreferencesFromRow(Map<String, dynamic> row) =>
    StudyPreferences(
      startMinute: (row['study_start_minute'] as num).toInt(),
      endMinute: (row['study_end_minute'] as num).toInt(),
      minSessionMinutes: (row['min_session_minutes'] as num).toInt(),
      bufferMinutes: (row['buffer_minutes'] as num).toInt(),
    );

/// Adaptador Supabase de [StudyPreferencesRepository] sobre `user_preferences`
/// (una fila por usuario). RLS (`user_preferences_own`) es la autoridad de
/// acceso; el filtro por `user_id` solo acota. Sin migración nueva.
class SupabaseStudyPreferencesRepository implements StudyPreferencesRepository {
  final SupabaseClient _client;
  SupabaseStudyPreferencesRepository(this._client);

  String get _userId {
    final session = _client.auth.currentSession;
    if (session == null || session.isExpired) {
      throw const StudyPreferencesAccessDenied();
    }
    return session.user.id;
  }

  Never _throwSafe(Object error) {
    if (error is StudyPreferencesAccessDenied ||
        error is InvalidStudyPreferences) {
      throw error;
    }
    if (error is PostgrestException) {
      switch (error.code) {
        case '23514': // CHECK de la tabla.
        case '23502': // NOT NULL.
          throw const InvalidStudyPreferences();
        case '42501':
        case 'PGRST301':
        case '401':
        case '403':
          throw const StudyPreferencesAccessDenied();
      }
    }
    throw const StudyPreferencesFailure();
  }

  @override
  Future<StudyPreferences?> getStudyPreferences() async {
    final userId = _userId;
    try {
      final rows = await _client
          .from(_table)
          .select(_columns)
          .eq('user_id', userId)
          .limit(1);
      return rows.isEmpty ? null : studyPreferencesFromRow(rows.first);
    } catch (error) {
      _throwSafe(error);
    }
  }

  @override
  Future<StudyPreferences> saveStudyPreferences(
    StudyPreferences preferences,
  ) async {
    final userId = _userId;
    if (!areValidStudyPreferences(preferences)) {
      throw const InvalidStudyPreferences();
    }
    try {
      final rows = await _client.from(_table).upsert(
        {...studyPreferencesToRow(preferences), 'user_id': userId},
        onConflict: 'user_id',
      ).select(_columns);
      if (rows.isEmpty) throw const StudyPreferencesAccessDenied();
      return studyPreferencesFromRow(rows.first);
    } catch (error) {
      _throwSafe(error);
    }
  }
}
