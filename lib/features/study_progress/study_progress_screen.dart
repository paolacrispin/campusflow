import 'package:flutter/material.dart';

import '../../domain/models/interaction_failure.dart';
import 'study_progress_controller.dart';

class StudyProgressScreen extends StatelessWidget {
  const StudyProgressScreen({
    super.key,
    required this.controller,
    required this.clock,
    required this.onBack,
  });

  final StudyProgressController controller;
  final DateTime Function() clock;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final phase = controller.phase;
    final task = controller.task;
    final receipt = controller.receipt;
    final loading = phase == StudyProgressPhase.loading ||
        phase == StudyProgressPhase.refreshing;
    final readFailed = phase == StudyProgressPhase.loadFailed ||
        phase == StudyProgressPhase.refreshFailed;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back),
                label: const Text('Volver'),
              ),
            ),
            Text(
              'Registrar minutos estudiados',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      controller.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (controller.isLinked)
                      const Text('Vinculado a la recomendación aceptada'),
                    if (task != null) ...[
                      const SizedBox(height: 8),
                      Text('Minutos estimados: ${task.estimatedMinutes}'),
                      Text('Minutos pendientes: ${task.remainingMinutes}'),
                    ],
                    if (loading || phase == StudyProgressPhase.saving) ...[
                      const SizedBox(height: 12),
                      const LinearProgressIndicator(),
                    ],
                    if (receipt != null)
                      _Status(
                        'Avance registrado: ${receipt.session.details.minutesWorked} min.',
                      ),
                    if (phase == StudyProgressPhase.loading)
                      const _Status('Consultando la tarea…'),
                    if (phase == StudyProgressPhase.refreshing)
                      const _Status('Actualizando el saldo…'),
                    if (phase == StudyProgressPhase.saving)
                      const _Status('Guardando avance…'),
                    if (readFailed) ...[
                      const _Status('No se pudo consultar el saldo actual.'),
                      TextButton(
                        onPressed: controller.retry,
                        child: const Text('Reintentar consulta'),
                      ),
                    ],
                    if (phase == StudyProgressPhase.saveUncertain) ...[
                      const _Status(
                        'No se pudo confirmar el guardado. Reintenta el mismo registro.',
                      ),
                      TextButton(
                        onPressed: controller.retry,
                        child: const Text('Reintentar guardado'),
                      ),
                    ],
                    if (controller.issue case final issue?)
                      _Status(_issueText(issue)),
                    if (task != null && task.isCompleted)
                      const _Status('La tarea está completada.'),
                    if (task != null &&
                        !task.isCompleted &&
                        task.remainingMinutes == 0)
                      const _Status(
                        'No quedan minutos pendientes. Puedes completar la tarea manualmente en Tareas.',
                      ),
                    if (task != null &&
                        !task.isCompleted &&
                        task.remainingMinutes > 0 &&
                        controller.issue != InteractionIssue.ineligibleDecision)
                      _StudyForm(
                        key: ValueKey((task.id, controller.taskRefreshVersion)),
                        controller: controller,
                        clock: clock,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudyForm extends StatefulWidget {
  const _StudyForm({
    super.key,
    required this.controller,
    required this.clock,
  });

  final StudyProgressController controller;
  final DateTime Function() clock;

  @override
  State<_StudyForm> createState() => _StudyFormState();
}

class _StudyFormState extends State<_StudyForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _minutes;
  late DateTime _end;
  DateTime? _explicitStart;

  @override
  void initState() {
    super.initState();
    final request = widget.controller.pendingRequest;
    _minutes = TextEditingController(text: request?.minutesWorked.toString());
    _end = (request?.endedAt ?? widget.clock()).toLocal();
    _explicitStart = request?.startedAt.toLocal();
  }

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  DateTime? get _start {
    if (_explicitStart != null) return _explicitStart;
    final minutes = int.tryParse(_minutes.text.trim());
    if (minutes == null ||
        minutes <= 0 ||
        widget.controller.validateMinutes(_minutes.text) != null) {
      return null;
    }
    return _end.subtract(Duration(minutes: minutes));
  }

  String _format(DateTime value) {
    final labels = MaterialLocalizations.of(context);
    return '${labels.formatShortDate(value)} · '
        '${labels.formatTimeOfDay(TimeOfDay.fromDateTime(value))}';
  }

  Future<void> _pick({required bool start}) async {
    final initial = (start ? _start : _end) ?? _end;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
    );
    if (!mounted || date == null || !widget.controller.canSubmit) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted || time == null || !widget.controller.canSubmit) return;
    final value =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      if (start) {
        _explicitStart = value;
      } else {
        _end = value;
      }
    });
  }

  void _submit() {
    if (_form.currentState?.validate() != true) return;
    widget.controller.submit(
      minutesText: _minutes.text,
      endedAt: _end,
      startedAt: _explicitStart,
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.controller.canSubmit;
    final start = _start;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 32),
          TextFormField(
            key: const ValueKey('study-minutes'),
            controller: _minutes,
            enabled: enabled,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Minutos estudiados',
              border: OutlineInputBorder(),
            ),
            validator: widget.controller.validateMinutes,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          const Text('Intervalo real de estudio (hora local)'),
          Text(
            start == null
                ? 'Inicio: calculado al ingresar los minutos'
                : 'Inicio: ${_format(start)}',
          ),
          Text('Fin: ${_format(_end)}'),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: enabled ? () => _pick(start: true) : null,
                child: const Text('Cambiar inicio'),
              ),
              TextButton(
                onPressed: enabled ? () => _pick(start: false) : null,
                child: const Text('Cambiar fin'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: enabled ? _submit : null,
            icon: const Icon(Icons.add_task),
            label: const Text('Registrar avance'),
          ),
        ],
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Semantics(liveRegion: true, child: Text(message)),
      );
}

String _issueText(InteractionIssue issue) => switch (issue) {
      InteractionIssue.invalidInterval =>
        'El fin debe ser posterior al inicio.',
      InteractionIssue.invalidMinutes => 'Revisa los minutos estudiados.',
      InteractionIssue.insufficientRemaining =>
        'El saldo cambió. Revisa los minutos disponibles.',
      InteractionIssue.taskCompleted => 'La tarea ya se completó.',
      InteractionIssue.notFound =>
        'La tarea o la recomendación ya no está disponible.',
      InteractionIssue.ineligibleDecision =>
        'La recomendación ya no está aceptada. Puedes registrar el estudio desde Tareas.',
      InteractionIssue.operationConflict =>
        'No se pudo guardar este registro. Revisa el intervalo e inténtalo de nuevo.',
      InteractionIssue.unauthenticated =>
        'Vuelve a iniciar sesión para registrar el avance.',
      _ => 'No se pudo guardar el avance.',
    };
