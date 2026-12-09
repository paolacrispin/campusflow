import 'package:flutter/material.dart';

import '../../design_system/campus_form_editor.dart';
import '../../design_system/campus_local_date_time.dart';
import '../../design_system/campus_theme.dart';
import '../../design_system/campus_tokens.dart';
import '../../domain/models/subject.dart';
import '../../domain/models/task_failure.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_patch.dart';
import 'tasks_controller.dart';

class TaskFormDialog extends StatefulWidget {
  final TaskItem? task;
  final String userId;
  final List<Subject> subjects;
  final TasksController controller;
  final bool Function() isSessionCurrent;
  const TaskFormDialog({
    super.key,
    this.task,
    required this.userId,
    this.subjects = const [],
    required this.controller,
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
  late TaskItem? _original;
  bool _saving = false;
  bool _needsReview = false;
  bool _unavailable = false;
  String? _error;
  String? _review;
  bool get _canEdit => !_saving && !_needsReview && !_unavailable;

  @override
  void initState() {
    super.initState();
    _original = widget.task;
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
    if (max != null && n > max) {
      if (n == _original?.remainingMinutes) {
        return taskIssueMessage(TaskIssue.remainingAdjustmentRequired);
      }
      return 'No puede superar los minutos estimados.';
    }
    return null;
  }

  TaskPatch? _patch(TaskItem original, TaskItem draft) {
    final title = draft.title != original.title.trim() ? draft.title : null;
    final subjectChanged = draft.subjectId != original.subjectId;
    final dueAt =
        draft.dueAt.isAtSameMomentAs(original.dueAt) ? null : draft.dueAt;
    final priority =
        draft.priority != original.priority ? draft.priority : null;
    final estimated = draft.estimatedMinutes != original.estimatedMinutes
        ? draft.estimatedMinutes
        : null;
    final divisible =
        draft.divisible != original.divisible ? draft.divisible : null;
    final remaining = draft.remainingMinutes != original.remainingMinutes
        ? draft.remainingMinutes
        : null;
    if (title == null &&
        !subjectChanged &&
        dueAt == null &&
        priority == null &&
        estimated == null &&
        divisible == null &&
        remaining == null) {
      return null;
    }
    return TaskPatch(
      title: title,
      subjectId: subjectChanged ? draft.subjectId : null,
      clearSubject: subjectChanged && draft.subjectId == null,
      dueAt: dueAt,
      priority: priority,
      estimatedMinutes: estimated,
      divisible: divisible,
      remainingAdjustment: remaining,
    );
  }

  String _subjectLabel(String? id) {
    if (id == null) return 'Sin materia';
    return widget.subjects
            .where((subject) => subject.id == id)
            .firstOrNull
            ?.name ??
        'Materia vinculada';
  }

  Future<void> _reviewCurrent() async {
    if (_saving || !widget.isSessionCurrent()) return;
    final original = _original!;
    final controller = widget.controller;
    setState(() => _saving = true);
    if (controller.loadFailed || controller.loading) await controller.load();
    if (!mounted || !widget.isSessionCurrent()) return;
    setState(() {
      _saving = false;
      if (controller.loadFailed) {
        _error =
            'No se pudo recuperar el estado actual. Intenta revisarlo de nuevo.';
        return;
      }
      _needsReview = false;
      final current = controller.currentTask(original.id);
      if (current == null) {
        _unavailable = true;
        _error = taskIssueMessage(TaskIssue.notFound);
        return;
      }
      final differences = <String>[];
      // Los campos que el estudiante no cambió adoptan el valor vigente.
      if (_title.text.trim() == original.title.trim()) {
        _title.text = current.title;
      } else if (current.title != original.title) {
        differences.add('Título actual: ${current.title}');
      }
      if (_subjectId == original.subjectId) {
        _subjectId = current.subjectId;
      } else if (current.subjectId != original.subjectId) {
        differences.add('Materia actual: ${_subjectLabel(current.subjectId)}');
      }
      if (_due!.isAtSameMomentAs(original.dueAt)) {
        _due = current.dueAt.toLocal();
      } else if (!current.dueAt.isAtSameMomentAs(original.dueAt)) {
        differences.add(
          'Entrega actual: ${campusLocalDateTimeLabel(current.dueAt.toLocal())}',
        );
      }
      if (_priority == original.priority) {
        _priority = current.priority;
      } else if (current.priority != original.priority) {
        differences.add('Prioridad actual: ${current.priority}');
      }
      if (int.tryParse(_estimated.text.trim()) == original.estimatedMinutes) {
        _estimated.text = current.estimatedMinutes.toString();
      } else if (current.estimatedMinutes != original.estimatedMinutes) {
        differences.add('Estimado actual: ${current.estimatedMinutes} min');
      }
      if (int.tryParse(_remaining.text.trim()) == original.remainingMinutes) {
        _remaining.text = current.remainingMinutes.toString();
      } else if (current.remainingMinutes != original.remainingMinutes) {
        differences.add('Saldo actual: ${current.remainingMinutes} min');
      }
      if (_divisible == original.divisible) {
        _divisible = current.divisible;
      } else if (current.divisible != original.divisible) {
        differences.add(
          current.divisible
              ? 'Actualmente se puede dividir.'
              : 'Actualmente es indivisible.',
        );
      }
      if (current.status != original.status) {
        differences.add(
          current.isCompleted
              ? 'La tarea está completada.'
              : 'La tarea está pendiente.',
        );
      }
      _original = current;
      _error = null;
      _review = [
        'Revisa los valores antes de guardar. Tus cambios siguen en el formulario.',
        ...differences,
      ].join('\n');
    });
  }

  Future<void> _save() async {
    if (!_canEdit || !widget.isSessionCurrent()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final valid = CampusFormEditor.validate(_form);
    if (_due == null) {
      setState(() => _error = 'Selecciona fecha y hora de entrega.');
    }
    if (!valid || _due == null) return;
    final original = _original;
    final draft = TaskItem(
      id: original?.id ?? '',
      userId: widget.userId,
      subjectId: _subjectId,
      title: _title.text.trim(),
      dueAt: _due!.toUtc(),
      priority: _priority,
      estimatedMinutes: int.parse(_estimated.text.trim()),
      remainingMinutes: int.parse(_remaining.text.trim()),
      divisible: _divisible,
    );
    final patch = original == null ? null : _patch(original, draft);
    if (original != null && patch == null) {
      Navigator.pop(context, false);
      return;
    }
    final controller = widget.controller;
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = original == null
        ? await controller.create(draft)
        : await controller.patch(original, patch!);
    if (!mounted || !widget.isSessionCurrent()) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _saving = false;
      final issue = controller.issue;
      if (issue == null) {
        _error = 'Espera a que termine la actualización de las tareas.';
        return;
      }
      _error = taskIssueMessage(issue);
      if (original == null && issue == TaskIssue.persistence) {
        _unavailable = true;
        _error =
            'No se pudo confirmar el alta. Cierra el formulario y comprueba si la tarea aparece antes de crearla de nuevo.';
      } else if (issue == TaskIssue.notFound ||
          issue == TaskIssue.unauthenticated) {
        _unavailable = true;
      } else if (original != null &&
          (issue == TaskIssue.staleRevision ||
              issue == TaskIssue.persistence ||
              issue == TaskIssue.remainingAdjustmentRequired)) {
        _needsReview = true;
        _review = null;
      }
    });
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
                    enabled: _canEdit,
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
                          enabled: _canEdit,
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
                          decoration: const InputDecoration(errorMaxLines: 6),
                          enabled: _canEdit,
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
                    key: ValueKey((_original?.revision, 'task-priority')),
                    initialValue: _priority,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('1 · Baja')),
                      DropdownMenuItem(value: 2, child: Text('2 · Media')),
                      DropdownMenuItem(value: 3, child: Text('3 · Alta')),
                    ],
                    onChanged: !_canEdit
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
                    key: ValueKey((_original?.revision, 'task-subject')),
                    initialValue: _subjectId ?? '',
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Sin materia'),
                      ),
                      if (_subjectId case final id?)
                        if (!widget.subjects.any((subject) => subject.id == id))
                          DropdownMenuItem(
                            value: id,
                            child: Text(_subjectLabel(id)),
                          ),
                      for (final subject in widget.subjects)
                        DropdownMenuItem(
                          value: subject.id,
                          child: Text(
                            '${subject.courseCode} · ${subject.groupCode} · ${subject.name}',
                          ),
                        ),
                    ],
                    onChanged: !_canEdit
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
                    onPressed: _canEdit ? _pickDue : null,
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
                  onChanged: !_canEdit
                      ? null
                      : (value) => setState(() => _divisible = value),
                ),
                if (_saving) const LinearProgressIndicator(),
                if (_review case final review?)
                  Semantics(liveRegion: true, child: Text(review)),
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
                    if (_needsReview)
                      OutlinedButton(
                        onPressed: _saving ? null : _reviewCurrent,
                        child: const Text('Revisar estado actual'),
                      ),
                    FilledButton(
                      style: CampusTheme.featuredButton,
                      onPressed: _canEdit ? _save : null,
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
