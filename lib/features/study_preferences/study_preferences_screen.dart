import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/repositories/study_preferences_repository.dart';
import 'study_preferences_controller.dart';

class StudyPreferencesScreen extends StatefulWidget {
  const StudyPreferencesScreen({super.key, required this.repository});

  final StudyPreferencesRepository repository;

  @override
  State<StudyPreferencesScreen> createState() => _StudyPreferencesScreenState();
}

class _StudyPreferencesScreenState extends State<StudyPreferencesScreen> {
  final _formKey = GlobalKey<FormState>();
  final _start = TextEditingController();
  final _end = TextEditingController();
  final _minimum = TextEditingController();
  final _buffer = TextEditingController();
  late final StudyPreferencesController _controller =
      StudyPreferencesController(widget.repository);
  bool _loadedForm = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _controller.load();
    if (!mounted || _controller.loadFailed) return;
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

  static String _formatTime(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

  static int? _parseTime(String text, {required bool isEnd}) {
    if (!RegExp(r'^\d{2}:\d{2}$').hasMatch(text)) return null;
    final hour = int.parse(text.substring(0, 2));
    final minute = int.parse(text.substring(3));
    if (minute > 59 || hour > 24 || (hour == 24 && minute != 0)) {
      return null;
    }
    if (!isEnd && hour == 24) return null;
    return hour * 60 + minute;
  }

  Future<void> _pickTime(TextEditingController target) async {
    final parsed = _parseTime(target.text, isEnd: target == _end);
    final selected = await showTimePicker(
      context: context,
      initialTime: parsed == null || parsed == 1440
          ? TimeOfDay.now()
          : TimeOfDay(hour: parsed ~/ 60, minute: parsed % 60),
      helpText: target == _start ? 'Hora de inicio' : 'Hora de fin',
    );
    if (!mounted || selected == null) return;
    target.text = _formatTime(selected.hour * 60 + selected.minute);
    setState(() => _saved = false);
  }

  Future<void> _save() async {
    if (_controller.saving || !_formKey.currentState!.validate()) return;
    final value = StudyPreferences(
      startMinute: _parseTime(_start.text, isEnd: false)!,
      endMinute: _parseTime(_end.text, isEnd: true)!,
      minSessionMinutes: int.parse(_minimum.text),
      bufferMinutes: int.parse(_buffer.text),
    );
    if (!areValidStudyPreferences(value)) return;
    final success = await _controller.save(value);
    if (!mounted) return;
    setState(() => _saved = success);
  }

  @override
  void dispose() {
    _controller.dispose();
    _start.dispose();
    _end.dispose();
    _minimum.dispose();
    _buffer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Preferencias de estudio')),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (_controller.loading || !_loadedForm && !_controller.loadFailed) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_controller.loadFailed) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_controller.error!),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _load,
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (_controller.preferences == null)
                      const Text(
                        'Configuración pendiente. Indica cuándo prefieres estudiar.',
                      ),
                    const SizedBox(height: 16),
                    _timeField('Hora de inicio', _start, false),
                    const SizedBox(height: 12),
                    _timeField('Hora de fin', _end, true),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _controller.saving
                            ? null
                            : () {
                                _end.text = '24:00';
                                setState(() => _saved = false);
                              },
                        child: const Text('Terminar a las 24:00'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _minuteField(
                      'Duración mínima de sesión (minutos)',
                      _minimum,
                      'Tiempo mínimo que necesitas para empezar a estudiar.',
                      positive: true,
                    ),
                    const SizedBox(height: 16),
                    _minuteField(
                      'Margen entre actividades (minutos)',
                      _buffer,
                      'Tiempo libre que dejas antes y después de una actividad.',
                      positive: false,
                    ),
                    const SizedBox(height: 20),
                    if (_controller.error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          _controller.error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (_saved)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text('Preferencias guardadas.'),
                      ),
                    FilledButton(
                      onPressed: _controller.saving ? null : _save,
                      child: Text(
                        _controller.saving
                            ? 'Guardando…'
                            : 'Guardar preferencias',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _timeField(String label, TextEditingController target, bool isEnd) {
    return TextFormField(
      controller: target,
      decoration: InputDecoration(
        labelText: label,
        hintText: 'HH:MM',
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: 'Elegir $label',
          icon: const Icon(Icons.schedule),
          onPressed: _controller.saving ? null : () => _pickTime(target),
        ),
      ),
      keyboardType: TextInputType.datetime,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: (_) => setState(() => _saved = false),
      validator: (text) {
        final value = _parseTime(text?.trim() ?? '', isEnd: isEnd);
        if (value == null) return 'Escribe una hora válida en formato HH:MM.';
        if (isEnd) {
          final start = _parseTime(_start.text.trim(), isEnd: false);
          if (start != null && start >= value) {
            return 'La hora de fin debe ser posterior al inicio.';
          }
        }
        return null;
      },
    );
  }

  Widget _minuteField(
    String label,
    TextEditingController target,
    String help, {
    required bool positive,
  }) {
    return TextFormField(
      controller: target,
      decoration: InputDecoration(
        labelText: label,
        helperText: help,
        helperMaxLines: 2,
        border: const OutlineInputBorder(),
      ),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^-?\d*'))],
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: (_) => setState(() => _saved = false),
      validator: (text) {
        final value = int.tryParse(text?.trim() ?? '');
        if (value == null || (positive ? value <= 0 : value < 0)) {
          return positive
              ? 'Indica un número mayor que cero.'
              : 'Indica cero o un número mayor.';
        }
        return null;
      },
    );
  }
}
