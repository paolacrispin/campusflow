import 'package:flutter/material.dart';

import '../../design_system/campus_components.dart';
import '../../design_system/campus_local_date_time.dart';
import '../../design_system/campus_theme.dart';
import '../../design_system/campus_tokens.dart';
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
    final text = Theme.of(context).textTheme;
    final details = CampusCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(controller.title, style: text.titleLarge),
          if (controller.isLinked) ...[
            const SizedBox(height: CampusSpace.xs),
            const Text('Vinculado a la recomendación aceptada'),
          ],
          if (task != null) ...[
            const SizedBox(height: CampusSpace.md),
            Text('Minutos estimados: ${task.estimatedMinutes}'),
            Text('Minutos pendientes: ${task.remainingMinutes}'),
          ],
          if (task != null && task.isCompleted)
            const _Status('La tarea está completada.'),
          if (task != null && !task.isCompleted && task.remainingMinutes == 0)
            const _Status(
              'No quedan minutos pendientes. Puedes completar la tarea manualmente en Tareas.',
            ),
        ],
      ),
    );
    final form = task != null &&
            !task.isCompleted &&
            task.remainingMinutes > 0 &&
            controller.issue != InteractionIssue.ineligibleDecision
        ? _StudyForm(
            key: ValueKey((task.id, controller.taskRefreshVersion)),
            controller: controller,
            clock: clock,
          )
        : null;
    final status = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (receipt != null) ...[
          const SizedBox(height: CampusSpace.sm),
          Semantics(
            liveRegion: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: CampusColors.mint,
                borderRadius: BorderRadius.circular(CampusRadius.control),
              ),
              child: Padding(
                padding: const EdgeInsets.all(CampusSpace.sm),
                child: Text(
                  'Avance registrado: ${receipt.session.details.minutesWorked} min.',
                ),
              ),
            ),
          ),
        ],
        if (loading || phase == StudyProgressPhase.saving) ...[
          const SizedBox(height: CampusSpace.sm),
          const LinearProgressIndicator(),
          _Status(
            switch (phase) {
              StudyProgressPhase.loading => 'Consultando la tarea…',
              StudyProgressPhase.saving => 'Guardando avance…',
              _ => 'Actualizando el saldo…',
            },
          ),
        ],
        if (readFailed) ...[
          const _Status('No se pudo consultar el saldo actual.'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: controller.retry,
              child: const Text('Reintentar consulta'),
            ),
          ),
        ],
        if (phase == StudyProgressPhase.saveUncertain) ...[
          const _Status(
            'No se pudo confirmar el guardado. Reintenta el mismo registro.',
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: controller.retry,
              child: const Text('Reintentar guardado'),
            ),
          ),
        ],
        if (controller.issue case final issue?) _Status(_issueText(issue)),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >=
            880 * MediaQuery.textScalerOf(context).scale(16) / 16;
        return SingleChildScrollView(
          key: const ValueKey('study-progress-scroll'),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(CampusSpace.md),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1000 : 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: onBack,
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Volver'),
                    ),
                  ),
                  Semantics(
                    header: true,
                    child: Text(
                      'Registrar minutos estudiados',
                      style: text.headlineMedium,
                    ),
                  ),
                  const SizedBox(height: CampusSpace.md),
                  if (form == null) ...[
                    details,
                    status,
                  ] else
                    // Keep the form under the same parent when the layout changes.
                    Flex(
                      direction: wide ? Axis.horizontal : Axis.vertical,
                      crossAxisAlignment: wide
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: wide ? 1 : 0, child: details),
                        SizedBox(
                          width: wide ? CampusSpace.md : 0,
                          height: wide ? 0 : CampusSpace.sm,
                        ),
                        Expanded(
                          flex: wide ? 2 : 0,
                          child: CampusCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [form, status],
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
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
  final _picker = CampusDialogHost();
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
    _picker.dispose();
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

  Future<void> _pick({required bool start}) async {
    final value = await _picker.pickLocalDateTime(
      context,
      initial: (start ? _start : _end) ?? _end,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
      isCurrent: () => widget.controller.canSubmit,
    );
    if (!mounted || value == null || !widget.controller.canSubmit) return;
    setState(() {
      if (start) {
        _explicitStart = value;
      } else {
        _end = value;
      }
    });
  }

  void _submit() {
    FocusManager.instance.primaryFocus?.unfocus();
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
    final text = Theme.of(context).textTheme;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const ValueKey('study-minutes'),
            controller: _minutes,
            enabled: enabled,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Minutos estudiados'),
            validator: widget.controller.validateMinutes,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: CampusSpace.md),
          Text(
            'Intervalo real de estudio (hora local)',
            style: text.titleMedium,
          ),
          const SizedBox(height: CampusSpace.xs),
          _IntervalControl(
            label: 'Inicio',
            value: start == null
                ? 'Se calcula al ingresar los minutos'
                : campusLocalDateTimeLabel(start),
            onEdit: enabled ? () => _pick(start: true) : null,
          ),
          const SizedBox(height: CampusSpace.xs),
          _IntervalControl(
            label: 'Fin',
            value: campusLocalDateTimeLabel(_end),
            onEdit: enabled ? () => _pick(start: false) : null,
          ),
          const SizedBox(height: CampusSpace.md),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              style: CampusTheme.featuredButton,
              onPressed: enabled ? _submit : null,
              icon: const Icon(Icons.check),
              label: const Text('Guardar avance'),
            ),
          ),
        ],
      ),
    );
  }
}

class _IntervalControl extends StatelessWidget {
  const _IntervalControl({
    required this.label,
    required this.value,
    required this.onEdit,
  });

  final String label;
  final String value;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: CampusColors.canvas,
          borderRadius: BorderRadius.circular(CampusRadius.control),
        ),
        child: Padding(
          padding: const EdgeInsets.all(CampusSpace.sm),
          child: Wrap(
            spacing: CampusSpace.sm,
            runSpacing: CampusSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('$label: $value'),
              TextButton(
                onPressed: onEdit,
                child: Text('Cambiar ${label.toLowerCase()}'),
              ),
            ],
          ),
        ),
      );
}

class _Status extends StatelessWidget {
  const _Status(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: CampusSpace.xs),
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
