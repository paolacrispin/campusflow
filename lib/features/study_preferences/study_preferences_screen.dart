import 'dart:async';

import 'package:flutter/material.dart';

import '../../design_system/campus_brand.dart';
import '../../design_system/campus_components.dart';
import '../../design_system/campus_form_editor.dart';
import '../../design_system/campus_local_date_time.dart';
import '../../design_system/campus_theme.dart';
import '../../design_system/campus_tokens.dart';
import '../../domain/auth_repository.dart';
import '../../domain/repositories/study_preferences_repository.dart';
import 'study_preferences_controller.dart';

class StudyPreferencesScreen extends StatefulWidget {
  const StudyPreferencesScreen({
    super.key,
    required this.repository,
    this.authRepository,
    this.userId,
    this.onSaved,
  }) : assert((authRepository == null) == (userId == null));

  final StudyPreferencesRepository repository;
  final AuthRepository? authRepository;
  final String? userId;
  final VoidCallback? onSaved;

  @override
  State<StudyPreferencesScreen> createState() => _StudyPreferencesScreenState();
}

class _StudyPreferencesScreenState extends State<StudyPreferencesScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = CampusDialogHost();
  final _start = TextEditingController();
  final _end = TextEditingController();
  final _minimum = TextEditingController();
  final _buffer = TextEditingController();
  late final StudyPreferencesController _controller =
      StudyPreferencesController(
    widget.repository,
    isSessionCurrent: _isCurrent,
  );
  bool _loadedForm = false;
  bool _saved = false;
  bool _sessionValid = true;
  StreamSubscription<AuthUser?>? _authSubscription;

  bool _isCurrent() =>
      mounted &&
      _sessionValid &&
      (widget.authRepository == null ||
          widget.authRepository!.currentUser?.id == widget.userId);

  @override
  void initState() {
    super.initState();
    final auth = widget.authRepository;
    if (auth != null) {
      _sessionValid = auth.currentUser?.id == widget.userId;
      _authSubscription = auth.userChanges.listen(
        (user) {
          if (user?.id != widget.userId) _invalidateSession();
        },
        onError: (_) {
          if (auth.currentUser?.id != widget.userId) _invalidateSession();
        },
      );
    }
    if (_sessionValid) _load();
  }

  void _invalidateSession() {
    if (!mounted || !_sessionValid) return;
    _picker.dispose();
    setState(() => _sessionValid = false);
  }

  Future<void> _load() async {
    await _controller.load();
    if (!_isCurrent() || _controller.loadFailed) return;
    final value = _controller.preferences;
    _start.text = value == null ? '' : _formatTime(value.startMinute);
    _end.text = value == null ? '' : _formatTime(value.endMinute);
    _minimum.text = value?.minSessionMinutes.toString() ?? '';
    _buffer.text = value?.bufferMinutes.toString() ?? '';
    setState(() {
      _loadedForm = true;
      _saved = false;
    });
  }

  Future<void> _pickTime(TextEditingController target) async {
    if (!_isCurrent()) return;
    final end = target == _end;
    final parsed = _parseTime(target.text.trim(), isEnd: end);
    final title = end ? 'Hora de fin' : 'Hora de inicio';
    final media = MediaQuery.of(context);
    final compact = media.size.width < 420 ||
        media.size.height - media.viewInsets.bottom < 520 ||
        media.textScaler.scale(16) > 20;
    final int? selected;
    if (compact) {
      selected = await _picker.show<int>(
        context,
        (_) => _TimeInputDialog(title: title, initial: target.text, isEnd: end),
      );
    } else {
      final time = await _picker.show<TimeOfDay>(
        context,
        (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: TimePickerDialog(
            initialTime: parsed == null || parsed == 1440
                ? TimeOfDay.now()
                : TimeOfDay(hour: parsed ~/ 60, minute: parsed % 60),
            helpText: title,
            cancelText: 'Cancelar',
            confirmText: 'Aceptar',
          ),
        ),
      );
      selected = time == null ? null : time.hour * 60 + time.minute;
    }
    if (selected == null || !_isCurrent()) return;
    target.text = _formatTime(selected);
    _markEdited();
  }

  void _markEdited() {
    if (_saved) setState(() => _saved = false);
  }

  Future<void> _save() async {
    if (!_isCurrent() || _controller.saving) return;
    if (!CampusFormEditor.validate(_formKey)) return;
    final value = StudyPreferences(
      startMinute: _parseTime(_start.text.trim(), isEnd: false)!,
      endMinute: _parseTime(_end.text.trim(), isEnd: true)!,
      minSessionMinutes: int.parse(_minimum.text.trim()),
      bufferMinutes: int.parse(_buffer.text.trim()),
    );
    final success = await _controller.save(value);
    if (!_isCurrent()) return;
    setState(() => _saved = success);
    if (success) widget.onSaved?.call();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _picker.dispose();
    _controller.dispose();
    _start.dispose();
    _end.dispose();
    _minimum.dispose();
    _buffer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const CampusLogo(size: 32)),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                final wide = constraints.maxWidth >= 760 * scale;
                final title = scale > 1.25 && constraints.maxWidth < 400
                    ? theme.textTheme.headlineSmall
                    : theme.textTheme.displaySmall;
                return SingleChildScrollView(
                  key: const ValueKey('study-preferences-scroll'),
                  padding:
                      EdgeInsets.all(wide ? CampusSpace.xl : CampusSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: CampusSpace.md,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: CampusSpace.xxs,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'Preferencias de estudio',
                              style: title,
                            ),
                          ),
                          const Text(
                            'Hoy y Agenda usan estas preferencias para calcular tus espacios de estudio y sugerir qué avanzar.',
                          ),
                        ],
                      ),
                      if (!_isCurrent())
                        CampusNotice(
                          title: 'La sesión cambió',
                          message:
                              'Vuelve para continuar con tu sesión actual.',
                          tone: CampusTone.neutral,
                          icon: Icons.person_outline,
                          action: TextButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            child: const Text('Volver'),
                          ),
                        )
                      else
                        ListenableBuilder(
                          listenable: _controller,
                          builder: (context, _) => _content(theme, wide),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(ThemeData theme, bool wide) {
    if (_controller.loadFailed) {
      return CampusNotice(
        title: _controller.error!,
        message: 'Reintenta para recuperar los valores de tu cuenta.',
        tone: CampusTone.danger,
        icon: Icons.error_outline,
        action: TextButton(onPressed: _load, child: const Text('Reintentar')),
      );
    }
    if (_controller.loading || !_loadedForm) {
      return const CampusNotice(
        title: 'Cargando preferencias…',
        message: 'Consultando los valores de tu cuenta.',
        tone: CampusTone.neutral,
        icon: Icons.tune,
        loading: true,
      );
    }

    final schedule = _PreferenceCard(
      title: 'Horario disponible para estudiar',
      icon: Icons.schedule_outlined,
      description:
          'Solo se buscan espacios de estudio dentro de este horario diario.',
      children: [
        _timeField('Hora de inicio', _start, isEnd: false),
        _timeField('Hora de fin', _end, isEnd: true),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _controller.saving
                ? null
                : () {
                    _end.text = '24:00';
                    _markEdited();
                  },
            child: const Text('Terminar a las 24:00'),
          ),
        ),
      ],
    );
    final minimum = _PreferenceCard(
      title: 'Duración mínima de las sesiones',
      icon: Icons.hourglass_bottom_outlined,
      description:
          'Los espacios más cortos quedan fuera de la disponibilidad y las recomendaciones.',
      children: [
        _minuteField('Duración mínima (minutos)', _minimum, positive: true),
      ],
    );
    final buffer = _PreferenceCard(
      title: 'Margen entre actividades',
      icon: Icons.more_time_outlined,
      description:
          'Deja minutos libres antes y después de cada clase o actividad personal.',
      children: [
        _minuteField('Margen (minutos)', _buffer, positive: false),
      ],
    );

    return PopScope(
      canPop: !_controller.saving,
      child: Theme(
        data: theme.copyWith(
          inputDecorationTheme: theme.inputDecorationTheme.copyWith(
            errorMaxLines: 6,
            constraints: const BoxConstraints(minHeight: 48),
          ),
        ),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: CampusSpace.md,
            children: [
              if (_controller.preferences == null)
                const CampusNotice(
                  title: 'Configuración pendiente',
                  message:
                      'Completa estos campos para definir tus primeras preferencias.',
                  tone: CampusTone.info,
                  icon: Icons.info_outline,
                ),
              if (wide)
                Row(
                  spacing: CampusSpace.md,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: schedule),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: CampusSpace.md,
                        children: [minimum, buffer],
                      ),
                    ),
                  ],
                )
              else ...[schedule, minimum, buffer],
              if (_controller.error case final error?)
                CampusNotice(
                  title: error,
                  message: 'Tus cambios siguen en el formulario.',
                  tone: CampusTone.danger,
                  icon: Icons.error_outline,
                ),
              if (_saved)
                const CampusNotice(
                  title: 'Preferencias guardadas.',
                  message: 'Hoy y Agenda usan los valores guardados.',
                  tone: CampusTone.success,
                  icon: Icons.check_circle_outline,
                ),
              if (_controller.saving)
                const LinearProgressIndicator(
                  semanticsLabel: 'Guardando preferencias',
                ),
              Align(
                alignment: wide ? Alignment.centerRight : Alignment.centerLeft,
                child: FilledButton.icon(
                  key: const ValueKey('save-study-preferences'),
                  style: CampusTheme.featuredButton,
                  onPressed: _controller.saving ? null : _save,
                  icon: const Icon(Icons.check),
                  label: Text(
                    _controller.saving ? 'Guardando…' : 'Guardar preferencias',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _timeField(
    String label,
    TextEditingController target, {
    required bool isEnd,
  }) =>
      CampusFormField(
        label: label,
        child: TextFormField(
          key: ValueKey(isEnd ? 'study-end' : 'study-start'),
          controller: target,
          enabled: !_controller.saving,
          decoration: InputDecoration(
            hintText: 'HH:MM',
            suffixIcon: IconButton(
              tooltip: 'Elegir $label',
              icon: const Icon(Icons.schedule_outlined),
              onPressed: _controller.saving ? null : () => _pickTime(target),
            ),
          ),
          keyboardType: TextInputType.datetime,
          textInputAction: TextInputAction.next,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          onChanged: (_) => _markEdited(),
          validator: (text) {
            final value = _parseTime(text?.trim() ?? '', isEnd: isEnd);
            if (value == null) return _invalidTime;
            if (isEnd) {
              final start = _parseTime(_start.text.trim(), isEnd: false);
              if (start != null && start >= value) {
                return 'La hora de fin debe ser posterior al inicio.';
              }
            }
            return null;
          },
        ),
      );

  Widget _minuteField(
    String label,
    TextEditingController target, {
    required bool positive,
  }) =>
      CampusFormField(
        label: label,
        child: TextFormField(
          key: ValueKey(positive ? 'study-minimum' : 'study-buffer'),
          controller: target,
          enabled: !_controller.saving,
          decoration: const InputDecoration(hintText: 'Minutos'),
          keyboardType: TextInputType.number,
          textInputAction:
              positive ? TextInputAction.next : TextInputAction.done,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          onChanged: (_) => _markEdited(),
          validator: (text) {
            final value = int.tryParse(text?.trim() ?? '');
            if (value == null || (positive ? value <= 0 : value < 0)) {
              return positive
                  ? 'Indica un número mayor que cero.'
                  : 'Indica cero o un número mayor.';
            }
            if (value > 32767) return 'El máximo permitido es 32767 minutos.';
            return null;
          },
        ),
      );
}

class _PreferenceCard extends StatelessWidget {
  const _PreferenceCard({
    required this.title,
    required this.icon,
    required this.description,
    required this.children,
  });

  final String title;
  final IconData icon;
  final String description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => CampusCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: CampusSpace.md,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final enlarged =
                    MediaQuery.textScalerOf(context).scale(16) > 20;
                final stack = enlarged && constraints.maxWidth < 350;
                final heading = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: CampusSpace.xxs,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    Text(description),
                  ],
                );
                return Flex(
                  direction: stack ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: CampusSpace.sm,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: CampusColors.mint,
                        borderRadius:
                            BorderRadius.circular(CampusRadius.control),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(CampusSpace.xs),
                        child: Icon(icon, color: CampusColors.green),
                      ),
                    ),
                    if (stack) heading else Expanded(child: heading),
                  ],
                );
              },
            ),
            ...children,
          ],
        ),
      );
}

const _invalidTime = 'Escribe una hora válida en formato HH:MM.';

String _formatTime(int minute) {
  final hours = (minute ~/ 60).toString().padLeft(2, '0');
  final minutes = (minute % 60).toString().padLeft(2, '0');
  return '$hours:$minutes';
}

int? _parseTime(String text, {required bool isEnd}) {
  if (!RegExp(r'^\d{2}:\d{2}$').hasMatch(text)) return null;
  final hour = int.parse(text.substring(0, 2));
  final minute = int.parse(text.substring(3));
  if (minute > 59 || hour > 24 || (hour == 24 && minute != 0)) return null;
  if (!isEnd && hour == 24) return null;
  return hour * 60 + minute;
}

class _TimeInputDialog extends StatefulWidget {
  const _TimeInputDialog({
    required this.title,
    required this.initial,
    required this.isEnd,
  });

  final String title;
  final String initial;
  final bool isEnd;

  @override
  State<_TimeInputDialog> createState() => _TimeInputDialogState();
}

class _TimeInputDialogState extends State<_TimeInputDialog> {
  final _form = GlobalKey<FormState>();
  late final _input = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _apply() {
    if (!CampusFormEditor.validate(_form)) return;
    Navigator.of(context).pop(
      _parseTime(_input.text.trim(), isEnd: widget.isEnd),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title.toLowerCase();
    return CampusFormEditor(
      title: 'Elegir $title',
      formKey: _form,
      saving: false,
      saveKey: const ValueKey('apply-study-time'),
      saveLabel: 'Aplicar hora',
      onSave: _apply,
      fields: [
        CampusFormField(
          label: widget.title,
          child: TextFormField(
            key: const ValueKey('study-time-picker-input'),
            controller: _input,
            keyboardType: TextInputType.datetime,
            decoration: const InputDecoration(hintText: 'HH:MM'),
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _apply(),
            validator: (value) =>
                _parseTime(value?.trim() ?? '', isEnd: widget.isEnd) == null
                    ? _invalidTime
                    : null,
          ),
        ),
      ],
    );
  }
}
