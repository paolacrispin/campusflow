import 'package:flutter/material.dart';

import '../../design_system/campus_local_date_time.dart';
import '../../design_system/campus_tokens.dart';
import '../../domain/models/subject.dart';
import '../../domain/repositories/manual_class_repository.dart';
import '../../domain/repositories/subject_repository.dart';
import 'schedule_visibility.dart';

const _days = [
  '',
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

String _time(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
String _date(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String _errorMessage(Object error) {
  if (error is ManualClassAccessDenied) {
    return 'No tienes permiso para modificar esta clase. Vuelve a iniciar sesión o recarga.';
  }
  if (error is ManualClassSubjectNotFound) {
    return 'La materia ya no está disponible. Actualiza la lista e inténtalo de nuevo.';
  }
  if (error is InvalidManualClass) {
    return switch (error.issue) {
      ManualClassIssue.missingSubject => 'Selecciona una materia.',
      ManualClassIssue.invalidWeekday => 'Selecciona un día válido.',
      ManualClassIssue.invalidTimeRange =>
        'La hora de fin debe ser posterior a la de inicio.',
      ManualClassIssue.invalidValidity =>
        'La fecha de fin debe ser igual o posterior a la de inicio.',
      ManualClassIssue.rejectedByDatabase =>
        'La clase fue rechazada. Revisa los datos e inténtalo de nuevo.',
    };
  }
  return 'No se pudo completar la operación. Inténtalo de nuevo.';
}

class ManualClassesSection extends StatefulWidget {
  const ManualClassesSection({
    super.key,
    required this.repository,
    required this.subjectRepository,
    this.onChanged,
    this.isSessionCurrent,
  });

  final ManualClassRepository repository;
  final SubjectRepository subjectRepository;
  final VoidCallback? onChanged;
  final bool Function()? isSessionCurrent;

  @override
  State<ManualClassesSection> createState() => _ManualClassesSectionState();
}

class _ManualClassesSectionState extends State<ManualClassesSection> {
  List<ManualClassBlock> _classes = [];
  List<Subject> _subjects = [];
  bool _loading = true;
  bool _busy = false;
  String? _loadError;
  bool _visible = false;
  int _loadGeneration = 0;
  final _dialogs = CampusDialogHost();
  bool _isCurrent() => mounted && widget.isSessionCurrent?.call() != false;

  @override
  void dispose() {
    _dialogs.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasVisible = _visible;
    _visible = ScheduleVisibility.isVisibleOf(context);
    if (_visible && !wasVisible) _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    bool isCurrent() => _isCurrent() && generation == _loadGeneration;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final subjects = await widget.subjectRepository.getSubjects();
      if (!isCurrent()) return;
      final classes = await widget.repository.getManualClasses();
      if (!isCurrent()) return;
      setState(() {
        _subjects = subjects;
        _classes = classes;
      });
    } catch (_) {
      if (isCurrent()) {
        setState(
          () => _loadError = 'No se pudieron cargar las clases y materias.',
        );
      }
    } finally {
      if (isCurrent()) setState(() => _loading = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _edit([ManualClassBlock? block]) async {
    if (_busy || _loading || !_isCurrent()) return;
    final saved = await _dialogs.show<bool>(
      context,
      (_) => ManualClassForm(
        isSessionCurrent: _isCurrent,
        block: block,
        subjects: _subjects,
        onSave: (value) => block == null
            ? widget.repository.createManualClass(value)
            : widget.repository.updateManualClass(value),
      ),
      dismissible: false,
    );
    if (saved != true || !_isCurrent()) return;
    widget.onChanged?.call();
    _message(block == null ? 'Clase creada.' : 'Clase actualizada.');
    await _load();
  }

  Future<void> _delete(ManualClassBlock block) async {
    if (_busy || _loading || !_isCurrent()) return;
    final confirmed = await _dialogs.show<bool>(
      context,
      (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Eliminar clase'),
        content: const Text(
          '¿Eliminar esta clase manual? Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !_isCurrent()) return;
    setState(() => _busy = true);
    try {
      await widget.repository.deleteManualClass(block.id);
      if (!_isCurrent()) return;
      widget.onChanged?.call();
      setState(() => _classes.removeWhere((item) => item.id == block.id));
      _message('Clase eliminada.');
      // Una recarga iniciada antes del borrado puede contener la clase.
      if (_loading) await _load();
    } catch (error) {
      if (mounted) _message(_errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text(
              'Clases manuales',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            FilledButton.icon(
              key: const ValueKey('new-manual-class'),
              onPressed:
                  _loading || _busy || _loadError != null || _subjects.isEmpty
                      ? null
                      : () => _edit(),
              icon: const Icon(Icons.add),
              label: const Text('Nueva clase'),
            ),
          ],
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_loadError != null) ...[
          Text(_loadError!),
          TextButton(
            onPressed: _loading ? null : _load,
            child: const Text('Reintentar clases'),
          ),
        ],
        if (!_loading && _loadError == null && _subjects.isEmpty)
          const Text('Crea una materia en Materias antes de registrar clases.'),
        if (!_loading && _loadError == null && _classes.isEmpty)
          const Text('Aún no tienes clases manuales.'),
        for (final block in _classes)
          Card(
            key: ValueKey('manual-class-${block.id}'),
            child: ListTile(
              title: Text(
                _subjects
                        .where((s) => s.id == block.subjectId)
                        .map(
                          (s) => '${s.courseCode} · ${s.groupCode} · ${s.name}',
                        )
                        .firstOrNull ??
                    'Materia no disponible',
              ),
              subtitle: Text(
                '${_days[block.weekday]} ${_time(block.startMinute)}–${_time(block.endMinute)}\n'
                'Aula ${block.room ?? 'sin especificar'} · ${_date(block.validFrom)} a ${_date(block.validUntil)}',
              ),
              isThreeLine: true,
              trailing: PopupMenuButton<String>(
                enabled: !_busy && !_loading && _loadError == null,
                onSelected: (action) =>
                    action == 'edit' ? _edit(block) : _delete(block),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Editar clase')),
                  PopupMenuItem(value: 'delete', child: Text('Eliminar clase')),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class ManualClassForm extends StatefulWidget {
  const ManualClassForm({
    super.key,
    this.isSessionCurrent,
    required this.block,
    required this.subjects,
    required this.onSave,
  });
  final ManualClassBlock? block;
  final List<Subject> subjects;
  final bool Function()? isSessionCurrent;
  final Future<ManualClassBlock> Function(ManualClassBlock) onSave;

  @override
  State<ManualClassForm> createState() => _ManualClassFormState();
}

class _ManualClassFormState extends State<ManualClassForm> {
  final _form = GlobalKey<FormState>();
  final _datePicker = CampusDialogHost();
  bool _isCurrent() => mounted && widget.isSessionCurrent?.call() != false;
  late final TextEditingController _start;
  late final TextEditingController _end;
  late final TextEditingController _room;
  String? _subjectId;
  int? _weekday;
  DateTime? _from;
  DateTime? _until;
  bool _saving = false;
  bool _showDateErrors = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final block = widget.block;
    _subjectId = block?.subjectId;
    _weekday = block?.weekday;
    _from = block?.validFrom;
    _until = block?.validUntil;
    _start = TextEditingController(
      text: block == null ? '' : _time(block.startMinute),
    );
    _end = TextEditingController(
      text: block == null ? '' : _time(block.endMinute),
    );
    _room = TextEditingController(text: block?.room ?? '');
  }

  @override
  void dispose() {
    _datePicker.dispose();
    _start.dispose();
    _end.dispose();
    _room.dispose();
    super.dispose();
  }

  int? _parseTime(String value, {bool end = false}) {
    final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) return null;
    final hours = int.parse(match[1]!);
    final minutes = int.parse(match[2]!);
    if (minutes > 59 || hours > 24 || (hours == 24 && minutes != 0))
      return null;
    if (!end && hours == 24) return null;
    return hours * 60 + minutes;
  }

  Future<void> _pickDate({required bool end}) async {
    final selected = await _datePicker.pickLocalDate(
      context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      initial: (end ? _until : _from) ?? _from ?? DateTime.now(),
      title: end ? 'Fin de vigencia' : 'Inicio de vigencia',
    );
    if (!_isCurrent() || selected == null) return;
    setState(() {
      if (end) {
        _until = selected;
      } else {
        _from = selected;
      }
    });
  }

  Future<void> _save() async {
    if (_saving || !_isCurrent()) return;
    setState(() {
      _showDateErrors = true;
      _error = null;
    });
    if (!_form.currentState!.validate() || _from == null || _until == null)
      return;
    if (_until!.isBefore(_from!)) {
      setState(
        () => _error =
            'La fecha de fin debe ser igual o posterior a la de inicio.',
      );
      return;
    }
    late ManualClassBlock block;
    try {
      block = ManualClassBlock(
        id: widget.block?.id ?? '',
        subjectId: _subjectId!,
        weekday: _weekday!,
        startMinute: _parseTime(_start.text)!,
        endMinute: _parseTime(_end.text, end: true)!,
        validFrom: _from!,
        validUntil: _until!,
        room: _room.text,
      );
    } catch (error) {
      setState(() => _error = _errorMessage(error));
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(block);
      if (_isCurrent()) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        insetPadding: const EdgeInsets.all(CampusSpace.sm),
        title: Text(
          widget.block == null ? 'Nueva clase manual' : 'Editar clase manual',
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    key: const ValueKey('class-subject'),
                    isExpanded: true,
                    initialValue: widget.subjects.any((s) => s.id == _subjectId)
                        ? _subjectId
                        : null,
                    decoration:
                        const InputDecoration(labelText: 'Materia y grupo'),
                    items: [
                      for (final s in widget.subjects)
                        DropdownMenuItem(
                          value: s.id,
                          child: Text(
                            '${s.courseCode} · ${s.groupCode} · ${s.name}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _subjectId = value),
                    validator: (_) => _subjectId == null ||
                            !widget.subjects.any((s) => s.id == _subjectId)
                        ? 'Selecciona una materia.'
                        : null,
                  ),
                  DropdownButtonFormField<int>(
                    key: const ValueKey('class-day'),
                    isExpanded: true,
                    itemHeight: null,
                    initialValue: _weekday,
                    decoration: const InputDecoration(labelText: 'Día'),
                    items: [
                      for (var day = 1; day <= 7; day++)
                        DropdownMenuItem(value: day, child: Text(_days[day])),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _weekday = value),
                    validator: (_) =>
                        _weekday == null ? 'Selecciona un día.' : null,
                  ),
                  TextFormField(
                    key: const ValueKey('class-start'),
                    controller: _start,
                    keyboardType: TextInputType.datetime,
                    decoration: const InputDecoration(
                      labelText: 'Inicio (HH:mm)',
                      hintText: '08:00',
                    ),
                    validator: (value) => _parseTime(value ?? '') == null
                        ? 'Usa HH:mm entre 00:00 y 23:59.'
                        : null,
                  ),
                  TextFormField(
                    key: const ValueKey('class-end'),
                    controller: _end,
                    keyboardType: TextInputType.datetime,
                    decoration: const InputDecoration(
                      labelText: 'Fin (HH:mm)',
                      hintText: '09:30',
                    ),
                    validator: (value) {
                      final minute = _parseTime(value ?? '', end: true);
                      if (minute == null)
                        return 'Usa HH:mm entre 00:00 y 24:00.';
                      final start = _parseTime(_start.text);
                      if (start != null && minute <= start)
                        return 'El fin debe ser posterior al inicio.';
                      return null;
                    },
                  ),
                  TextFormField(
                    key: const ValueKey('class-room'),
                    controller: _room,
                    decoration:
                        const InputDecoration(labelText: 'Aula (opcional)'),
                  ),
                  TextButton.icon(
                    key: const ValueKey('class-from'),
                    onPressed: _saving ? null : () => _pickDate(end: false),
                    icon: const Icon(Icons.event),
                    label: Text(
                      _from == null
                          ? 'Elegir inicio de vigencia'
                          : 'Inicio: ${_date(_from!)}',
                    ),
                  ),
                  if (_showDateErrors && _from == null)
                    const Text('Selecciona la fecha de inicio.'),
                  TextButton.icon(
                    key: const ValueKey('class-until'),
                    onPressed: _saving ? null : () => _pickDate(end: true),
                    icon: const Icon(Icons.event),
                    label: Text(
                      _until == null
                          ? 'Elegir fin de vigencia'
                          : 'Fin: ${_date(_until!)}',
                    ),
                  ),
                  if (_showDateErrors && _until == null)
                    const Text('Selecciona la fecha de fin.'),
                  if (_error != null)
                    Text(
                      _error!,
                      style:
                          TextStyle(color: Theme.of(context).colorScheme.error),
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
            key: const ValueKey('save-manual-class'),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar'),
          ),
        ],
      );
}
