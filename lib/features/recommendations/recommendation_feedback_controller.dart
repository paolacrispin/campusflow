import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/models/interaction_failure.dart';
import '../../domain/models/recommendation_interaction.dart';
import '../../domain/repositories/recommendation_interaction_repositories.dart';
import '../interaction_operation_id.dart';

/// Estado de valoración de una sesión autenticada, independiente de la pestaña.
class RecommendationFeedbackController extends ChangeNotifier {
  RecommendationFeedbackController(
    this._repository, {
    required bool Function() isSessionCurrent,
  }) : _isSessionCurrent = isSessionCurrent;

  final RecommendationFeedbackRepository _repository;
  final bool Function() _isSessionCurrent;
  String? _decisionId;
  RecommendationFeedback? _feedback;
  InteractionIssue? _lookupIssue;
  bool _loading = false;
  bool _saving = false;
  bool _disposed = false;
  int _lookupGeneration = 0;
  _FeedbackWrite? _pending;

  String? get decisionId => _decisionId;
  RecommendationFeedback? get feedback => _feedback;
  InteractionIssue? get lookupIssue => _lookupIssue;
  bool get loading => _loading;
  bool get saving => _saving;
  RateRecommendation? get pendingRequest => _pending?.request;
  String? get pendingTitle => _pending?.title;
  RecommendationIdentity? get pendingIdentity => _pending?.identity;
  InteractionIssue? get pendingIssue => _pending?.issue;
  bool get checkingReceipt => _pending?.receivedReceipt ?? false;

  bool get _active => !_disposed && _isSessionCurrent();

  bool get canRate =>
      _active &&
      !_loading &&
      _feedback != null &&
      _lookupIssue == null &&
      _pending == null;

  bool get canRetry {
    final pending = _pending;
    return _active &&
        !_saving &&
        pending != null &&
        pending.issue != null &&
        (pending.receivedReceipt ||
            pending.issue == InteractionIssue.persistence);
  }

  /// Cambiar de aceptación a rechazo conserva el ID y la valoración visible.
  void show(RecommendationDecision? decision) {
    final id = decision?.id;
    if (!_active || id == _decisionId) return;
    _decisionId = id;
    _lookupGeneration++;
    _feedback = null;
    _lookupIssue = null;
    _loading = false;
    if (id != null && id != pendingRequest?.decisionId) {
      unawaited(retryLookup());
    } else {
      notifyListeners();
    }
  }

  Future<void> retryLookup() async {
    final id = _decisionId;
    if (!_active ||
        _loading ||
        id == null ||
        id == pendingRequest?.decisionId) {
      return;
    }
    final generation = ++_lookupGeneration;
    _loading = true;
    _lookupIssue = null;
    notifyListeners();
    try {
      final result = await _getFeedback(id);
      if (!_active || generation != _lookupGeneration) return;
      _feedback = result;
    } catch (error) {
      if (!_active || generation != _lookupGeneration) return;
      _lookupIssue = _issue(error);
    } finally {
      if (_active && generation == _lookupGeneration) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> rate(
    RecommendationDecision decision,
    bool useful,
    String title,
  ) async {
    if (!canRate || decision.id != _decisionId || _feedback!.useful == useful) {
      return;
    }
    final pending = _FeedbackWrite(
      RateRecommendation(
        operationId: newInteractionOperationId(),
        decisionId: decision.id,
        useful: useful,
      ),
      title,
      decision.identity,
    );
    _pending = pending;
    await _send(pending, recover: false);
  }

  Future<void> retryWrite() async {
    if (canRetry) await _send(_pending!, recover: true);
  }

  void dismissWriteError() {
    final pending = _pending;
    if (!_active || _saving || pending?.issue == null || canRetry) return;
    _pending = null;
    if (pending!.request.decisionId == _decisionId) {
      unawaited(retryLookup());
    } else {
      notifyListeners();
    }
  }

  Future<RecommendationFeedback> _getFeedback(String id) async {
    final result = await _repository.getFeedback(id);
    if (result.decisionId != id) {
      throw const InteractionFailure(InteractionIssue.persistence);
    }
    return result;
  }

  Future<void> _send(_FeedbackWrite pending, {required bool recover}) async {
    final request = pending.request;
    _saving = true;
    pending.issue = null;
    notifyListeners();
    try {
      final RecommendationFeedback result;
      if (pending.receivedReceipt) {
        result = await _getFeedback(request.decisionId);
      } else {
        final receipt = await _repository.rateRecommendation(request);
        if (!_active) return;
        if (receipt.decisionId != request.decisionId ||
            receipt.useful != request.useful) {
          throw const InteractionFailure(InteractionIssue.persistence);
        }
        if (recover) {
          // El recibo puede ser histórico. Una vez confirmado, los reintentos
          // siguientes consultan el valor actual sin enviar otra escritura.
          pending.receivedReceipt = true;
          notifyListeners();
          result = await _getFeedback(request.decisionId);
        } else {
          result = receipt;
        }
      }
      if (!_active) return;
      if (request.decisionId == _decisionId) {
        _lookupGeneration++;
        _loading = false;
        _lookupIssue = null;
        _feedback = result;
      }
      _pending = null;
    } catch (error) {
      if (_active) pending.issue = _issue(error);
    } finally {
      _saving = false;
      if (_active) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pending = null;
    super.dispose();
  }
}

class _FeedbackWrite {
  _FeedbackWrite(this.request, this.title, this.identity);

  final RateRecommendation request;
  final String title;
  final RecommendationIdentity identity;
  InteractionIssue? issue;
  bool receivedReceipt = false;
}

InteractionIssue _issue(Object error) =>
    error is InteractionFailure ? error.issue : InteractionIssue.persistence;
