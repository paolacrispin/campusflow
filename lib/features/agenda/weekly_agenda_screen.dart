import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../domain/schedule_import.dart';

const _dayNames = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

String _date(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';

String _time(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

/// Vista de lectura: todos los bloques vienen de ScheduleRepository, que
/// consulta schedule_blocks con la sesión actual y deja el aislamiento a RLS.
class WeeklyAgendaScreen extends StatefulWidget {
  const WeeklyAgendaScreen({super.key, required this.repository, this.today});

  final ScheduleRepository repository;
  final DateTime? today;

  @override
  State<WeeklyAgendaScreen> createState() => _WeeklyAgendaScreenState();
}

class _WeeklyAgendaScreenState extends State<WeeklyAgendaScreen> {
  late DateTime _monday;
  List<ScheduleBlock> _blocks = const [];
  bool _loading = true;
  bool _error = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _monday = isoWeekBounds(widget.today ?? DateTime.now()).$1;
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = false;
      _blocks = const [];
    });
    try {
      final blocks = await widget.repository.listForWeek(_monday);
      if (!mounted || request != _request) return;
      final unique = <String, ScheduleBlock>{};
      for (final block in blocks) {
        unique.putIfAbsent(block.id, () => block);
      }
      setState(() {
        _blocks = unique.values.toList()
          ..sort((a, b) {
            final day = a.weekday.compareTo(b.weekday);
            return day != 0 ? day : a.startMinute.compareTo(b.startMinute);
          });
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  void _moveWeek(int offset) {
    setState(
      () => _monday = DateTime(
        _monday.year,
        _monday.month,
        _monday.day + offset * 7,
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final sunday = DateTime(_monday.year, _monday.month, _monday.day + 6);
    final days = [
      for (var i = 0; i < 7; i++)
        DateTime(_monday.year, _monday.month, _monday.day + i),
    ];
    final active = [
      for (final block in _blocks)
        if (block.activeOn(days[block.weekday - 1])) block,
    ];

    return ListView(
      key: const ValueKey('weekly-agenda'),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Agenda semanal',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton(
              key: const ValueKey('previous-week'),
              tooltip: 'Semana anterior',
              onPressed: () => _moveWeek(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                '${_date(_monday)} – ${_date(sunday)} · ${sunday.year}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              key: const ValueKey('next-week'),
              tooltip: 'Semana siguiente',
              onPressed: () => _moveWeek(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        if (_loading) ...[
          const LinearProgressIndicator(key: ValueKey('agenda-loading')),
          const SizedBox(height: 8),
          const Text('Cargando clases…'),
        ] else if (_error) ...[
          const Text('No se pudo cargar la agenda.'),
          TextButton.icon(
            key: const ValueKey('retry-agenda'),
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
        ] else if (active.isEmpty) ...[
          const SizedBox(height: 24),
          const Center(child: Text('No tienes clases esta semana.')),
        ] else
          for (var i = 0; i < 7; i++)
            if (active.any((block) => block.weekday == i + 1)) ...[
              const SizedBox(height: 12),
              Text(
                '${_dayNames[i]} ${_date(days[i])}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final block in active.where((b) => b.weekday == i + 1))
                Card(
                  key: ValueKey('agenda-class-${block.id}'),
                  child: ListTile(
                    title: Text(
                      block.subjectName?.trim().isNotEmpty == true
                          ? block.subjectName!
                          : block.subjectCode,
                    ),
                    subtitle: Text(
                      '${_time(block.startMinute)}–${_time(block.endMinute)} · '
                      '${block.subjectCode} · Grupo ${block.groupCode ?? '—'}\n'
                      'Aula ${block.room?.trim().isNotEmpty == true ? block.room : 'sin especificar'}',
                    ),
                    isThreeLine: true,
                  ),
                ),
            ],
      ],
    );
  }
}
