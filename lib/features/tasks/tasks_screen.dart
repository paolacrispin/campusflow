import 'package:flutter/material.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/subject.dart';
import '../../domain/repositories/subject_repository.dart';
import 'tasks_controller.dart';

class TasksScreen extends StatefulWidget {
  final TasksController controller;
  final String userId;
  final SubjectRepository? subjectRepository;
  final ValueChanged<TaskItem>? onRecordStudy;
  final int refreshVersion;
  const TasksScreen({
    super.key,
    required this.controller,
    required this.userId,
    this.subjectRepository,
    this.onRecordStudy,
    this.refreshVersion = 0,
  });

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.load();
  }

  @override
  void didUpdateWidget(covariant TasksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.refreshVersion != widget.refreshVersion) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.load();
      });
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _edit([TaskItem? task]) async {
    List<Subject> subjects = const [];
    if (widget.subjectRepository != null) {
      try {
        subjects = await widget.subjectRepository!.getSubjects();
      } catch (_) {
        if (mounted)
          _message('No se pudieron cargar las materias. Intenta de nuevo.');
        return;
      }
    }
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => TaskFormDialog(
        task: task,
        userId: widget.userId,
        subjects: subjects,
        onSave: (value) => widget.controller.save(value, editing: task != null),
      ),
    );
    if (!mounted) return;
    if (saved == true)
      _message(task == null ? 'Tarea creada.' : 'Tarea actualizada.');
    if (saved == false && widget.controller.error != null)
      _message(widget.controller.error!);
  }

  Future<void> _toggle(TaskItem task) async {
    final completed = !task.isCompleted;
    final ok = await widget.controller.setCompleted(task, completed);
    if (mounted)
      _message(
        ok
            ? (completed ? 'Tarea completada.' : 'Tarea reabierta.')
            : widget.controller.error!,
      );
  }

  Future<void> _delete(TaskItem task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar tarea'),
        content: Text('¿Eliminar “${task.title}”?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final ok = await widget.controller.delete(task);
    if (mounted) _message(ok ? 'Tarea eliminada.' : widget.controller.error!);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          final state = widget.controller;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tareas',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: state.busy ? null : () => _edit(),
                          icon: const Icon(Icons.add),
                          label: const Text('Nueva tarea'),
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'Vista preliminar: las tareas se pierden al cerrar sesión.',
                    ),
                  ),
                  if (state.loadFailed && state.tasks.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(child: Text(state.error!)),
                          TextButton(
                            onPressed: state.load,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  if (state.busy) const LinearProgressIndicator(),
                  Expanded(
                    child: state.loading
                        ? const Center(child: CircularProgressIndicator())
                        : state.loadFailed && state.tasks.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(state.error!),
                                    TextButton(
                                      onPressed: state.load,
                                      child: const Text('Reintentar'),
                                    ),
                                  ],
                                ),
                              )
                            : state.tasks.isEmpty
                                ? const Center(
                                    child: Text('Aún no tienes tareas.'),
                                  )
                                : ListView.builder(
                                    itemCount: state.tasks.length,
                                    itemBuilder: (context, index) {
                                      final task = state.tasks[index];
                                      final due = task.dueAt.toLocal();
                                      final date =
                                          MaterialLocalizations.of(context)
                                              .formatMediumDate(due);
                                      final time =
                                          MaterialLocalizations.of(context)
                                              .formatTimeOfDay(
                                        TimeOfDay.fromDateTime(due),
                                      );
                                      return Card(
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 4,
                                        ),
                                        child: ListTile(
                                          title: Text(task.title),
                                          subtitle: Text(
                                            '$date · $time\nPrioridad ${task.priority} · ${task.remainingMinutes} min restantes${task.isCompleted ? ' · Completada' : ''}',
                                          ),
                                          isThreeLine: true,
                                          trailing: PopupMenuButton<String>(
                                            enabled: !state.busy,
                                            onSelected: (action) {
                                              if (action == 'study') {
                                                widget.onRecordStudy
                                                    ?.call(task);
                                              }
                                              if (action == 'edit') _edit(task);
                                              if (action == 'toggle')
                                                _toggle(task);
                                              if (action == 'delete')
                                                _delete(task);
                                            },
                                            itemBuilder: (_) => [
                                              if (widget.onRecordStudy !=
                                                      null &&
                                                  !task.isCompleted &&
                                                  task.remainingMinutes > 0)
                                                const PopupMenuItem(
                                                  value: 'study',
                                                  child:
                                                      Text('Registrar avance'),
                                                ),
                                              const PopupMenuItem(
                                                value: 'edit',
                                                child: Text('Editar'),
                                              ),
                                              PopupMenuItem(
                                                value: 'toggle',
                                                child: Text(
                                                  task.isCompleted
                                                      ? 'Reabrir'
                                                      : 'Completar',
                                                ),
                                              ),
                                              const PopupMenuItem(
                                                value: 'delete',
                                                child: Text('Eliminar'),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                  ),
                ],
              ),
            ),
          );
        },
      );
}

class TaskFormDialog extends StatefulWidget {
  final TaskItem? task;
  final String userId;
  final List<Subject> subjects;
  final Future<bool> Function(TaskItem) onSave;
  const TaskFormDialog({
    super.key,
    this.task,
    required this.userId,
    this.subjects = const [],
    required this.onSave,
  });

  @override
  State<TaskFormDialog> createState() => _TaskFormDialogState();
}

class _TaskFormDialogState extends State<TaskFormDialog> {
  final _form = GlobalKey<FormState>();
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
    _title.dispose();
    _estimated.dispose();
    _remaining.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: _due == null
          ? TimeOfDay.fromDateTime(now)
          : TimeOfDay.fromDateTime(_due!),
    );
    if (time == null || !mounted) return;
    setState(
      () => _due =
          DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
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
    if (!mounted) return;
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
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.task == null ? 'Nueva tarea' : 'Editar tarea'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _title,
                    decoration: const InputDecoration(labelText: 'Título'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Ingresa un título.'
                        : null,
                  ),
                  TextFormField(
                    controller: _estimated,
                    decoration:
                        const InputDecoration(labelText: 'Minutos estimados'),
                    keyboardType: TextInputType.number,
                    validator: _positive,
                  ),
                  TextFormField(
                    controller: _remaining,
                    decoration:
                        const InputDecoration(labelText: 'Minutos restantes'),
                    keyboardType: TextInputType.number,
                    validator: _remainingValid,
                  ),
                  DropdownButtonFormField<int>(
                    initialValue: _priority,
                    decoration: const InputDecoration(labelText: 'Prioridad'),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('1 · Baja')),
                      DropdownMenuItem(value: 2, child: Text('2 · Media')),
                      DropdownMenuItem(value: 3, child: Text('3 · Alta')),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _priority = value!),
                  ),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: widget.subjects.any((s) => s.id == _subjectId)
                        ? _subjectId
                        : null,
                    decoration:
                        const InputDecoration(labelText: 'Materia (opcional)'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Sin materia'),
                      ),
                      ...widget.subjects.map(
                        (subject) => DropdownMenuItem(
                          value: subject.id,
                          child: Text(
                            '${subject.courseCode} · ${subject.groupCode} · ${subject.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(
                              () => _subjectId = value == '' ? null : value,
                            ),
                  ),
                  SwitchListTile(
                    title: const Text('Se puede dividir'),
                    value: _divisible,
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _divisible = value),
                  ),
                  TextButton(
                    onPressed: _saving ? null : _pickDue,
                    child: Text(
                      _due == null
                          ? 'Elegir fecha y hora límite'
                          : 'Entrega: ${MaterialLocalizations.of(context).formatMediumDate(_due!)} · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(_due!))}',
                    ),
                  ),
                  if (_error != null)
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar'),
          ),
        ],
      );
}
