import 'package:flutter/foundation.dart';

import '../../domain/availability_service.dart';
import '../../domain/models.dart';
import '../../domain/repositories/personal_block_repository.dart';
import '../../domain/schedule_import.dart';

/// Carga independiente de cada fuente; ninguna falla se convierte en tiempo libre.
class WeeklyAgendaController extends ChangeNotifier {
  WeeklyAgendaController({
    required this.classes,
    this.personalBlocks,
    this.availability,
    required this.clock,
  });

  final ScheduleRepository classes;
  final PersonalBlockRepository? personalBlocks;
  final AvailabilityService? availability;
  final DateTime Function() clock;

  bool loading = false;
  bool classesFailed = false;
  bool blocksFailed = false;
  List<ScheduleBlock> classBlocks = const [];
  List<PersonalBlock> personalBlockItems = const [];
  Map<int, AvailabilityResult> availabilityByDay = const {};
  int _generation = 0;
  bool _disposed = false;

  Future<void> load(DateTime monday) async {
    final generation = ++_generation;
    loading = true;
    classesFailed = false;
    blocksFailed = false;
    classBlocks = const [];
    personalBlockItems = const [];
    availabilityByDay = const {};
    notifyListeners();

    // Las vistas se cargan por separado para conservar información válida.
    // El servicio mantiene su propio contrato y consulta sus repositorios por día.
    final classFuture = Future.sync(() => classes.listForWeek(monday))
        .then<(List<ScheduleBlock>?, bool)>(
      (value) => (value, false),
      onError: (Object _) => (null, true),
    );
    final blockFuture = personalBlocks == null
        ? null
        : Future.sync(() => personalBlocks!.getPersonalBlocks())
            .then<(List<PersonalBlock>?, bool)>(
            (value) => (value, false),
            onError: (Object _) => (null, true),
          );
    final now = clock();
    final availabilityFuture = availability == null
        ? null
        : Future.wait([
            for (var i = 0; i < 7; i++)
              availability!
                  .freeSlotsForDay(
                    day: DateTime(monday.year, monday.month, monday.day + i),
                    now: now,
                  )
                  .then<AvailabilityResult>(
                    (value) => value,
                    onError: (Object error) => AvailabilityLoadFailed(
                      AvailabilitySource.preferences,
                      error,
                    ),
                  ),
          ]);

    final (loadedClasses, classError) = await classFuture;
    final (loadedBlocks, blockError) =
        await (blockFuture ?? Future.value((<PersonalBlock>[], false)));
    final results = await availabilityFuture;
    if (_disposed || generation != _generation) return;

    classesFailed = classError;
    blocksFailed = blockError;
    final unique = <String, ScheduleBlock>{};
    for (final block in loadedClasses ?? <ScheduleBlock>[]) {
      unique.putIfAbsent(block.id, () => block);
    }
    classBlocks = unique.values.toList()
      ..sort((a, b) {
        final day = a.weekday.compareTo(b.weekday);
        return day != 0 ? day : a.startMinute.compareTo(b.startMinute);
      });
    personalBlockItems = loadedBlocks ?? const [];
    availabilityByDay = results == null
        ? const {}
        : {
            for (var i = 0; i < 7; i++)
              i + 1: classError
                  ? const AvailabilityLoadFailed(
                      AvailabilitySource.classes,
                      'class view failed',
                    )
                  : blockError
                      ? const AvailabilityLoadFailed(
                          AvailabilitySource.personalBlocks,
                          'block view failed',
                        )
                      : results[i],
          };
    loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
