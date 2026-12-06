import 'package:flutter/material.dart';

import '../../design_system/campus_form_editor.dart';
import '../../design_system/campus_local_date_time.dart';
import '../../design_system/campus_theme.dart';
import '../../design_system/campus_tokens.dart';
import '../../domain/models/subject.dart';
import '../../domain/models/task_item.dart';

class TaskFormDialog extends StatefulWidget {
  final TaskItem? task;
  final String userId;
  final List<Subject> subjects;
  final Future<bool> Function(TaskItem) onSave;
  final bool Function() isSessionCurrent;
  const TaskFormDialog({
    super.key,
    this.task,
    required this.userId,
    this.subjects = const [],
    required this.onSave,
    required this.isSessionCurrent,
  });

  @override
  State<TaskFormDialog> createState() => _TaskFormDialogState();
}

class _TaskFormDialogState extends State<TaskFormDialog> {
  final _form = GlobalKey<FormState>();
  final _picker = CampusDialogHost();
  late final TextEditingController _title;
  late final TextEditingController _estimated;
  late final TextEditingController _remaining;
  late int _priority;
  late bool _divisible;
  String? _subjectId;
  DateTime? _due;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.task?.title ?? '');
    _estimated = TextEditingController(
      text: widget.task?.estimatedMinutes.toString() ?? '',
    );
    _remaining = TextEditingController(
      text: widget.task?.remainingMinutes.toString() ?? '',
    );
    _priority = widget.task?.priority ?? 2;
    _divisible = widget.task?.divisible ?? true;
    _subjectId = widget.task?.subjectId;
    _due = widget.task?.dueAt.toLocal();
  }

  @override
  void dispose() {
    _picker.dispose();
    _title.dispose();
    _estimated.dispose();
    _remaining.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    if (!widget.isSessionCurrent()) return;
    final value = await _picker.pickLocalDateTime(
      context,
      initial: _due ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      isCurrent: widget.isSessionCurrent,
    );
    if (!mounted || !widget.isSessionCurrent() || value == null) return;
    setState(() => _due = value);
  }

  String? _positive(String? value) {
    final n = int.tryParse(value?.trim() ?? '');
    return n == null || n <= 0 ? 'Ingresa minutos mayores a cero.' : null;
  }

  String? _remainingValid(String? value) {
    final n = int.tryParse(value?.trim() ?? '');
    final max = int.tryParse(_estimated.text.trim());
    if (n == null || n < 0) return 'Ingresa minutos no negativos.';
    if (max != null && n > max)
      return 'No puede superar los minutos estimados.';
    return null;
  }

  Future<void> _save() async {
    if (_saving || !widget.isSessionCurrent()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final valid = _form.currentState!.validate();
    if (_due == null)
      setState(() => _error = 'Selecciona fecha y hora de entrega.');
    if (!valid || _due == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final task = TaskItem(
      id: widget.task?.id ?? '',
      userId: widget.userId,
      subjectId: _subjectId,
      title: _title.text.trim(),
      dueAt: _due!.toUtc(),
      priority: _priority,
      estimatedMinutes: int.parse(_estimated.text.trim()),
      remainingMinutes: int.parse(_remaining.text.trim()),
      divisible: _divisible,
      status: widget.task?.status ?? 'pending',
    );
    final ok = await widget.onSave(task);
    if (!mounted || !widget.isSessionCurrent()) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = 'No se pudo guardar la tarea. Intenta de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        insetPadding: const EdgeInsets.all(CampusSpace.sm),
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(CampusSpace.lg),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    widget.task == null ? 'Nueva tarea' : 'Editar tarea',
                    style: text.headlineMedium,
                  ),
                ),
                const SizedBox(height: CampusSpace.md),
                CampusFormField(
                  label: 'Título',
                  child: TextFormField(
                    key: const ValueKey('task-title'),
                    controller: _title,
                    enabled: !_saving,
                    textInputAction: TextInputAction.next,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Ingresa un título.'
                        : null,
                  ),
                ),
                const SizedBox(height: CampusSpace.md),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final fields = [
                      CampusFormField(
                        label: 'Minutos estimados',
                        child: TextFormField(
                          key: const ValueKey('task-estimated'),
                          controller: _estimated,
                          enabled: !_saving,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          validator: _positive,
                        ),
                      ),
                      CampusFormField(
                        label: 'Minutos restantes',
                        child: TextFormField(
                          key: const ValueKey('task-remaining'),
                          controller: _remaining,
                          enabled: !_saving,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          validator: _remainingValid,
                        ),
                      ),
                    ];
                    final sideBySide = constraints.maxWidth >=
                        520 * MediaQuery.textScalerOf(context).scale(16) / 16;
                    if (!sideBySide) {
                      return Column(
                        children: [
                          fields.first,
                          const SizedBox(height: CampusSpace.md),
                          fields.last,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: fields.first),
                        const SizedBox(width: CampusSpace.md),
                        Expanded(child: fields.last),
                      ],
                    );
                  },
                ),
                const SizedBox(height: CampusSpace.md),
                CampusFormField(
                  label: 'Prioridad',
                  child: DropdownButtonFormField<int>(
                    initialValue: _priority,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('1 · Baja')),
                      DropdownMenuItem(value: 2, child: Text('2 · Media')),
                      DropdownMenuItem(value: 3, child: Text('3 · Alta')),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _priority = value!),
                  ),
                ),
                const SizedBox(height: CampusSpace.md),
                CampusFormField(
                  label: 'Materia (opcional)',
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    itemHeight: null,
                    initialValue: widget.subjects
                            .any((subject) => subject.id == _subjectId)
                        ? _subjectId
                        : '',
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Sin materia'),
                      ),
                      for (final subject in widget.subjects)
                        DropdownMenuItem(
                          value: subject.id,
                          child: Text(
                            '${subject.courseCode} · ${subject.groupCode} · ${subject.name}',
                          ),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(
                              () => _subjectId = value == '' ? null : value,
                            ),
                  ),
                ),
                const SizedBox(height: CampusSpace.md),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _pickDue,
                    icon: const Icon(Icons.event_outlined),
                    label: Text(
                      _due == null
                          ? 'Elegir fecha y hora límite'
                          : 'Entrega: ${campusLocalDateTimeLabel(_due!)}',
                    ),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Se puede dividir'),
                  value: _divisible,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _divisible = value),
                ),
                if (_saving) const LinearProgressIndicator(),
                if (_error case final error?)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: CampusSpace.md),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: CampusSpace.xs,
                  runSpacing: CampusSpace.xs,
                  children: [
                    TextButton(
                      onPressed: _saving ? null : Navigator.of(context).pop,
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      style: CampusTheme.featuredButton,
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Guardando…' : 'Guardar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
