import 'package:flutter/material.dart';

import '../../design_system/campus_components.dart';
import '../../design_system/campus_local_date_time.dart';
import '../../design_system/campus_theme.dart';
import '../../design_system/campus_tokens.dart';
import '../../domain/models/subject.dart';
import '../../domain/models/task_item.dart';
import '../../domain/repositories/subject_repository.dart';
import 'task_form_dialog.dart';
import 'tasks_controller.dart';

enum _TaskFilter {
  all('Todas'),
  pending('Pendientes'),
  completed('Completadas');

  const _TaskFilter(this.label);
  final String label;
}

class TasksScreen extends StatefulWidget {
  const TasksScreen({
    super.key,
    required this.controller,
    required this.userId,
    this.subjectRepository,
    this.onRecordStudy,
    this.refreshVersion = 0,
    this.isSessionCurrent,
  });

  final TasksController controller;
  final String userId;
  final SubjectRepository? subjectRepository;
  final ValueChanged<TaskItem>? onRecordStudy;
  final int refreshVersion;
  final bool Function()? isSessionCurrent;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final _search = TextEditingController();
  final _dialogs = CampusDialogHost();
  var _filter = _TaskFilter.all;
  List<Subject>? _subjects;
  Future<void>? _subjectLoad;
  bool _subjectLoadFailed = false;

  bool _isCurrent() => mounted && widget.isSessionCurrent?.call() != false;

  @override
  void initState() {
    super.initState();
    widget.controller.load();
    _loadSubjects();
  }

  @override
  void didUpdateWidget(covariant TasksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.refreshVersion != widget.refreshVersion) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_isCurrent()) widget.controller.load();
      });
    }
  }

  @override
  void dispose() {
    _dialogs.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadSubjects() =>
      _subjectLoad ??= _readSubjects().whenComplete(() => _subjectLoad = null);

  Future<void> _readSubjects() async {
    final repository = widget.subjectRepository;
    if (repository == null || !_isCurrent()) return;
    try {
      final subjects = await repository.getSubjects();
      if (_isCurrent()) {
        setState(() {
          _subjects = subjects;
          _subjectLoadFailed = false;
        });
      }
    } catch (_) {
      if (_isCurrent()) setState(() => _subjectLoadFailed = true);
    }
  }

  void _message(String message) {
    if (_isCurrent()) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _edit([TaskItem? task]) async {
    if (!_isCurrent() || !widget.controller.canWrite) return;
    if (widget.subjectRepository != null && _subjects == null) {
      await _loadSubjects();
      if (!_isCurrent()) return;
      if (_subjects == null) {
        _message('No se pudieron cargar las materias. Intenta de nuevo.');
        return;
      }
    }
    final userId = widget.userId;
    final subjects = _subjects ?? const <Subject>[];
    final saved = await _dialogs.show<bool>(
      context,
      (_) => TaskFormDialog(
        task: task,
        userId: userId,
        subjects: subjects,
        isSessionCurrent: _isCurrent,
        controller: widget.controller,
      ),
    );
    if (saved == true) {
      _message(task == null ? 'Tarea creada.' : 'Tarea actualizada.');
    }
  }

  Future<void> _toggle(TaskItem task) async {
    if (!_isCurrent() || !widget.controller.canWrite) return;
    final completed = !task.isCompleted;
    final ok = await widget.controller.setCompleted(task, completed);
    if (ok) {
      _message(completed ? 'Tarea completada.' : 'Tarea reabierta.');
    } else if (widget.controller.issue case final issue?) {
      _message(taskIssueMessage(issue));
    }
  }

  Future<void> _delete(TaskItem task) async {
    if (!_isCurrent() || !widget.controller.canWrite) return;
    final confirmed = await _dialogs.show<bool>(
      context,
      (context) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(CampusSpace.sm),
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
    if (confirmed != true || !_isCurrent() || !widget.controller.canWrite) {
      return;
    }
    final ok = await widget.controller.delete(task);
    if (ok) {
      _message('Tarea eliminada.');
    } else if (widget.controller.issue case final issue?) {
      _message(taskIssueMessage(issue));
    }
  }

  String _normalize(String value) => value
      .toLowerCase()
      .trim()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ü', 'u');

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          final state = widget.controller;
          final countDone =
              state.tasks.where((task) => task.isCompleted).length;
          final subjects = {
            for (final subject in _subjects ?? <Subject>[])
              subject.id: subject.name,
          };
          final query = _normalize(_search.text);
          final visible = state.tasks.where((task) {
            final matchesFilter = switch (_filter) {
              _TaskFilter.all => true,
              _TaskFilter.pending => !task.isCompleted,
              _TaskFilter.completed => task.isCompleted,
            };
            return matchesFilter &&
                (_normalize(task.title).contains(query) ||
                    _normalize(subjects[task.subjectId] ?? '').contains(query));
          }).toList();
          final hasTasks = state.tasks.isNotEmpty;
          return LayoutBuilder(
            builder: (context, constraints) {
              final twoColumns = constraints.maxWidth >=
                  900 * MediaQuery.textScalerOf(context).scale(16) / 16;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: CustomScrollView(
                    key: const ValueKey('tasks-page-scroll'),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.all(CampusSpace.md),
                        sliver: SliverToBoxAdapter(
                          child: _header(
                            context,
                            pending: state.tasks.length - countDone,
                            completed: countDone,
                            showCounts: hasTasks ||
                                (!state.loading && !state.loadFailed),
                          ),
                        ),
                      ),
                      if (state.loading ||
                          state.busy ||
                          state.loadFailed ||
                          _subjectLoadFailed)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(
                            CampusSpace.md,
                            0,
                            CampusSpace.md,
                            CampusSpace.md,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (state.loading || state.busy)
                                  const LinearProgressIndicator(
                                    semanticsLabel: 'Actualizando tareas',
                                  ),
                                if (state.loadFailed)
                                  _LoadNotice(
                                    message: state.error ??
                                        'No se pudieron cargar las tareas.',
                                    onRetry: state.load,
                                  ),
                                if (_subjectLoadFailed) ...[
                                  const SizedBox(height: CampusSpace.xs),
                                  _LoadNotice(
                                    message:
                                        'No se pudieron cargar las materias.',
                                    onRetry: _loadSubjects,
                                    retryLabel: 'Reintentar materias',
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      if (visible.isNotEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(
                            CampusSpace.md,
                            0,
                            CampusSpace.md,
                            CampusSpace.xl,
                          ),
                          sliver: SliverList.separated(
                            itemCount: twoColumns
                                ? (visible.length + 1) ~/ 2
                                : visible.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: CampusSpace.sm),
                            itemBuilder: (context, index) {
                              Widget card(TaskItem task) => _TaskCard(
                                    task: task,
                                    subject: subjects[task.subjectId],
                                    busy: !state.canWrite,
                                    onStudy: widget.onRecordStudy,
                                    onEdit: () => _edit(task),
                                    onToggle: () => _toggle(task),
                                    onDelete: () => _delete(task),
                                  );
                              if (!twoColumns) return card(visible[index]);
                              final first = index * 2;
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: card(visible[first])),
                                  const SizedBox(width: CampusSpace.sm),
                                  Expanded(
                                    child: first + 1 < visible.length
                                        ? card(visible[first + 1])
                                        : const SizedBox(),
                                  ),
                                ],
                              );
                            },
                          ),
                        )
                      else if (!state.loading &&
                          (hasTasks || !state.loadFailed))
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: CampusSpace.md,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: CampusCard(
                              child: Text(
                                hasTasks
                                    ? 'No hay tareas que coincidan con tu búsqueda o filtro.'
                                    : 'Aún no tienes tareas.',
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );

  Widget _header(
    BuildContext context, {
    required int pending,
    required int completed,
    required bool showCounts,
  }) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: CampusSpace.md,
          runSpacing: CampusSpace.sm,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text('Mis tareas', style: text.displaySmall),
                ),
                const SizedBox(height: CampusSpace.xxs),
                const Text('Organiza lo que tienes por hacer, a tu ritmo.'),
              ],
            ),
            FilledButton.icon(
              style: CampusTheme.featuredButton,
              onPressed: widget.controller.canWrite ? _edit : null,
              icon: const Icon(Icons.add),
              label: const Text('Nueva tarea'),
            ),
          ],
        ),
        const SizedBox(height: CampusSpace.md),
        if (showCounts) ...[
          Wrap(
            spacing: CampusSpace.sm,
            runSpacing: CampusSpace.xs,
            children: [
              CampusStatusChip(
                label: pending == 1 ? '1 pendiente' : '$pending pendientes',
                tone: CampusTone.info,
                icon: Icons.pending_actions,
              ),
              CampusStatusChip(
                label:
                    completed == 1 ? '1 completada' : '$completed completadas',
                tone: CampusTone.success,
                icon: Icons.task_alt,
              ),
            ],
          ),
          const SizedBox(height: CampusSpace.md),
        ],
        TextField(
          controller: _search,
          decoration: InputDecoration(
            labelText: 'Buscar por título o materia',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Limpiar búsqueda',
                    onPressed: () => setState(_search.clear),
                    icon: const Icon(Icons.close),
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: CampusSpace.sm),
        Wrap(
          spacing: CampusSpace.xs,
          runSpacing: CampusSpace.xs,
          children: [
            for (final filter in _TaskFilter.values)
              ChoiceChip(
                label: Text(filter.label),
                selected: _filter == filter,
                showCheckmark: true,
                onSelected: (_) => setState(() => _filter = filter),
              ),
          ],
        ),
      ],
    );
  }
}

class _LoadNotice extends StatelessWidget {
  const _LoadNotice({
    required this.message,
    required this.onRetry,
    this.retryLabel = 'Reintentar',
  });

  final String message;
  final VoidCallback onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) => CampusNotice(
        title: message,
        message: '',
        tone: CampusTone.danger,
        icon: Icons.error_outline,
        action: TextButton(onPressed: onRetry, child: Text(retryLabel)),
      );
}

enum _TaskAction { edit, toggle, delete }

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.subject,
    required this.busy,
    required this.onStudy,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final TaskItem task;
  final String? subject;
  final bool busy;
  final ValueChanged<TaskItem>? onStudy;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final (priority, tone) = switch (task.priority) {
      3 => ('Alta', CampusTone.danger),
      2 => ('Media', CampusTone.warning),
      _ => ('Baja', CampusTone.neutral),
    };
    final canStudy =
        onStudy != null && !task.isCompleted && task.remainingMinutes > 0;
    final covered = task.estimatedMinutes - task.remainingMinutes;
    return CampusCard(
      key: ValueKey('task-card-${task.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(task.title, style: theme.titleLarge),
                    ),
                    if (subject != null)
                      Text(subject!, style: theme.bodyMedium),
                  ],
                ),
              ),
              PopupMenuButton<_TaskAction>(
                tooltip: 'Acciones de la tarea',
                enabled: !busy,
                onSelected: (action) => switch (action) {
                  _TaskAction.edit => onEdit(),
                  _TaskAction.toggle => onToggle(),
                  _TaskAction.delete => onDelete(),
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: _TaskAction.edit,
                    child: Text('Editar'),
                  ),
                  PopupMenuItem(
                    value: _TaskAction.toggle,
                    child: Text(task.isCompleted ? 'Reabrir' : 'Completar'),
                  ),
                  const PopupMenuItem(
                    value: _TaskAction.delete,
                    child: Text('Eliminar'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: CampusSpace.xs),
          Wrap(
            spacing: CampusSpace.xs,
            runSpacing: CampusSpace.xs,
            children: [
              CampusStatusChip(
                label: 'Prioridad: $priority',
                tone: tone,
                icon: Icons.flag_outlined,
              ),
              if (task.isCompleted)
                const CampusStatusChip(
                  label: 'Completada',
                  tone: CampusTone.success,
                  icon: Icons.task_alt,
                ),
            ],
          ),
          const SizedBox(height: CampusSpace.sm),
          Text('Vence el ${campusLocalDateTimeLabel(task.dueAt.toLocal())}'),
          const SizedBox(height: CampusSpace.xxs),
          Wrap(
            spacing: CampusSpace.md,
            runSpacing: CampusSpace.xxs,
            children: [
              Text('${task.estimatedMinutes} min estimados'),
              Text(
                task.remainingMinutes == 0
                    ? 'Sin minutos pendientes'
                    : '${task.remainingMinutes} min restantes',
                style: theme.labelLarge,
              ),
            ],
          ),
          if (task.estimatedMinutes > 0 && covered >= 0) ...[
            const SizedBox(height: CampusSpace.sm),
            CampusProgress(
              label: 'Tiempo estimado cubierto',
              value: covered / task.estimatedMinutes,
              valueLabel: '$covered de ${task.estimatedMinutes} min',
            ),
          ],
          if (canStudy) ...[
            const SizedBox(height: CampusSpace.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: busy ? null : () => onStudy?.call(task),
                icon: const Icon(Icons.add_task),
                label: const Text('Registrar avance'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
