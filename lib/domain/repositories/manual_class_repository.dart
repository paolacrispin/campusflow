import '../models/manual_class_block.dart';

export '../models/manual_class_block.dart'
    show ManualClassBlock, InvalidManualClass, ManualClassIssue;

/// Sin sesión, sesión expirada, o la fila no existe / no es del usuario /
/// no es manual (RLS la oculta, así que no se distingue a propósito).
class ManualClassAccessDenied implements Exception {
  const ManualClassAccessDenied();
}

/// La materia indicada no existe o pertenece a otro usuario
/// (FK compuesta `(subject_id, user_id)` → `subjects`).
class ManualClassSubjectNotFound implements Exception {
  const ManualClassSubjectNotFound();
}

/// Error inesperado (red, servidor). No expone detalles internos.
class ManualClassFailure implements Exception {
  const ManualClassFailure();
}

/// HU-15 / #30 · CRUD de clases registradas manualmente.
///
/// Solo opera sobre bloques `source = 'manual'` del usuario autenticado:
/// nunca lista, edita ni borra bloques importados del PDF.
abstract interface class ManualClassRepository {
  /// Clases manuales del usuario, ordenadas por día y hora de inicio.
  Future<List<ManualClassBlock>> getManualClasses();

  /// Crea la clase; ignora `block.id` y devuelve la fila con su id.
  Future<ManualClassBlock> createManualClass(ManualClassBlock block);

  /// Reemplaza día, horas, vigencia, aula y materia de la clase `block.id`.
  Future<ManualClassBlock> updateManualClass(ManualClassBlock block);

  Future<void> deleteManualClass(String id);
}
