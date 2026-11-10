import 'package:flutter/foundation.dart';
import '../../domain/models/subject.dart';
import '../../domain/repositories/subject_repository.dart';

class SubjectsController extends ChangeNotifier {
  final SubjectRepository repository;
  SubjectsController(this.repository);

  List<Subject> subjects = [];
  bool loading = false;
  bool busy = false;
  String? error;
  bool loadFailed = false;

  Future<void> load() async {
    loading = true;
    error = null;
    loadFailed = false;
    notifyListeners();
    try {
      subjects = await repository.getSubjects();
    } catch (_) {
      error = 'No se pudieron cargar las materias.';
      loadFailed = true;
    } finally {
      loading = false;
      notifyListeners();
    }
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
    if (busy) return false;
    busy = true;
    error = null;
    loadFailed = false;
    notifyListeners();
    try {
      await operation();
      subjects = await repository.getSubjects();
      return true;
    } on SubjectConflict {
      error = 'Ya existe una materia con ese código y grupo.';
      return false;
    } on SubjectInUse {
      error = 'Esta materia tiene tareas o bloques de horario vinculados.';
      return false;
    } on SubjectAccessDenied {
      error = 'No tienes permiso para modificar esta materia.';
      return false;
    } catch (_) {
      error = 'No se pudo guardar el cambio. Intenta de nuevo.';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
