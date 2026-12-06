import 'dart:async';

import 'package:flutter/material.dart';

import '../../design_system/campus_components.dart';
import '../../design_system/campus_local_date_time.dart';
import '../../design_system/campus_theme.dart';
import '../../design_system/campus_tokens.dart';
import '../../domain/availability_service.dart';
import '../../domain/models.dart' show FreeSlot;
import '../../domain/models/subject.dart';
import '../../domain/repositories/manual_class_repository.dart';
import '../../domain/repositories/personal_block_repository.dart';
import '../../domain/repositories/subject_repository.dart';
import '../../domain/schedule_import.dart';
import '../navigation/campus_navigation.dart';
import '../personal_blocks/personal_blocks_controller.dart';
import '../personal_blocks/personal_blocks_section.dart';
import '../schedule/manual_classes_section.dart';
import '../schedule/schedule_visibility.dart';
import 'agenda_entries.dart';
import 'agenda_week_grid.dart';
import 'unified_agenda_controller.dart';

typedef AgendaImportBuilder = Widget Function(
  BuildContext context,
  VoidCallback onConfirmed,
  bool Function() isSessionCurrent,
);

class AgendaSources {
  const AgendaSources({
    required this.availability,
    required this.manualClasses,
    required this.buildImport,
  });

  final AvailabilityService availability;
  final ManualClassRepository manualClasses;
  final AgendaImportBuilder buildImport;
}

enum _AgendaPanel { calendar, import, manage }

enum _AgendaFilter {
  all('Todo'),
  classes('Clases'),
  personal('Personal');

  const _AgendaFilter(this.label);
  final String label;

  bool shows(AgendaEntry entry) => switch (this) {
        _AgendaFilter.all => true,
        _AgendaFilter.classes => entry.academic != null,
        _AgendaFilter.personal => entry.personal != null,
      };
}

enum _EditAction { edit, delete }

class UnifiedAgendaScreen extends StatefulWidget {
  const UnifiedAgendaScreen({
    super.key,
    required this.sources,
    required this.subjects,
    required this.view,
    required this.onViewChanged,
    required this.onPreferences,
    required this.preferencesRevision,
    required this.clock,
    required this.visible,
    required this.isSessionCurrent,
  });

  final AgendaSources sources;
  final SubjectRepository subjects;
  final AgendaView view;
  final ValueChanged<AgendaView> onViewChanged;
  final VoidCallback onPreferences;
  final int preferencesRevision;
  final DateTime Function() clock;
  final bool visible;
  final bool Function() isSessionCurrent;

  @override
  State<UnifiedAgendaScreen> createState() => _UnifiedAgendaScreenState();
}

class _UnifiedAgendaScreenState extends State<UnifiedAgendaScreen>
    with WidgetsBindingObserver {
  final _dialogs = CampusDialogHost();
  late final _personalEditor =
      PersonalBlocksController(widget.sources.availability.personalBlocks);
  late final _controller = UnifiedAgendaController(
    availability: widget.sources.availability,
    manualClasses: widget.sources.manualClasses,
    clock: () => widget.clock(),
    isSessionCurrent: _isCurrent,
  );
  late DateTime _selected = _today;
  var _filter = _AgendaFilter.all;
  var _panel = _AgendaPanel.calendar;
  bool _importOpened = false;
  bool _openingClass = false;
  bool _deleting = false;

  DateTime get _today => DateUtils.dateOnly(widget.clock().toLocal());
  bool _isCurrent() => mounted && widget.isSessionCurrent();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.visible) _refresh();
  }

  @override
  void didUpdateWidget(covariant UnifiedAgendaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.visible) return;
    if (!oldWidget.visible ||
        oldWidget.preferencesRevision != widget.preferencesRevision) {
      _refresh();
    } else if (oldWidget.view != widget.view && widget.view == AgendaView.day) {
      unawaited(_controller.loadDay(_selected));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.visible) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dialogs.dispose();
    _personalEditor.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _refresh() {
    if (!_isCurrent()) return;
    _controller.invalidateDay();
    unawaited(_controller.loadWeek(_selected));
    if (widget.view == AgendaView.day)
      unawaited(_controller.loadDay(_selected));
  }

  void _select(DateTime date, {bool refresh = false}) {
    if (!refresh && date == _selected) return;
    setState(() => _selected = date);
    if (refresh || _controller.week != isoWeekBounds(date).$1) {
      _refresh();
    } else if (widget.view == AgendaView.day) {
      unawaited(_controller.loadDay(date));
    }
  }

  void _moveWeek(int weeks) => _select(
        DateTime(_selected.year, _selected.month, _selected.day + 7 * weeks),
      );

  void _message(String text) {
    if (_isCurrent() && widget.visible) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  void _openImport() => setState(() {
        _importOpened = true;
        _panel = _AgendaPanel.import;
      });

  void _closePanel() => setState(() => _panel = _AgendaPanel.calendar);

  void _importConfirmed() {
    if (!_isCurrent()) return;
    _closePanel();
    _refresh();
  }

  Future<void> _classForm([ManualClassBlock? block]) async {
    if (_openingClass || !_isCurrent()) return;
    setState(() => _openingClass = true);
    try {
      final List<Subject> subjects;
      try {
        subjects = await widget.subjects.getSubjects();
      } catch (_) {
        _message('No se pudieron cargar las materias. Inténtalo de nuevo.');
        return;
      }
      if (!_isCurrent() || !widget.visible) return;
      if (subjects.isEmpty) {
        await _dialogs.show<void>(
          context,
          (context) => AlertDialog(
            scrollable: true,
            title: const Text('Primero añade una materia'),
            content: const Text(
              'Ve a Materias para crear la asignatura de esta clase.',
            ),
            actions: [
              TextButton(
                onPressed: Navigator.of(context).pop,
                child: const Text('Entendido'),
              ),
            ],
          ),
        );
        return;
      }
      final repository = widget.sources.manualClasses;
      final saved = await _dialogs.show<bool>(
        context,
        (_) => ManualClassForm(
          block: block,
          subjects: subjects,
          isSessionCurrent: _isCurrent,
          onSave: block == null
              ? repository.createManualClass
              : repository.updateManualClass,
        ),
        dismissible: false,
      );
      if (saved == true && _isCurrent()) {
        _message(block == null ? 'Clase creada.' : 'Clase actualizada.');
        _refresh();
      }
    } finally {
      if (_isCurrent()) setState(() => _openingClass = false);
    }
  }

  Future<void> _personalForm([PersonalBlock? block]) async {
    if (!_isCurrent() || _personalEditor.busy) return;
    final saved = await _dialogs.show<bool>(
      context,
      (_) => PersonalBlockForm(
        block: block,
        controller: _personalEditor,
        isSessionCurrent: _isCurrent,
      ),
      dismissible: false,
    );
    if (saved == true && _isCurrent()) {
      _message(block == null ? 'Actividad creada.' : 'Actividad actualizada.');
      _refresh();
    }
  }

  Future<void> _delete(AgendaEntry entry) async {
    if (_deleting || !_isCurrent()) return;
    final personal = entry.personal;
    final manual = entry.manual;
    if (personal == null && manual == null) return;
    final confirmed = await _dialogs.show<bool>(
      context,
      (context) => AlertDialog(
        scrollable: true,
        title: Text(personal == null ? 'Eliminar clase' : 'Eliminar actividad'),
        content: Text('¿Eliminar «${entry.title}»?'),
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
    if (confirmed != true || !_isCurrent()) return;
    setState(() => _deleting = true);
    try {
      if (personal != null) {
        if (!await _personalEditor.delete(personal.id)) {
          _message(
            _personalEditor.error ?? 'No se pudo eliminar la actividad.',
          );
          return;
        }
      } else {
        await widget.sources.manualClasses.deleteManualClass(manual!.id);
      }
      if (_isCurrent()) {
        _message(
          personal == null ? 'Clase eliminada.' : 'Actividad eliminada.',
        );
        _refresh();
      }
    } catch (_) {
      _message('No se pudo eliminar el registro. Inténtalo de nuevo.');
    } finally {
      if (_isCurrent()) setState(() => _deleting = false);
    }
  }

  Future<void> _details(AgendaEntry entry, DateTime date) async {
    if (!_isCurrent()) return;
    final block = entry.academic;
    final personal = entry.personal;
    final manual = entry.manual;
    final from = personal?.validFrom ?? block?.validFrom;
    final until = personal?.validUntil ?? block?.validUntil;
    final editable = personal != null || manual != null;
    final action = await _dialogs.show<_EditAction>(
      context,
      (context) => AlertDialog(
        scrollable: true,
        title: Text(entry.title),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CampusStatusChip(
              label: entry.category.label,
              tone: entry.category.tone,
              icon: entry.category.icon,
            ),
            const SizedBox(height: CampusSpace.sm),
            Text(
              '${agendaDays[date.weekday - 1]}, ${agendaDate(date)} ${date.year}',
            ),
            Text(
              '${agendaTime(entry.start)}–${agendaTime(entry.end)} · ${agendaDuration(entry.minutes)}',
            ),
            if (block != null && block.subjectCode.isNotEmpty)
              Text('Código ${block.subjectCode}'),
            if (block?.room case final room?) Text('Aula $room'),
            if (block?.groupCode case final group?) Text('Grupo $group'),
            if (from != null && until != null)
              Text(
                'Vigencia del ${agendaDate(from)} ${from.year} al ${agendaDate(until)} ${until.year}',
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: Navigator.of(context).pop,
            child: const Text('Cerrar'),
          ),
          if (editable) ...[
            TextButton(
              onPressed: () => Navigator.pop(context, _EditAction.edit),
              child: const Text('Editar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, _EditAction.delete),
              child: const Text('Eliminar'),
            ),
          ],
        ],
      ),
    );
    if (!_isCurrent()) return;
    if (action == _EditAction.delete) {
      await _delete(entry);
    } else if (action == _EditAction.edit) {
      if (personal != null) {
        await _personalForm(personal);
      } else if (manual != null) {
        await _classForm(manual);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          _panelVisibility(
            _panel == _AgendaPanel.calendar,
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => _calendar(context),
            ),
          ),
          if (_importOpened)
            _panelVisibility(
              _panel == _AgendaPanel.import,
              _panelWithBack(
                ScheduleVisibility(
                  visible: widget.visible && _panel == _AgendaPanel.import,
                  child: Builder(
                    builder: (context) => widget.sources
                        .buildImport(context, _importConfirmed, _isCurrent),
                  ),
                ),
              ),
            ),
          if (_panel == _AgendaPanel.manage)
            ScheduleVisibility(
              visible: widget.visible,
              child: _panelWithBack(
                ListView(
                  padding: const EdgeInsets.all(CampusSpace.md),
                  children: [
                    ManualClassesSection(
                      repository: widget.sources.manualClasses,
                      subjectRepository: widget.subjects,
                      isSessionCurrent: _isCurrent,
                      onChanged: _refresh,
                    ),
                    const SizedBox(height: CampusSpace.xl),
                    PersonalBlocksSection(
                      repository: widget.sources.availability.personalBlocks,
                      isSessionCurrent: _isCurrent,
                      onChanged: _refresh,
                    ),
                  ],
                ),
              ),
            ),
        ],
      );

  Widget _panelVisibility(bool visible, Widget child) => Offstage(
        offstage: !visible,
        child: TickerMode(
          enabled: widget.visible && visible,
          child: ExcludeFocus(excluding: !visible, child: child),
        ),
      );

  Widget _panelWithBack(Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _closePanel,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Volver a la agenda'),
            ),
          ),
          Expanded(child: child),
        ],
      );

  Widget _calendar(BuildContext context) {
    final monday = isoWeekBounds(_selected).$1;
    final days = [
      for (var i = 0; i < 7; i++)
        DateTime(monday.year, monday.month, monday.day + i),
    ];
    final sunday = days.last;
    final text = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1320),
        child: ListView(
          key: const ValueKey('unified-agenda'),
          padding: const EdgeInsets.all(CampusSpace.md),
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
                      child: Text('Mi agenda', style: text.displaySmall),
                    ),
                    const Text('Tu tiempo, en un solo lugar.'),
                  ],
                ),
                _addMenu(context),
              ],
            ),
            const SizedBox(height: CampusSpace.md),
            AgendaViewPicker(
              selected: widget.view,
              onSelected: widget.onViewChanged,
              onPreferences: widget.onPreferences,
            ),
            const SizedBox(height: CampusSpace.sm),
            CampusCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: CampusSpace.xs,
                    children: [
                      Text(
                        '${agendaDate(monday)} – ${agendaDate(sunday)} · ${sunday.year}',
                        key: const ValueKey('agenda-week-label'),
                        style: text.titleMedium,
                      ),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Semana anterior',
                            onPressed: () => _moveWeek(-1),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          IconButton(
                            tooltip: 'Semana siguiente',
                            onPressed: () => _moveWeek(1),
                            icon: const Icon(Icons.chevron_right),
                          ),
                          TextButton(
                            onPressed: () => _select(_today, refresh: true),
                            child: const Text('Volver a hoy'),
                          ),
                          IconButton(
                            tooltip: 'Actualizar agenda',
                            onPressed: _refresh,
                            icon: const Icon(Icons.refresh),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (widget.view == AgendaView.day)
                    Wrap(
                      spacing: CampusSpace.xxs,
                      runSpacing: CampusSpace.xxs,
                      children: [
                        for (final day in days)
                          Semantics(
                            label:
                                '${agendaDays[day.weekday - 1]}, ${agendaDate(day)}',
                            child: ChoiceChip(
                              key: ValueKey('agenda-day-${day.weekday}'),
                              label: Text(
                                '${agendaShortDays[day.weekday - 1]} ${day.day}',
                              ),
                              showCheckmark: false,
                              selected: day == _selected,
                              onSelected: (_) => _select(day),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: CampusSpace.md),
            if (_controller.classesFailed ||
                _controller.personalFailed ||
                _controller.sourcesFailed)
              _loadError(),
            if (widget.view == AgendaView.day)
              ..._day(context)
            else
              ..._week(days),
            const SizedBox(height: CampusSpace.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _panel = _AgendaPanel.manage),
                icon: const Icon(Icons.edit_calendar_outlined),
                label: const Text('Gestionar clases y actividades'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addMenu(BuildContext context) => MenuAnchor(
        crossAxisUnconstrained: false,
        style: MenuStyle(
          maximumSize: WidgetStatePropertyAll(
            Size(
              MediaQuery.sizeOf(context).width - 2 * CampusSpace.md,
              double.infinity,
            ),
          ),
        ),
        menuChildren: [
          MenuItemButton(
            leadingIcon: const Icon(Icons.school_outlined),
            onPressed: _openingClass ? null : _classForm,
            child: const Text('Clase universitaria'),
          ),
          MenuItemButton(
            leadingIcon: const Icon(Icons.person_outline),
            onPressed: _personalForm,
            child: const Text('Actividad personal'),
          ),
          MenuItemButton(
            leadingIcon: const Icon(Icons.upload_file_outlined),
            onPressed: _openImport,
            child: const Text('Importar horario UPSA'),
          ),
        ],
        builder: (context, controller, _) => FilledButton.icon(
          style: CampusTheme.featuredButton,
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
          icon: const Icon(Icons.add),
          label: const Text('Añadir'),
        ),
      );

  Widget _loadError() => Padding(
        padding: const EdgeInsets.only(bottom: CampusSpace.md),
        child: CampusNotice(
          title: 'Algunos datos de la agenda no están disponibles',
          message: [
            if (_controller.classesFailed) 'No se pudieron cargar las clases.',
            if (_controller.personalFailed)
              'No se pudieron cargar las actividades personales.',
            if (_controller.sourcesFailed)
              'No se pudo identificar el origen de las clases.',
          ].join(' '),
          tone: CampusTone.danger,
          icon: Icons.error_outline,
          action: TextButton(
            onPressed: _refresh,
            child: const Text('Reintentar agenda'),
          ),
        ),
      );

  List<Widget> _day(BuildContext context) {
    final incomplete = _controller.classesFailed || _controller.personalFailed;
    final past = _selected.isBefore(_today);
    final loading = _controller.loadingWeek ||
        _controller.loadingDay ||
        _controller.availabilityDay != _selected;
    final result = _controller.dailyResult;
    final slots =
        !past && !loading && !incomplete && result is AvailabilityReady
            ? result.slots
            : const <FreeSlot>[];
    final entries = [
      ..._controller.entriesFor(_selected),
      for (final slot in slots) AgendaEntry.slot(slot),
    ]..sort(UnifiedAgendaController.compareEntries);
    final (title, description, tone, action) = switch (result) {
      _ when past => (
          'Disponibilidad desde hoy',
          'Los días pasados muestran sus clases y actividades.',
          CampusTone.neutral,
          null,
        ),
      _ when incomplete || result is AvailabilityLoadFailed => (
          'Disponibilidad sin calcular',
          'No se pudieron consultar los datos necesarios para calcular el tiempo libre.',
          CampusTone.danger,
          TextButton(
            onPressed: _refresh,
            child: const Text('Reintentar disponibilidad'),
          ),
        ),
      _ when loading => (
          'Calculando disponibilidad…',
          'Consultando el horario y las preferencias.',
          CampusTone.neutral,
          null,
        ),
      AvailabilityNeedsPreferences() => (
          'Configura tus preferencias',
          'El tiempo disponible se calcula a partir de tu horario de estudio.',
          CampusTone.info,
          TextButton(
            onPressed: widget.onPreferences,
            child: const Text('Configurar preferencias'),
          ),
        ),
      AvailabilityReady() => (
          '${agendaDuration(slots.fold(0, (sum, slot) => sum + slot.minutes))} disponibles para estudiar',
          slots.isEmpty
              ? 'No hay espacios disponibles para este día.'
              : 'Espacios libres de este día.',
          CampusTone.success,
          null,
        ),
      _ => (
          'Disponibilidad sin calcular',
          'Actualiza la agenda para consultar el tiempo libre.',
          CampusTone.neutral,
          null
        ),
    };
    return [
      if (past && _controller.loadingWeek)
        const LinearProgressIndicator(
          semanticsLabel: 'Cargando agenda del día',
        ),
      CampusNotice(
        title: title,
        message: description,
        tone: tone,
        icon: Icons.timelapse_outlined,
        loading: loading && !past && !incomplete,
        action: action,
      ),
      const SizedBox(height: CampusSpace.md),
      Semantics(
        header: true,
        child: Text(
          '${agendaDays[_selected.weekday - 1]}, ${agendaDate(_selected)}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      const SizedBox(height: CampusSpace.xs),
      if (entries.isEmpty && !_controller.loadingWeek && !incomplete)
        const CampusCard(
          child: Text('No hay clases ni actividades para este día.'),
        ),
      for (final entry in entries) ...[
        AgendaTimelineEntry(
          key: ValueKey('agenda-day-entry-${entry.category.name}-${entry.id}'),
          entry: entry,
          onOpen: () => _details(entry, _selected),
        ),
        const SizedBox(height: CampusSpace.xs),
      ],
    ];
  }

  List<Widget> _week(List<DateTime> days) {
    final entries = [
      for (final day in days)
        _controller.entriesFor(day).where(_filter.shows).toList(),
    ];
    return [
      Wrap(
        spacing: CampusSpace.xs,
        runSpacing: CampusSpace.xs,
        children: [
          for (final filter in _AgendaFilter.values)
            ChoiceChip(
              label: Text(filter.label),
              selected: filter == _filter,
              onSelected: (_) => setState(() => _filter = filter),
            ),
        ],
      ),
      const SizedBox(height: CampusSpace.xs),
      Wrap(
        spacing: CampusSpace.xs,
        runSpacing: CampusSpace.xs,
        children: [
          for (final category in const [
            AgendaCategory.imported,
            AgendaCategory.manual,
            AgendaCategory.personal,
          ])
            CampusStatusChip(
              label: category.label,
              tone: category.tone,
              icon: category.icon,
            ),
        ],
      ),
      const SizedBox(height: CampusSpace.sm),
      if (_controller.loadingWeek)
        const LinearProgressIndicator(
          semanticsLabel: 'Cargando horario semanal',
        )
      else ...[
        if (entries.every((day) => day.isEmpty) &&
            !_controller.classesFailed &&
            !_controller.personalFailed)
          const Padding(
            padding: EdgeInsets.only(bottom: CampusSpace.sm),
            child: Text('No hay registros visibles esta semana.'),
          ),
        AgendaWeekGrid(
          key: ValueKey(days.first),
          days: days,
          entries: entries,
          selected: _selected,
          onSelect: (day) {
            _select(day);
            widget.onViewChanged(AgendaView.day);
          },
          onOpen: _details,
        ),
      ],
    ];
  }
}
