import 'package:flutter/foundation.dart';

import '../../domain/repositories/personal_block_repository.dart';

class PersonalBlocksController extends ChangeNotifier {
  PersonalBlocksController(this.repository);

  final PersonalBlockRepository repository;
  List<PersonalBlock> blocks = [];
  bool loading = false;
  bool busy = false;
  String? error;
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> load() async {
    loading = true;
    error = null;
    _notify();
    try {
      blocks = await repository.getPersonalBlocks();
    } catch (_) {
      blocks = [];
      error = 'No se pudieron cargar los bloqueos. Inténtalo de nuevo.';
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<bool> save(PersonalBlock block, {required bool editing}) async {
    if (busy) return false;
    busy = true;
    error = null;
    _notify();
    try {
      final PersonalBlock saved;
      if (editing) {
        saved = await repository.updatePersonalBlock(block);
      } else {
        saved = await repository.createPersonalBlock(block);
      }
      blocks = [...blocks.where((item) => item.id != saved.id), saved]
        ..sort(_compareBlocks);
      return true;
    } catch (failure) {
      error = messageForPersonalBlockFailure(failure);
      _notify();
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<bool> delete(String id) async {
    if (busy) return false;
    busy = true;
    error = null;
    _notify();
    try {
      await repository.deletePersonalBlock(id);
      blocks = blocks.where((block) => block.id != id).toList();
      return true;
    } catch (failure) {
      error = messageForPersonalBlockFailure(failure);
      _notify();
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }
}

int _compareBlocks(PersonalBlock a, PersonalBlock b) {
  final day = a.weekday.compareTo(b.weekday);
  return day != 0 ? day : a.startMinute.compareTo(b.startMinute);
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
