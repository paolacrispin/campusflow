import 'package:flutter/material.dart';

import '../../design_system/campus_local_date_time.dart';
import '../../design_system/campus_tokens.dart';
import '../schedule/schedule_visibility.dart';

import '../../domain/repositories/personal_block_repository.dart';
import 'personal_blocks_controller.dart';

const _days = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

String _date(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String _time(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

class PersonalBlocksSection extends StatefulWidget {
  const PersonalBlocksSection({
    super.key,
    required this.repository,
    this.onChanged,
    this.isSessionCurrent,
  });
  final PersonalBlockRepository repository;
  final VoidCallback? onChanged;
  final bool Function()? isSessionCurrent;

  @override
  State<PersonalBlocksSection> createState() => _PersonalBlocksSectionState();
}

class _PersonalBlocksSectionState extends State<PersonalBlocksSection> {
  late final PersonalBlocksController controller =
      PersonalBlocksController(widget.repository);
  final _dialogs = CampusDialogHost();
  bool _visible = false;
  bool _isCurrent() => mounted && widget.isSessionCurrent?.call() != false;

  @override
  void initState() {
    super.initState();
    controller.addListener(_refresh);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = ScheduleVisibility.isVisibleOf(context);
    if (visible && !_visible && _isCurrent()) controller.load();
    _visible = visible;
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _dialogs.dispose();
    controller.removeListener(_refresh);
    controller.dispose();
    super.dispose();
  }

  void _message(String value) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(value)));

  Future<void> _edit([PersonalBlock? block]) async {
    if (controller.busy || controller.loading || !_isCurrent()) return;
    final saved = await _dialogs.show<bool>(
      context,
      (_) => PersonalBlockForm(
        block: block,
        controller: controller,
        isSessionCurrent: _isCurrent,
      ),
      dismissible: false,
    );
    if (saved == true && _isCurrent()) {
      widget.onChanged?.call();
      _message(block == null ? 'Actividad creada.' : 'Actividad actualizada.');
    }
  }

  Future<void> _delete(PersonalBlock block) async {
    if (controller.busy || controller.loading || !_isCurrent()) return;
    final confirmed = await _dialogs.show<bool>(
      context,
      (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Eliminar actividad'),
        content: Text(
          '¿Eliminar «${block.title}»? Esta acción no se puede deshacer.',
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
    final deleted = await controller.delete(block.id);
    if (!_isCurrent()) return;
    if (deleted) widget.onChanged?.call();
    _message(deleted ? 'Actividad eliminada.' : controller.error!);
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(
                'Actividades personales',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              FilledButton.icon(
                key: const ValueKey('new-personal-block'),
                onPressed: controller.busy || controller.loading
                    ? null
                    : () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('Nueva actividad'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Son independientes de tus clases. Puedes registrar horarios que se superpongan.',
          ),
          if (controller.loading) const LinearProgressIndicator(),
          if (controller.error != null) ...[
            Text(
              controller.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            if (!controller.loading)
              TextButton(
                onPressed: controller.load,
                child: const Text('Reintentar actividades'),
              ),
          ],
          if (!controller.loading &&
              controller.error == null &&
              controller.blocks.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Aún no tienes actividades personales.'),
            ),
          for (final block in controller.blocks)
            Card(
              key: ValueKey('personal-block-${block.id}'),
              child: ListTile(
                title: Text(block.title),
                subtitle: Text(
                  '${_days[block.weekday - 1]} · ${_time(block.startMinute)}–${_time(block.endMinute)}\n${_date(block.validFrom)} a ${_date(block.validUntil)}',
                ),
                isThreeLine: true,
                trailing: PopupMenuButton<String>(
                  enabled: !controller.busy && !controller.loading,
                  onSelected: (action) =>
                      action == 'edit' ? _edit(block) : _delete(block),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'edit',
                      child: Text('Editar actividad'),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Eliminar actividad'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
}

class PersonalBlockForm extends StatefulWidget {
  const PersonalBlockForm({
    super.key,
    required this.block,
    required this.controller,
    this.isSessionCurrent,
  });
  final PersonalBlock? block;
  final PersonalBlocksController controller;
  final bool Function()? isSessionCurrent;

  @override
  State<PersonalBlockForm> createState() => _PersonalBlockFormState();
}

class _PersonalBlockFormState extends State<PersonalBlockForm> {
  final _form = GlobalKey<FormState>();
  final _datePicker = CampusDialogHost();
  bool _isCurrent() => mounted && widget.isSessionCurrent?.call() != false;
  late final TextEditingController _title;
  late final TextEditingController _start;
  late final TextEditingController _end;
  late final TextEditingController _from;
  late final TextEditingController _until;
  int? _weekday;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final block = widget.block;
    _title = TextEditingController(text: block?.title ?? '');
    _start = TextEditingController(
      text: block == null ? '' : _time(block.startMinute),
    );
    _end = TextEditingController(
      text: block == null ? '' : _time(block.endMinute),
    );
    _from = TextEditingController(
      text: block == null ? '' : _date(block.validFrom),
    );
    _until = TextEditingController(
      text: block == null ? '' : _date(block.validUntil),
    );
    _weekday = block?.weekday;
  }

  @override
  void dispose() {
    _datePicker.dispose();
    _title.dispose();
    _start.dispose();
    _end.dispose();
    _from.dispose();
    _until.dispose();
    super.dispose();
  }

  int? _minute(String input, {bool end = false}) {
    final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(input.trim());
    if (match == null) return null;
    final hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    if (minute > 59 ||
        hour > 24 ||
        (hour == 24 && minute != 0) ||
        (!end && hour == 24)) return null;
    return hour * 60 + minute;
  }

  DateTime? _parseDate(String input) {
    final value = input.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return null;
    final date = DateTime.tryParse(value);
    return date != null && _date(date) == value ? date : null;
  }

  Future<void> _pickDate(TextEditingController target) async {
    final firstDate = DateTime(1900);
    final lastDate = DateTime(2100);
    final enteredDate = _parseDate(target.text) ?? DateTime.now();
    final initialDate = enteredDate.isBefore(firstDate)
        ? firstDate
        : enteredDate.isAfter(lastDate)
            ? lastDate
            : enteredDate;
    final selected = await _datePicker.pickLocalDate(
      context,
      firstDate: firstDate,
      lastDate: lastDate,
      initial: initialDate,
      title: target == _from ? 'Inicio de vigencia' : 'Fin de vigencia',
    );
    if (selected != null && _isCurrent())
      setState(() => target.text = _date(selected));
  }

  Future<void> _save() async {
    if (_saving || !_isCurrent()) return;
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    final start = _minute(_start.text)!;
    final end = _minute(_end.text, end: true)!;
    final from = _parseDate(_from.text)!;
    final until = _parseDate(_until.text)!;
    late final PersonalBlock value;
    try {
      value = PersonalBlock(
        id: widget.block?.id ?? '',
        title: _title.text,
        weekday: _weekday!,
        startMinute: start,
        endMinute: end,
        validFrom: from,
        validUntil: until,
      );
    } catch (failure) {
      setState(() => _error = messageForPersonalBlockFailure(failure));
      return;
    }
    setState(() => _saving = true);
    final saved =
        await widget.controller.save(value, editing: widget.block != null);
    if (!_isCurrent()) return;
    if (saved) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = widget.controller.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        insetPadding: const EdgeInsets.all(CampusSpace.sm),
        title:
            Text(widget.block == null ? 'Nueva actividad' : 'Editar actividad'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const ValueKey('block-title'),
                    controller: _title,
                    decoration: const InputDecoration(labelText: 'Título'),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Escribe un título.'
                        : null,
                  ),
                  DropdownButtonFormField<int>(
                    key: const ValueKey('block-day'),
                    isExpanded: true,
                    itemHeight: null,
                    initialValue: _weekday,
                    decoration:
                        const InputDecoration(labelText: 'Día de la semana'),
                    items: [
                      for (var day = 1; day <= 7; day++)
                        DropdownMenuItem(
                          value: day,
                          child: Text(_days[day - 1]),
                        ),
                    ],
                    onChanged:
                        _saving ? null : (v) => setState(() => _weekday = v),
                    validator: (_) =>
                        _weekday == null ? 'Selecciona un día.' : null,
                  ),
                  TextFormField(
                    key: const ValueKey('block-start'),
                    controller: _start,
                    keyboardType: TextInputType.datetime,
                    decoration: const InputDecoration(
                      labelText: 'Hora de inicio (HH:mm)',
                      hintText: '08:00',
                    ),
                    validator: (v) => _minute(v ?? '') == null
                        ? 'Usa HH:mm entre 00:00 y 23:59.'
                        : null,
                  ),
                  TextFormField(
                    key: const ValueKey('block-end'),
                    controller: _end,
                    keyboardType: TextInputType.datetime,
                    decoration: const InputDecoration(
                      labelText: 'Hora de fin (HH:mm)',
                      hintText: '09:30',
                    ),
                    validator: (v) {
                      final end = _minute(v ?? '', end: true);
                      if (end == null) return 'Usa HH:mm entre 00:00 y 24:00.';
                      final start = _minute(_start.text);
                      return start != null && end <= start
                          ? 'La hora de fin debe ser posterior al inicio.'
                          : null;
                    },
                  ),
                  _dateField(
                    'Fecha de inicio de vigencia (AAAA-MM-DD)',
                    _from,
                    'block-from',
                  ),
                  _dateField(
                    'Fecha de fin de vigencia (AAAA-MM-DD)',
                    _until,
                    'block-until',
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
            key: const ValueKey('save-personal-block'),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar'),
          ),
        ],
      );

  Widget _dateField(String label, TextEditingController target, String key) =>
      TextFormField(
        key: ValueKey(key),
        controller: target,
        keyboardType: TextInputType.datetime,
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: IconButton(
            tooltip: 'Elegir fecha',
            onPressed: _saving ? null : () => _pickDate(target),
            icon: const Icon(Icons.event),
          ),
        ),
        validator: (value) {
          final date = _parseDate(value ?? '');
          if (date == null) return 'Indica una fecha válida (AAAA-MM-DD).';
          if (target == _until) {
            final from = _parseDate(_from.text);
            if (from != null && date.isBefore(from))
              return 'La fecha de fin debe ser igual o posterior a la de inicio.';
          }
          return null;
        },
      );
}
