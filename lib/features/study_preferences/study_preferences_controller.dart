import 'package:flutter/foundation.dart';

import '../../domain/repositories/study_preferences_repository.dart';

class StudyPreferencesController extends ChangeNotifier {
  StudyPreferencesController(this.repository);

  final StudyPreferencesRepository repository;
  StudyPreferences? preferences;
  bool loading = false;
  bool saving = false;
  bool loadFailed = false;
  String? error;
  bool _disposed = false;

  Future<void> load() async {
    if (loading || saving) return;
    loading = true;
    loadFailed = false;
    error = null;
    notifyListeners();
    try {
      preferences = await repository.getStudyPreferences();
    } catch (_) {
      loadFailed = true;
      error = 'No se pudieron cargar tus preferencias. Intenta de nuevo.';
    } finally {
      loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> save(StudyPreferences value) async {
    if (loading || saving) return false;
    if (!areValidStudyPreferences(value)) {
      error = 'Revisa los valores de tus preferencias.';
      notifyListeners();
      return false;
    }
    saving = true;
    error = null;
    notifyListeners();
    try {
      final saved = await repository.saveStudyPreferences(value);
      if (_disposed) return false;
      preferences = saved;
      return true;
    } on InvalidStudyPreferences {
      error = 'Revisa los valores de tus preferencias.';
      return false;
    } on StudyPreferencesAccessDenied {
      error = 'Tu sesión ha terminado. Vuelve a iniciar sesión.';
      return false;
    } catch (_) {
      error = 'No se pudieron guardar tus preferencias. Intenta de nuevo.';
      return false;
    } finally {
      saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
