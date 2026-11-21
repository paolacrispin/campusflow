import '../../domain/schedule_import.dart';
import 'import_review_models.dart';

/// HU-04 · Convierte lo confirmado en la revisión (HU-03) al contrato de
/// dominio y lo guarda. No conoce Supabase: recibe un [ScheduleRepository].
///
/// Solo acepta un [ImportReviewResult], que únicamente se obtiene con
/// `ImportReviewController.buildResult()` tras la confirmación explícita.
/// La vigencia la indica el estudiante; no se infiere del PDF ni de la fecha.
class ConfirmImportUseCase {
  ConfirmImportUseCase(this._repository);

  final ScheduleRepository _repository;

  Future<void> call({
    required ImportReviewResult confirmed,
    required DateTime validFrom,
    required DateTime validUntil,
  }) {
    final (subjects, blocks) = toImported(confirmed);
    return _repository.applyConfirmedImport(
      validFrom: validFrom,
      validUntil: validUntil,
      subjects: subjects,
      blocks: blocks,
    );
  }

  static (List<ImportedSubject>, List<ImportedBlock>) toImported(
    ImportReviewResult r,
  ) =>
      (
        [
          for (final s in r.subjects)
            ImportedSubject(
              code: s.courseCode,
              group: s.groupCode,
              name: s.name,
              instructor: s.instructor.isEmpty ? null : s.instructor,
            ),
        ],
        [
          for (final b in r.blocks)
            ImportedBlock(
              code: b.courseCode,
              group: b.groupCode,
              weekday: b.weekday,
              startMinute: b.startMinute,
              endMinute: b.endMinute,
              room: b.room.isEmpty ? null : b.room,
            ),
        ],
      );
}
