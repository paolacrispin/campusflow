import 'package:flutter/foundation.dart';

import '../../domain/repositories/study_preferences_repository.dart';

class StudyPreferencesController extends ChangeNotifier {
  StudyPreferencesController(this.repository, {required this.isSessionCurrent});

  final StudyPreferencesRepository repository;
  final bool Function() isSessionCurrent;
  StudyPreferences? preferences;
  bool loading = false;
  bool saving = false;
  bool loadFailed = false;
  String? error;
  bool _disposed = false;

  bool get _isCurrent => !_disposed && isSessionCurrent();

  Future<void> load() async {
    if (!_isCurrent || loading || saving) return;
    loading = true;
    loadFailed = false;
    error = null;
    notifyListeners();
    try {
      final loaded = await repository.getStudyPreferences();
      if (_isCurrent) preferences = loaded;
    } catch (_) {
      if (!_isCurrent) return;
      loadFailed = true;
      error = 'No se pudieron cargar tus preferencias. Intenta de nuevo.';
    } finally {
      if (_isCurrent) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> save(StudyPreferences value) async {
    if (!_isCurrent || loading || saving) return false;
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
      if (!_isCurrent) return false;
      preferences = saved;
      return true;
    } catch (failure) {
      if (!_isCurrent) return false;
      error = switch (failure) {
        InvalidStudyPreferences() => 'Revisa los valores de tus preferencias.',
        StudyPreferencesAccessDenied() =>
          'Tu sesión ha terminado. Vuelve a iniciar sesión.',
        _ => 'No se pudieron guardar tus preferencias. Intenta de nuevo.',
      };
      return false;
    } finally {
      if (_isCurrent) {
        saving = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
