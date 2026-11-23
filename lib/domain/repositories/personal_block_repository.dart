import '../models/personal_block.dart';

export '../models/personal_block.dart'
    show PersonalBlock, InvalidPersonalBlock, PersonalBlockIssue;

/// Sin sesión, sesión expirada, o la fila no existe / no es del usuario
/// (RLS la oculta, así que no se distingue a propósito).
class PersonalBlockAccessDenied implements Exception {
  const PersonalBlockAccessDenied();
}

/// Error inesperado (red, servidor). No expone detalles internos.
class PersonalBlockFailure implements Exception {
  const PersonalBlockFailure();
}

/// HU-07 / #8 · CRUD de bloqueos personales del usuario autenticado.
abstract interface class PersonalBlockRepository {
  /// Bloqueos del usuario, ordenados por día y hora de inicio. Incluye los
  /// que están fuera de vigencia, para que se puedan editar o borrar.
  Future<List<PersonalBlock>> getPersonalBlocks();

  /// Crea el bloqueo; ignora `block.id` y devuelve la fila con su id.
  Future<PersonalBlock> createPersonalBlock(PersonalBlock block);

  /// Reemplaza título, día, horas y vigencia del bloqueo `block.id`.
  Future<PersonalBlock> updatePersonalBlock(PersonalBlock block);

  Future<void> deletePersonalBlock(String id);
}
