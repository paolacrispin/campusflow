import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../domain/models.dart' show Recommendation;
import '../../domain/models/interaction_failure.dart';
import '../../domain/models/recommendation_interaction.dart';
import '../../domain/repositories/recommendation_interaction_repositories.dart';

/// Estado de decisiones de una sesión autenticada. Sobrevive a la pestaña Hoy.
class RecommendationDecisionsController extends ChangeNotifier {
  RecommendationDecisionsController(
    this._repository, {
    bool Function()? isSessionCurrent,
  }) : _isSessionCurrent = isSessionCurrent ?? _alwaysCurrent;

  final RecommendationDecisionRepository _repository;
  final bool Function() _isSessionCurrent;
  RecommendationIdentity? _identity;
  RecommendationDecision? _decision;
  InteractionIssue? _lookupIssue;
  InteractionIssue? _identityIssue;
  bool _loading = false;
  bool _saving = false;
  bool _disposed = false;
  int _lookupGeneration = 0;
  _DecisionWrite? _pending;

  RecommendationIdentity? get identity => _identity;
  RecommendationDecision? get decision => _decision;
  InteractionIssue? get lookupIssue => _lookupIssue;
  bool get loading => _loading;
  bool get saving => _saving;
  RecordRecommendationDecision? get pendingRequest => _pending?.request;
  String? get pendingTitle => _pending?.title;
  InteractionIssue? get pendingIssue => _pending?.issue;
  bool get checkingReceipt => _pending?.receivedReceipt ?? false;

  bool get _active => !_disposed && _isSessionCurrent();

  bool get canChoose =>
      _active &&
      _identity != null &&
      !_loading &&
      _lookupIssue == null &&
      _pending == null;

  bool get canRetryWrite {
    final pending = _pending;
    return _active &&
        !_saving &&
        pending?.issue != null &&
        (pending!.receivedReceipt ||
            pending.issue == InteractionIssue.persistence);
  }

  /// La recomendación visible puede cambiar aunque una escritura siga pendiente.
  void show(Recommendation? recommendation) {
    if (!_active) return;
    RecommendationIdentity? next;
    InteractionIssue? issue;
    try {
      if (recommendation != null) {
        next = RecommendationIdentity.fromRecommendation(recommendation);
      }
    } on InteractionFailure catch (error) {
      issue = error.issue;
    }

    if (next == _identity && issue == _identityIssue) return;
    _identity = next;
    _identityIssue = issue;
    _lookupGeneration++;
    _decision = null;
    _lookupIssue = issue;
    _loading = false;
    if (next != null && next != pendingRequest?.identity) {
      unawaited(retryLookup());
    } else {
      notifyListeners();
    }
  }

  Future<void> retryLookup() async {
    final identity = _identity;
    if (!_active ||
        _loading ||
        identity == null ||
        identity == pendingRequest?.identity) {
      return;
    }
    final generation = ++_lookupGeneration;
    _loading = true;
    _lookupIssue = null;
    notifyListeners();
    try {
      final decision = await _find(identity);
      if (!_active || generation != _lookupGeneration) return;
      _decision = decision;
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

  Future<void> choose(RecommendationDecisionValue value, String title) async {
    if (!canChoose || _decision?.value == value) return;
    final pending = _DecisionWrite(
      RecordRecommendationDecision(
        operationId: _newOperationId(),
        identity: _identity!,
        value: value,
      ),
      title,
    );
    _pending = pending;
    await _save(pending, retry: false);
  }

  Future<void> retryWrite() async {
    if (canRetryWrite) await _save(_pending!, retry: true);
  }

  /// Un rechazo definitivo permite volver a leer y decidir de nuevo.
  void dismissWriteError() {
    final pending = _pending;
    if (!_active || _saving || pending?.issue == null || canRetryWrite) return;
    _pending = null;
    if (pending!.request.identity == _identity) {
      unawaited(retryLookup());
    } else {
      notifyListeners();
    }
  }

  Future<RecommendationDecision?> _find(RecommendationIdentity identity) async {
    final decision = await _repository.findDecision(identity);
    if (decision != null && decision.identity != identity) {
      throw const InteractionFailure(InteractionIssue.persistence);
    }
    return decision;
  }

  Future<void> _save(_DecisionWrite pending, {required bool retry}) async {
    _saving = true;
    pending.issue = null;
    notifyListeners();
    final request = pending.request;
    try {
      RecommendationDecision? decision;
      if (!pending.receivedReceipt) {
        decision = await _repository.recordDecision(request);
        if (!_active) return;
        if (decision.identity != request.identity ||
            decision.value != request.value) {
          throw const InteractionFailure(InteractionIssue.persistence);
        }
      }
      if (retry) {
        // El recibo confirma la operación original. Leer el estado actual
        // evita mostrar una decisión que otro cambio ya sustituyó.
        pending.receivedReceipt = true;
        notifyListeners();
        decision = await _find(request.identity);
      }
      if (!_active) return;
      if (request.identity == _identity) {
        _lookupGeneration++;
        _loading = false;
        _lookupIssue = null;
        _decision = decision;
      }
      _pending = null;
    } catch (error) {
      if (!_active) return;
      pending.issue = _issue(error);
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

class _DecisionWrite {
  _DecisionWrite(this.request, this.title);

  final RecordRecommendationDecision request;
  final String title;
  InteractionIssue? issue;
  bool receivedReceipt = false;
}

bool _alwaysCurrent() => true;

InteractionIssue _issue(Object error) =>
    error is InteractionFailure ? error.issue : InteractionIssue.persistence;

String _newOperationId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final id = StringBuffer();
  for (var index = 0; index < bytes.length; index++) {
    if (index == 4 || index == 6 || index == 8 || index == 10) id.write('-');
    id.write(bytes[index].toRadixString(16).padLeft(2, '0'));
  }
  return id.toString();
}
