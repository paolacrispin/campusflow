import 'package:flutter/material.dart';
import '../../domain/models/subject.dart';
import 'subjects_controller.dart';

class SubjectsScreen extends StatefulWidget {
  final SubjectsController controller;
  final String userId;
  const SubjectsScreen({
    super.key,
    required this.controller,
    required this.userId,
  });

  @override
  State<SubjectsScreen> createState() => _SubjectsScreenState();
}

class _SubjectsScreenState extends State<SubjectsScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.load();
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _edit([Subject? subject]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => SubjectFormDialog(
        subject: subject,
        userId: widget.userId,
        onSave: (value) =>
            widget.controller.save(value, editing: subject != null),
        errorMessage: () => widget.controller.error,
      ),
    );
    if (mounted && saved == true)
      _message(subject == null ? 'Materia creada.' : 'Materia actualizada.');
  }

  Future<void> _delete(Subject subject) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar materia'),
        content: Text('¿Eliminar “${subject.name}”?'),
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
    final ok = await widget.controller.delete(subject);
    if (mounted) _message(ok ? 'Materia eliminada.' : widget.controller.error!);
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
                            'Materias',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: state.busy ? null : () => _edit(),
                          icon: const Icon(Icons.add),
                          label: const Text('Nueva materia'),
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'Vista preliminar: las materias se pierden al cerrar sesión.',
                    ),
                  ),
                  if (state.loadFailed && state.subjects.isNotEmpty)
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
                        : state.loadFailed && state.subjects.isEmpty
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
                            : state.subjects.isEmpty
                                ? const Center(
                                    child: Text('Aún no tienes materias.'),
                                  )
                                : ListView.builder(
                                    itemCount: state.subjects.length,
                                    itemBuilder: (context, index) {
                                      final subject = state.subjects[index];
                                      return Card(
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 4,
                                        ),
                                        child: ListTile(
                                          title: Text(subject.name),
                                          subtitle: Text(
                                            '${subject.courseCode} · Grupo ${subject.groupCode}${subject.instructor == null || subject.instructor!.isEmpty ? '' : '\n${subject.instructor}'}',
                                          ),
                                          trailing: PopupMenuButton<String>(
                                            enabled: !state.busy,
                                            onSelected: (action) {
                                              if (action == 'edit')
                                                _edit(subject);
                                              if (action == 'delete')
                                                _delete(subject);
                                            },
                                            itemBuilder: (_) => const [
                                              PopupMenuItem(
                                                value: 'edit',
                                                child: Text('Editar'),
                                              ),
                                              PopupMenuItem(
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

class SubjectFormDialog extends StatefulWidget {
  final Subject? subject;
  final String userId;
  final Future<bool> Function(Subject) onSave;
  final String? Function() errorMessage;
  const SubjectFormDialog({
    super.key,
    this.subject,
    required this.userId,
    required this.onSave,
    required this.errorMessage,
  });

  @override
  State<SubjectFormDialog> createState() => _SubjectFormDialogState();
}

class _SubjectFormDialogState extends State<SubjectFormDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _code;
  late final TextEditingController _group;
  late final TextEditingController _name;
  late final TextEditingController _instructor;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _code = TextEditingController(text: widget.subject?.courseCode ?? '');
    _group = TextEditingController(text: widget.subject?.groupCode ?? '');
    _name = TextEditingController(text: widget.subject?.name ?? '');
    _instructor = TextEditingController(text: widget.subject?.instructor ?? '');
  }

  @override
  void dispose() {
    _code.dispose();
    _group.dispose();
    _name.dispose();
    _instructor.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final subject = Subject(
      id: widget.subject?.id ?? '',
      userId: widget.userId,
      courseCode: _code.text.trim(),
      groupCode: _group.text.trim(),
      name: _name.text.trim(),
      instructor:
          _instructor.text.trim().isEmpty ? null : _instructor.text.trim(),
    );
    final ok = await widget.onSave(subject);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = widget.errorMessage() ?? 'No se pudo guardar la materia.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title:
            Text(widget.subject == null ? 'Nueva materia' : 'Editar materia'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _code,
                    decoration: const InputDecoration(labelText: 'Código'),
                    validator: _required,
                  ),
                  TextFormField(
                    controller: _group,
                    decoration: const InputDecoration(labelText: 'Grupo'),
                    validator: _required,
                  ),
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Nombre'),
                    validator: _required,
                  ),
                  TextFormField(
                    controller: _instructor,
                    decoration: const InputDecoration(
                      labelText: 'Docente (opcional)',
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

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Campo obligatorio.' : null;
}
