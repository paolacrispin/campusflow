import 'availability_engine.dart';
import 'models.dart';
import 'repositories/personal_block_repository.dart';
import 'repositories/study_preferences_repository.dart';
import 'schedule_import.dart';

/// Origen de los datos cuya carga falló.
enum AvailabilitySource { preferences, classes, personalBlocks }

/// Resultado de [AvailabilityService.freeSlotsForDay]. La UI decide el texto.
sealed class AvailabilityResult {
  const AvailabilityResult();
}

/// Datos cargados. [slots] puede estar vacío: el día no tiene tiempo libre
/// (no es un error).
final class AvailabilityReady extends AvailabilityResult {
  final List<FreeSlot> slots;
  final StudyPreferences preferences;
  const AvailabilityReady(this.slots, this.preferences);
}

/// El estudiante no configuró sus preferencias de estudio. No se calculan
/// huecos con valores supuestos (decisión de la líder, #9).
final class AvailabilityNeedsPreferences extends AvailabilityResult {
  const AvailabilityNeedsPreferences();
}

/// No se pudo cargar [source]. No se ofrecen huecos: la falta de datos por
/// un fallo no se interpreta como tiempo libre. [error] es para registro
/// interno; no mostrarlo al estudiante.
final class AvailabilityLoadFailed extends AvailabilityResult {
  final AvailabilitySource source;
  final Object error;
  const AvailabilityLoadFailed(this.source, this.error);
}

/// HU-08 / #9 · Espacios libres del usuario autenticado para un día.
///
/// Carga preferencias, clases académicas (PDF y manuales, con
/// `ScheduleRepository.listForWeek`) y bloqueos personales (mediante el
/// adaptador aprobado `PersonalBlock.toScheduleBlock()`, #8) y llama a
/// [AvailabilityEngine] sin cambiar su algoritmo ni su firma. Vigencias,
/// superposiciones, buffer y sesión mínima los resuelve el motor.
class AvailabilityService {
  final StudyPreferencesRepository preferences;
  final ScheduleRepository classes;
  final PersonalBlockRepository personalBlocks;

  const AvailabilityService({
    required this.preferences,
    required this.classes,
    required this.personalBlocks,
  });

  /// [day] y [now] deben ser fechas locales. [now] se inyecta (reloj del
  /// llamador); `AvailabilityEngine` usa sus campos de hora para recortar el
  /// día. Si el reloj está en UTC, el llamador debe usar `now.toLocal()`.
  Future<AvailabilityResult> freeSlotsForDay({
    required DateTime day,
    required DateTime now,
  }) async {
    final StudyPreferences? studyPreferences;
    try {
      studyPreferences = await preferences.getStudyPreferences();
    } catch (error) {
      return AvailabilityLoadFailed(AvailabilitySource.preferences, error);
    }
    if (studyPreferences == null) return const AvailabilityNeedsPreferences();

    final List<ScheduleBlock> classBlocks;
    try {
      classBlocks = await classes.listForWeek(day);
    } catch (error) {
      return AvailabilityLoadFailed(AvailabilitySource.classes, error);
    }

    final List<PersonalBlock> blocks;
    try {
      blocks = await personalBlocks.getPersonalBlocks();
    } catch (error) {
      return AvailabilityLoadFailed(AvailabilitySource.personalBlocks, error);
    }

    final busy = [
      ...classBlocks,
      for (final block in blocks) block.toScheduleBlock(),
    ];
    return AvailabilityReady(
      AvailabilityEngine.calculate(
        day: day,
        now: now,
        schedule: busy,
        preferences: studyPreferences,
      ),
      studyPreferences,
    );
  }
}
