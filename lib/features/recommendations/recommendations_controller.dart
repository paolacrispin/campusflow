import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/models.dart';
import '../../domain/models/recommendation_interaction.dart';
import '../../domain/recommendation_service.dart';
import 'recommendation_decisions_controller.dart';
import 'recommendation_feedback_controller.dart';
import 'today_dashboard_service.dart';

/// Estado de Hoy. Cada lectura usa un reloj local nuevo y descarta respuestas
/// de una lectura anterior o de una pantalla que ya se cerró.
class RecommendationsController extends ChangeNotifier {
  RecommendationsController(
    this.service, {
    required this.clock,
    this.decisions,
    this.feedback,
    this.isSessionCurrent,
  }) {
    if (feedback != null) decisions?.addListener(_syncFeedback);
  }

  final RecommendationService service;
  final RecommendationDecisionsController? decisions;
  final RecommendationFeedbackController? feedback;
  final DateTime Function() clock;
  final bool Function()? isSessionCurrent;
  TodayDashboardData? dashboard;
  RecommendationResult? result;
  DateTime? day;
  bool loading = false;

  /// El servicio devolvió una sesión que ya había terminado al responder.
  /// La UI la oculta y permite reintentar sin iniciar un bucle de consultas.
  bool staleResponse = false;
  int _generation = 0;
  bool _disposed = false;
  Timer? _boundaryTimer;

  DateTime _localDay(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  DateTime _sessionEnd(Recommendation recommendation) {
    final slot = recommendation.slot;
    return DateTime(slot.day.year, slot.day.month, slot.day.day).add(
      Duration(minutes: slot.startMinute + recommendation.suggestedMinutes),
    );
  }

  bool get isStale {
    final now = clock().toLocal();
    if (day != _localDay(now)) return true;
    final current = result;
    return current is RecommendationReady &&
        !now.isBefore(_sessionEnd(current.recommendation));
  }

  Future<void> choose(
    Recommendation recommendation,
    RecommendationDecisionValue value,
  ) async {
    final current = result;
    if (_disposed ||
        loading ||
        isStale ||
        current is! RecommendationReady ||
        !identical(current.recommendation, recommendation)) {
      return;
    }
    await decisions?.choose(value, recommendation.task.title);
  }

  Future<void> retryDecisionLookup() async {
    if (!_disposed && !loading && !isStale) await decisions?.retryLookup();
  }

  void _syncFeedback() => feedback?.show(decisions?.decision);

  Future<void> rate(
    Recommendation recommendation,
    RecommendationDecision decision,
    bool useful,
  ) async {
    final current = result;
    if (_disposed ||
        loading ||
        isStale ||
        current is! RecommendationReady ||
        !identical(current.recommendation, recommendation) ||
        decisions?.decision?.id != decision.id) {
      return;
    }
    await feedback?.rate(decision, useful, recommendation.task.title);
  }

  /// Se llama al recuperar el foco y en los límites programados. Un rebuild
  /// ordinario no consulta repositorios.
  Future<void> refreshIfStale() async {
    if (_disposed) return;
    final today = _localDay(clock().toLocal());
    if (day != today || (!loading && isStale && !staleResponse)) {
      await load();
    }
  }

  void _scheduleBoundary() {
    _boundaryTimer?.cancel();
    if (_disposed) return;
    final now = clock().toLocal();
    var boundary = DateTime(now.year, now.month, now.day + 1);
    final current = result;
    if (current is RecommendationReady && !staleResponse) {
      final end = _sessionEnd(current.recommendation);
      if (end.isBefore(boundary)) boundary = end;
    }
    final delay = boundary.difference(now);
    _boundaryTimer = Timer(delay > Duration.zero ? delay : Duration.zero, () {
      if (_disposed) return;
      if (day != _localDay(clock().toLocal()) || (isStale && !staleResponse)) {
        load();
      } else {
        // El reloj de prueba o del sistema pudo haberse ajustado hacia atrás.
        _scheduleBoundary();
      }
    });
  }

  Future<void> load() async {
    if (_disposed || isSessionCurrent?.call() == false) return;
    _boundaryTimer?.cancel();
    final generation = ++_generation;
    final now = clock().toLocal();
    final localDay = _localDay(now);
    day = localDay;
    result = null;
    dashboard = null;
    staleResponse = false;
    loading = true;
    feedback?.show(null);
    decisions?.show(null);
    notifyListeners();
    bool isCurrent() =>
        !_disposed &&
        generation == _generation &&
        isSessionCurrent?.call() != false;
    RecommendationResult next;
    TodayDashboardData? data;
    try {
      final source = service;
      if (source is TodayDashboardService) {
        data = await source.loadDashboard(
          day: localDay,
          now: now,
          isCurrent: isCurrent,
        );
        next = data.recommendation;
      } else {
        next = await source.nextForDay(day: localDay, now: now);
      }
    } catch (error) {
      next = RecommendationLoadFailed(RecommendationSource.tasks, error);
    }
    if (!isCurrent()) return;
    // Una lectura que cruzó medianoche ya no representa la fecha vigente.
    final current = clock().toLocal();
    if (_localDay(current) != localDay) {
      await load();
      return;
    }
    result = next;
    dashboard = data;
    staleResponse = next is RecommendationReady &&
        !current.isBefore(_sessionEnd(next.recommendation));
    loading = false;
    if (next is RecommendationReady && !staleResponse) {
      decisions?.show(next.recommendation);
    }
    notifyListeners();
    _scheduleBoundary();
  }

  @override
  void dispose() {
    if (feedback != null) decisions?.removeListener(_syncFeedback);
    _disposed = true;
    _generation++;
    _boundaryTimer?.cancel();
    super.dispose();
  }
}
