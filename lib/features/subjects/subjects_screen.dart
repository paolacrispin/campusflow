import 'package:flutter/material.dart';

import '../../design_system/campus_components.dart';
import '../../design_system/campus_form_editor.dart';
import '../../design_system/campus_local_date_time.dart';
import '../../design_system/campus_theme.dart';
import '../../design_system/campus_tokens.dart';
import '../../domain/models/subject.dart';
import 'subjects_controller.dart';

enum _SubjectAction { edit, delete }

class SubjectsScreen extends StatefulWidget {
  const SubjectsScreen({
    super.key,
    required this.controller,
    required this.userId,
  });

  final SubjectsController controller;
  final String userId;

  @override
  State<SubjectsScreen> createState() => _SubjectsScreenState();
}

class _SubjectsScreenState extends State<SubjectsScreen> {
  final _dialogs = CampusDialogHost();
  final _search = TextEditingController();

  SubjectsController get _controller => widget.controller;
  bool get _isCurrent => mounted && _controller.isCurrent;

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    _dialogs.dispose();
    _search.dispose();
    super.dispose();
  }

  void _message(String value) {
    if (_isCurrent) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<void> _edit([Subject? subject]) async {
    if (!_isCurrent || _controller.busy || _controller.loading) return;
    final saved = await _dialogs.show<bool>(
      context,
      (_) => SubjectFormDialog(
        subject: subject,
        userId: widget.userId,
        isSessionCurrent: () => _isCurrent,
        onSave: (value) => _controller.save(value, editing: subject != null),
        errorMessage: () => _controller.error,
      ),
      dismissible: false,
    );
    if (saved == true) {
      _message(subject == null ? 'Materia creada.' : 'Materia actualizada.');
    }
  }

  Future<void> _delete(Subject subject) async {
    if (!_isCurrent || _controller.busy || _controller.loading) return;
    final confirmed = await _dialogs.show<bool>(
      context,
      (context) => AlertDialog(
        scrollable: true,
        title: const Text('Eliminar materia'),
        content: Text(
          '¿Eliminar «${subject.name}» (${subject.courseCode} · Grupo ${subject.groupCode})?',
        ),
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
    if (confirmed != true || !_isCurrent) return;
    final deleted = await _controller.delete(subject);
    _message(
      deleted
          ? 'Materia eliminada.'
          : _controller.error ?? 'No se pudo eliminar la materia.',
    );
  }

  String _normalize(String value) => value
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ü', 'u');

  List<Subject> _filter(List<Subject> subjects) {
    final query = _normalize(_search.text.trim())
        .replaceAll(' · ', ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
    if (query.isEmpty) return subjects;

    return subjects.where((subject) {
      final code = subject.courseCode;
      final group = subject.groupCode;
      return [
        subject.name,
        '$code $group',
        '$code grupo $group',
      ].any((value) => _normalize(value).contains(query));
    }).toList();
  }

  void _clearSearch() => setState(_search.clear);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final text = Theme.of(context).textTheme;
          final total = _controller.subjects.length;
          final visible = _filter(_controller.subjects);
          final hasList = !_controller.loading && !_controller.loadFailed;
          final canManage = !_controller.loading && !_controller.busy;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final padding =
                      constraints.maxWidth < CampusBreakpoints.tablet
                          ? CampusSpace.md
                          : CampusSpace.xl;
                  final width = constraints.maxWidth - 2 * padding;
                  final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                  final columns = ((width + CampusSpace.md) /
                          (288 * scale + CampusSpace.md))
                      .floor()
                      .clamp(1, 3);
                  return CustomScrollView(
                    key: const ValueKey('subjects-scroll'),
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          padding,
                          padding,
                          padding,
                          CampusSpace.md,
                        ),
                        sliver: SliverList.list(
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
                                      child: Text(
                                        'Mis materias',
                                        style: text.displaySmall,
                                      ),
                                    ),
                                    const Text('Tu semestre, organizado'),
                                  ],
                                ),
                                FilledButton.icon(
                                  style: CampusTheme.featuredButton,
                                  onPressed: canManage ? _edit : null,
                                  icon: const Icon(Icons.add),
                                  label: const Text('Nueva materia'),
                                ),
                              ],
                            ),
                            if (_controller.busy)
                              const Padding(
                                padding: EdgeInsets.only(top: CampusSpace.md),
                                child: LinearProgressIndicator(
                                  semanticsLabel: 'Actualizando materias',
                                ),
                              ),
                            const SizedBox(height: CampusSpace.md),
                            if (_controller.loading)
                              const CampusNotice(
                                title: 'Cargando materias…',
                                message:
                                    'Consultando tus materias registradas.',
                                tone: CampusTone.neutral,
                                icon: Icons.menu_book_outlined,
                                loading: true,
                              )
                            else if (_controller.loadFailed)
                              CampusNotice(
                                title: 'No se pudieron cargar las materias.',
                                message:
                                    'Reintenta para ver tus materias registradas.',
                                tone: CampusTone.danger,
                                icon: Icons.error_outline,
                                action: TextButton(
                                  onPressed: _controller.load,
                                  child: const Text('Reintentar'),
                                ),
                              ),
                            if (hasList) ...[
                              _SubjectsSummary(total: total),
                              const SizedBox(height: CampusSpace.md),
                              if (total == 0)
                                const CampusNotice(
                                  title: 'Aún no tienes materias.',
                                  message:
                                      'Crea una materia o importa tu horario desde Agenda.',
                                  tone: CampusTone.neutral,
                                  icon: Icons.menu_book_outlined,
                                )
                              else ...[
                                CampusFormField(
                                  label: 'Buscar materias',
                                  child: TextField(
                                    key: const ValueKey('search-subjects'),
                                    controller: _search,
                                    onChanged: (_) => setState(() {}),
                                    decoration: InputDecoration(
                                      hintText: 'Nombre, código o grupo',
                                      prefixIcon: const Icon(Icons.search),
                                      suffixIcon: _search.text.isEmpty
                                          ? null
                                          : IconButton(
                                              onPressed: _clearSearch,
                                              icon: const Icon(Icons.close),
                                              tooltip: 'Limpiar búsqueda',
                                            ),
                                    ),
                                  ),
                                ),
                                if (_controller.taskLoadFailed) ...[
                                  const SizedBox(height: CampusSpace.md),
                                  CampusNotice(
                                    title:
                                        'No se pudieron cargar las tareas pendientes.',
                                    message:
                                        'Reintenta para consultar el conteo por materia.',
                                    tone: CampusTone.danger,
                                    icon: Icons.error_outline,
                                    action: TextButton(
                                      onPressed: _controller.load,
                                      child: const Text('Reintentar conteos'),
                                    ),
                                  ),
                                ] else if (_controller.loadingCounts) ...[
                                  const SizedBox(height: CampusSpace.md),
                                  const LinearProgressIndicator(
                                    semanticsLabel:
                                        'Cargando tareas pendientes',
                                  ),
                                ],
                                if (visible.isEmpty) ...[
                                  const SizedBox(height: CampusSpace.md),
                                  CampusNotice(
                                    title: 'No hay materias que coincidan.',
                                    message:
                                        'Prueba con otro nombre, código o grupo.',
                                    tone: CampusTone.neutral,
                                    icon: Icons.search_off_outlined,
                                    action: TextButton(
                                      onPressed: _clearSearch,
                                      child: const Text('Limpiar búsqueda'),
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ],
                        ),
                      ),
                      if (hasList && visible.isNotEmpty)
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            padding,
                            0,
                            padding,
                            padding,
                          ),
                          sliver: SliverList.builder(
                            itemCount:
                                (visible.length + columns - 1) ~/ columns,
                            itemBuilder: (context, row) => Padding(
                              padding: const EdgeInsets.only(
                                bottom: CampusSpace.md,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: CampusSpace.md,
                                children: [
                                  for (var column = 0;
                                      column < columns;
                                      column++)
                                    Expanded(
                                      child: row * columns + column <
                                              visible.length
                                          ? _card(
                                              visible[row * columns + column],
                                              canManage,
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          );
        },
      );

  Widget _card(Subject subject, bool canManage) => _SubjectCard(
        key: ValueKey('subject-card-${subject.id}'),
        subject: subject,
        pending: _controller.pendingCount(subject.id),
        onAction: !canManage
            ? null
            : (action) {
                switch (action) {
                  case _SubjectAction.edit:
                    _edit(subject);
                  case _SubjectAction.delete:
                    _delete(subject);
                }
              },
      );
}

class _SubjectsSummary extends StatelessWidget {
  const _SubjectsSummary({required this.total});

  final int total;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: CampusColors.mint,
        borderRadius: BorderRadius.circular(CampusRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(CampusSpace.md),
        child: Row(
          children: [
            const Icon(Icons.menu_book_outlined, color: CampusColors.green),
            const SizedBox(width: CampusSpace.sm),
            Expanded(
              child: Text(
                total == 1
                    ? '1 materia registrada'
                    : '$total materias registradas',
                style: text.titleMedium?.copyWith(color: CampusColors.green),
                key: const ValueKey('subjects-total'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubjectCard extends StatelessWidget {
  const _SubjectCard({
    super.key,
    required this.subject,
    required this.pending,
    required this.onAction,
  });

  final Subject subject;
  final int? pending;
  final ValueChanged<_SubjectAction>? onAction;

  static const _pastels = [
    CampusColors.softBlue,
    CampusColors.mint,
    CampusColors.lavender,
    CampusColors.amber,
    CampusColors.sky,
    CampusColors.pink,
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final paletteIndex = subject.id.codeUnits.fold(
      0,
      (index, unit) => (31 * index + unit) % _pastels.length,
    );
    final instructor = subject.instructor;
    return CampusCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: CampusSpace.xs,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              DecoratedBox(
                key: ValueKey('subject-color-${subject.id}'),
                decoration: BoxDecoration(
                  color: _pastels[paletteIndex],
                  borderRadius: BorderRadius.circular(CampusRadius.control),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(CampusSpace.sm),
                  child: Icon(Icons.auto_stories_outlined, size: 22),
                ),
              ),
              PopupMenuButton<_SubjectAction>(
                enabled: onAction != null,
                tooltip:
                    'Acciones de ${subject.name}, grupo ${subject.groupCode}',
                onSelected: onAction,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: _SubjectAction.edit,
                    child: Text('Editar'),
                  ),
                  PopupMenuItem(
                    value: _SubjectAction.delete,
                    child: Text('Eliminar'),
                  ),
                ],
              ),
            ],
          ),
          Text(subject.name, style: text.titleLarge),
          Text(
            '${subject.courseCode} · Grupo ${subject.groupCode}',
            style: text.labelLarge?.copyWith(color: CampusColors.secondaryText),
          ),
          if (instructor != null && instructor.trim().isNotEmpty)
            Text('Docente: $instructor', style: text.bodySmall),
          if (pending case final count?)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.checklist,
                  size: 20,
                  color: CampusColors.green,
                ),
                const SizedBox(width: CampusSpace.xs),
                Expanded(
                  child: Text(
                    count == 1
                        ? '1 tarea pendiente'
                        : '$count tareas pendientes',
                    style: text.bodySmall,
                    key: ValueKey('subject-pending-${subject.id}'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class SubjectFormDialog extends StatefulWidget {
  const SubjectFormDialog({
    super.key,
    this.subject,
    required this.userId,
    required this.isSessionCurrent,
    required this.onSave,
    required this.errorMessage,
  });

  final Subject? subject;
  final String userId;
  final bool Function() isSessionCurrent;
  final Future<bool> Function(Subject) onSave;
  final String? Function() errorMessage;

  @override
  State<SubjectFormDialog> createState() => _SubjectFormDialogState();
}

class _SubjectFormDialogState extends State<SubjectFormDialog> {
  final _form = GlobalKey<FormState>();
  late final _code = TextEditingController(text: widget.subject?.courseCode);
  late final _group = TextEditingController(text: widget.subject?.groupCode);
  late final _name = TextEditingController(text: widget.subject?.name);
  late final _instructor = TextEditingController(
    text: widget.subject?.instructor,
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _group.dispose();
    _name.dispose();
    _instructor.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !widget.isSessionCurrent()) return;
    if (!CampusFormEditor.validate(_form)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final instructor = _instructor.text.trim();
    final saved = await widget.onSave(
      Subject(
        id: widget.subject?.id ?? '',
        userId: widget.userId,
        courseCode: _code.text.trim(),
        groupCode: _group.text.trim(),
        name: _name.text.trim(),
        instructor: instructor.isEmpty ? null : instructor,
      ),
    );
    if (!mounted || !widget.isSessionCurrent()) return;
    if (saved) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = widget.errorMessage() ?? 'No se pudo guardar la materia.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => CampusFormEditor(
        title: widget.subject == null ? 'Nueva materia' : 'Editar materia',
        formKey: _form,
        saving: _saving,
        error: _error,
        saveKey: const ValueKey('save-subject'),
        onSave: _save,
        fields: [
          _field('Código', _code, 'subject-code'),
          _field('Grupo', _group, 'subject-group'),
          _field('Nombre', _name, 'subject-name'),
          _field(
            'Docente (opcional)',
            _instructor,
            'subject-instructor',
            optional: true,
          ),
        ],
      );

  Widget _field(
    String label,
    TextEditingController controller,
    String key, {
    bool optional = false,
  }) =>
      CampusFormField(
        label: label,
        child: TextFormField(
          key: ValueKey(key),
          controller: controller,
          enabled: !_saving,
          textInputAction:
              optional ? TextInputAction.done : TextInputAction.next,
          validator: optional ? null : _required,
        ),
      );

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Campo obligatorio.' : null;
}
