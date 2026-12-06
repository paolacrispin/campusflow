import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../domain/availability_service.dart';
import '../../domain/repositories/personal_block_repository.dart';
import '../../domain/schedule_import.dart';
import 'weekly_agenda_controller.dart';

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
  const WeeklyAgendaScreen({
    super.key,
    required this.repository,
    this.today,
    this.clock,
    this.personalBlockRepository,
    this.availabilityService,
    this.onConfigurePreferences,
  });

  final ScheduleRepository repository;
  final DateTime? today;
  final DateTime Function()? clock;
  final PersonalBlockRepository? personalBlockRepository;
  final AvailabilityService? availabilityService;
  final Future<void> Function(BuildContext)? onConfigurePreferences;

  @override
  State<WeeklyAgendaScreen> createState() => _WeeklyAgendaScreenState();
}

class _WeeklyAgendaScreenState extends State<WeeklyAgendaScreen> {
  late DateTime _monday;
  late WeeklyAgendaController _controller;
  DateTime _now() => widget.clock?.call() ?? widget.today ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _monday = isoWeekBounds(_now()).$1;
    _controller = _newController()..load(_monday);
  }

  WeeklyAgendaController _newController() => WeeklyAgendaController(
        classes: widget.repository,
        personalBlocks: widget.personalBlockRepository,
        availability: widget.availabilityService,
        clock: _now,
      );

  @override
  void didUpdateWidget(covariant WeeklyAgendaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository ||
        oldWidget.personalBlockRepository != widget.personalBlockRepository ||
        oldWidget.availabilityService != widget.availabilityService) {
      _controller.dispose();
      _controller = _newController()..load(_monday);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _moveWeek(int offset) {
    setState(
      () => _monday = DateTime(
        _monday.year,
        _monday.month,
        _monday.day + offset * 7,
      ),
    );
    _controller.load(_monday);
  }

  Future<void> _configure() async {
    await widget.onConfigurePreferences?.call(context);
    if (mounted) _controller.load(_monday);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => _buildAgenda(context),
      );

  Widget _buildAgenda(BuildContext context) {
    final sunday = DateTime(_monday.year, _monday.month, _monday.day + 6);
    final days = [
      for (var i = 0; i < 7; i++)
        DateTime(_monday.year, _monday.month, _monday.day + i),
    ];
    final active = [
      for (final block in _controller.classBlocks)
        if (block.activeOn(days[block.weekday - 1])) block,
    ];
    final personal = [
      for (final block in _controller.personalBlockItems)
        if (block.toScheduleBlock().activeOn(days[block.weekday - 1])) block,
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
            IconButton(
              key: const ValueKey('refresh-agenda'),
              tooltip: 'Actualizar agenda',
              onPressed: () => _controller.load(_monday),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_controller.loading) ...[
          const LinearProgressIndicator(key: ValueKey('agenda-loading')),
          const SizedBox(height: 8),
          const Text('Cargando agenda y disponibilidad…'),
        ] else ...[
          if (_controller.classesFailed)
            const Text('No se pudo cargar la agenda.'),
          if (_controller.blocksFailed)
            const Text('No se pudieron cargar los actividades personales.'),
          if (_controller.classesFailed || _controller.blocksFailed)
            TextButton.icon(
              key: const ValueKey('retry-agenda'),
              onPressed: () => _controller.load(_monday),
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          if (!_controller.classesFailed &&
              !_controller.blocksFailed &&
              _controller.availabilityByDay.values
                  .any((result) => result is AvailabilityLoadFailed))
            TextButton.icon(
              key: const ValueKey('retry-availability'),
              onPressed: () => _controller.load(_monday),
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar disponibilidad'),
            ),
          if (!_controller.classesFailed && active.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: Text('No tienes clases esta semana.')),
            ),
          if (_controller.availabilityByDay.values
              .any((result) => result is AvailabilityNeedsPreferences)) ...[
            const Text(
              'Configura tus preferencias para ver espacios disponibles.',
            ),
            if (widget.onConfigurePreferences != null)
              TextButton.icon(
                key: const ValueKey('configure-study-preferences'),
                onPressed: _configure,
                icon: const Icon(Icons.tune),
                label: const Text('Configurar preferencias de estudio'),
              ),
          ],
          for (var i = 0; i < 7; i++)
            _day(
              context,
              days[i],
              active,
              personal,
              _controller.availabilityByDay[i + 1],
            ),
        ],
      ],
    );
  }

  Widget _day(
    BuildContext context,
    DateTime day,
    List<ScheduleBlock> classes,
    List<PersonalBlock> blocks,
    AvailabilityResult? result,
  ) {
    final now = _now();
    final isPast = day.isBefore(DateTime(now.year, now.month, now.day));
    final items = <(int, int, Widget)>[
      for (final block in classes.where((b) => b.weekday == day.weekday))
        (block.startMinute, 0, _classCard(block)),
      for (final block in blocks.where((b) => b.weekday == day.weekday))
        (block.startMinute, 1, _blockCard(block)),
      if (result is AvailabilityReady && !isPast)
        for (final slot in result.slots)
          (slot.startMinute, 2, _slotCard(day, slot)),
    ]..sort((a, b) {
        final order = a.$1.compareTo(b.$1);
        return order != 0 ? order : a.$2.compareTo(b.$2);
      });
    final total = result is AvailabilityReady
        ? result.slots.fold<int>(0, (sum, slot) => sum + slot.minutes)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          '${_dayNames[day.weekday - 1]} ${_date(day)}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (isPast) const Text('Día pasado · sin disponibilidad futura'),
        if (result is AvailabilityReady && !isPast)
          Text(
            total == 0
                ? 'Sin espacios disponibles para estudiar'
                : '$total minutos disponibles para estudiar',
          ),
        if (result is AvailabilityNeedsPreferences && !isPast)
          const Text('Disponibilidad pendiente de preferencias.'),
        if (result is AvailabilityLoadFailed)
          Text(
            switch (result.source) {
              AvailabilitySource.preferences =>
                'No se pudieron cargar las preferencias. Disponibilidad no calculada.',
              AvailabilitySource.classes =>
                'No se pudieron cargar las clases. Disponibilidad no calculada.',
              AvailabilitySource.personalBlocks =>
                'No se pudieron cargar las actividades. Disponibilidad no calculada.',
            },
          ),
        for (final item in items) item.$3,
      ],
    );
  }

  Widget _classCard(ScheduleBlock block) => Card(
        key: ValueKey('agenda-class-${block.id}'),
        color: Theme.of(context).colorScheme.primaryContainer,
        child: ListTile(
          leading: const Icon(Icons.school_outlined),
          title: Text(
            block.subjectName?.trim().isNotEmpty == true
                ? block.subjectName!
                : block.subjectCode,
          ),
          subtitle: Text(
              'Clase · ${_time(block.startMinute)}–${_time(block.endMinute)} · '
              '${block.subjectCode} · Grupo ${block.groupCode ?? '—'}\n'
              'Aula ${block.room?.trim().isNotEmpty == true ? block.room : 'sin especificar'}'),
          isThreeLine: true,
        ),
      );

  Widget _blockCard(PersonalBlock block) => Card(
        key: ValueKey('agenda-block-${block.id}'),
        color: Theme.of(context).colorScheme.tertiaryContainer,
        child: ListTile(
          leading: const Icon(Icons.block_outlined),
          title: Text('Actividad personal · ${block.title}'),
          subtitle:
              Text('${_time(block.startMinute)}–${_time(block.endMinute)}'),
        ),
      );

  Widget _slotCard(DateTime day, FreeSlot slot) => Card(
        key: ValueKey(
          'agenda-free-${day.year}-${day.month}-${day.day}-${slot.startMinute}',
        ),
        color: Theme.of(context).colorScheme.secondaryContainer,
        child: ListTile(
          leading: const Icon(Icons.timelapse_outlined),
          title: const Text('Espacio disponible para estudiar'),
          subtitle: Text(
            '${_time(slot.startMinute)}–${_time(slot.endMinute)} · ${slot.minutes} minutos',
          ),
        ),
      );
}
