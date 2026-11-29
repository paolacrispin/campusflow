import 'package:flutter/foundation.dart';

import '../../domain/recommendation_service.dart';

/// Estado de Hoy. Cada lectura usa un reloj local nuevo y descarta respuestas
/// de una lectura anterior o de una pantalla que ya se cerró.
class RecommendationsController extends ChangeNotifier {
  RecommendationsController(this.service, {required this.clock});

  final RecommendationService service;
  final DateTime Function() clock;
  RecommendationResult? result;
  DateTime? day;
  bool loading = false;
  int _generation = 0;
  bool _disposed = false;

  Future<void> load() async {
    final generation = ++_generation;
    final now = clock().toLocal();
    final localDay = DateTime(now.year, now.month, now.day);
    day = localDay;
    result = null;
    loading = true;
    notifyListeners();
    RecommendationResult next;
    try {
      next = await service.nextForDay(day: localDay, now: now);
    } catch (error) {
      next = RecommendationLoadFailed(RecommendationSource.tasks, error);
    }
    if (_disposed || generation != _generation) return;
    // Una lectura que cruzó medianoche ya no representa la fecha vigente.
    final current = clock().toLocal();
    if (current.year != localDay.year ||
        current.month != localDay.month ||
        current.day != localDay.day) {
      await load();
      return;
    }
    result = next;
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
