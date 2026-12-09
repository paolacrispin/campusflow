import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/models/subject.dart';
import '../../domain/repositories/subject_repository.dart';
import '../../domain/repositories/task_repository.dart';

class SubjectsController extends ChangeNotifier {
  SubjectsController(
    this.repository, {
    required this.tasks,
    required this.isSessionCurrent,
  });

  final SubjectRepository repository;
  final TaskRepository tasks;
  final bool Function() isSessionCurrent;

  List<Subject> subjects = const [];
  bool loading = false;
  bool loadFailed = false;
  bool taskLoadFailed = false;
  bool busy = false;
  String? error;

  Map<String, int>? _pendingBySubject;
  int _loadGeneration = 0;
  bool _disposed = false;

  bool get isCurrent => !_disposed && isSessionCurrent();
  bool get loadingCounts => _pendingBySubject == null && !taskLoadFailed;

  int? pendingCount(String subjectId) {
    final counts = _pendingBySubject;
    return counts == null ? null : counts[subjectId] ?? 0;
  }

  bool _canApply(int generation) => isCurrent && generation == _loadGeneration;

  Future<void> load() async {
    if (!isCurrent) return;
    final generation = ++_loadGeneration;
    loading = true;
    loadFailed = false;
    taskLoadFailed = false;
    _pendingBySubject = null;
    notifyListeners();

    try {
      final loaded = await repository.getSubjects();
      if (!_canApply(generation)) return;
      subjects = loaded;
    } catch (_) {
      if (!_canApply(generation)) return;
      subjects = const [];
      loadFailed = true;
    }
    loading = false;
    notifyListeners();

    if (subjects.isNotEmpty) await _loadTaskCounts(generation);
  }

  Future<void> _loadTaskCounts(int generation) async {
    if (!_canApply(generation)) return;
    try {
      final items = await tasks.getTasks();
      if (!_canApply(generation)) return;

      final counts = <String, int>{};
      for (final task in items) {
        final id = task.subjectId;
        if (id != null && !task.isCompleted) {
          counts.update(id, (count) => count + 1, ifAbsent: () => 1);
        }
      }
      _pendingBySubject = counts;
    } catch (_) {
      if (!_canApply(generation)) return;
      taskLoadFailed = true;
    }
    notifyListeners();
  }

  Future<bool> save(Subject subject, {required bool editing}) =>
      _change(() async {
        if (editing) {
          await repository.updateSubject(subject);
        } else {
          await repository.createSubject(subject);
        }
      });

  Future<bool> delete(Subject subject) =>
      _change(() => repository.deleteSubject(subject.id));

  Future<bool> _change(Future<void> Function() operation) async {
    if (!isCurrent || busy || loading) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await operation();
      if (!isCurrent) return false;
      // A refresh failure is a read error. The write has already succeeded.
      unawaited(load());
      return true;
    } catch (failure) {
      if (!isCurrent) return false;
      error = switch (failure) {
        SubjectConflict() => 'Ya existe una materia con ese código y grupo.',
        SubjectInUse() =>
          'Esta materia tiene tareas o bloques de horario vinculados. Las tareas eliminadas también conservan su vínculo.',
        SubjectAccessDenied() =>
          'No tienes permiso para modificar esta materia.',
        _ => 'No se pudo guardar el cambio. Intenta de nuevo.',
      };
      return false;
    } finally {
      if (isCurrent) {
        busy = false;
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
