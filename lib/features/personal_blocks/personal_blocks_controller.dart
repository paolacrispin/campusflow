import 'package:flutter/foundation.dart';

import '../../domain/repositories/personal_block_repository.dart';

class PersonalBlocksController extends ChangeNotifier {
  PersonalBlocksController(this.repository);

  final PersonalBlockRepository repository;
  List<PersonalBlock> blocks = [];
  bool loading = false;
  bool busy = false;
  String? error;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      blocks = await repository.getPersonalBlocks();
    } catch (_) {
      error = 'No se pudieron cargar los bloqueos. Inténtalo de nuevo.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<bool> save(PersonalBlock block, {required bool editing}) async {
    if (busy) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      if (editing) {
        await repository.updatePersonalBlock(block);
      } else {
        await repository.createPersonalBlock(block);
      }
      await load();
      return error == null;
    } catch (failure) {
      error = messageForPersonalBlockFailure(failure);
      notifyListeners();
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> delete(String id) async {
    if (busy) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await repository.deletePersonalBlock(id);
      await load();
      return error == null;
    } catch (failure) {
      error = messageForPersonalBlockFailure(failure);
      notifyListeners();
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}

String messageForPersonalBlockFailure(Object failure) {
  if (failure is InvalidPersonalBlock) {
    return switch (failure.issue) {
      PersonalBlockIssue.missingTitle => 'Escribe un título.',
      PersonalBlockIssue.invalidWeekday => 'Selecciona un día válido.',
      PersonalBlockIssue.invalidTimeRange =>
        'La hora de fin debe ser posterior a la de inicio.',
      PersonalBlockIssue.invalidValidity =>
        'La fecha de fin debe ser igual o posterior a la de inicio.',
      PersonalBlockIssue.rejectedByDatabase =>
        'Revisa los datos del bloqueo e inténtalo de nuevo.',
    };
  }
  if (failure is PersonalBlockAccessDenied) {
    return 'No tienes acceso a este bloqueo. Actualiza la página o vuelve a iniciar sesión.';
  }
  return 'No se pudo guardar el cambio. Inténtalo de nuevo.';
}
