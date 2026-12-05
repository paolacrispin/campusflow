import 'package:dabe_student_planner/design_system/campus_components.dart';
import 'package:dabe_student_planner/design_system/campus_theme.dart';
import 'package:dabe_student_planner/design_system/campus_tokens.dart';
import 'package:flutter/material.dart';

class GalleryPanels extends StatelessWidget {
  const GalleryPanels({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final split = constraints.maxWidth >= 720 * scale;
          final width = split
              ? (constraints.maxWidth - CampusSpace.lg) / 2
              : constraints.maxWidth;
          return Wrap(
            spacing: CampusSpace.lg,
            runSpacing: CampusSpace.lg,
            children: [
              for (final child in children)
                SizedBox(width: width, child: child),
            ],
          );
        },
      );
}

class GalleryPanel extends StatelessWidget {
  const GalleryPanel({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => CampusCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: CampusColors.green),
                const SizedBox(width: CampusSpace.xs),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: CampusSpace.md),
            ...children,
          ],
        ),
      );
}

class ComponentsExample extends StatelessWidget {
  const ComponentsExample({super.key});

  @override
  Widget build(BuildContext context) => GalleryPanels(
        children: [
          GalleryPanel(
            title: 'Botones y campos',
            icon: Icons.touch_app_outlined,
            children: [
              const _ExampleForm(),
              const Divider(height: CampusSpace.xxl),
              Wrap(
                spacing: CampusSpace.xs,
                runSpacing: CampusSpace.xs,
                children: [
                  const FilledButton(
                    onPressed: null,
                    child: Text('Deshabilitado'),
                  ),
                  TextButton(
                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Acción de ejemplo ejecutada.'),
                      ),
                    ),
                    child: const Text('Acción de texto'),
                  ),
                ],
              ),
            ],
          ),
          const GalleryPanel(
            title: 'Tarjetas e indicadores',
            icon: Icons.dashboard_outlined,
            children: [
              _RecommendationExample(),
              SizedBox(height: CampusSpace.md),
              _TaskExample(),
            ],
          ),
        ],
      );
}

class _ExampleForm extends StatefulWidget {
  const _ExampleForm();

  @override
  State<_ExampleForm> createState() => _ExampleFormState();
}

class _ExampleFormState extends State<_ExampleForm> {
  final _form = GlobalKey<FormState>();
  bool _saved = false;

  String? _dateError(String? value) {
    final parts = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(value ?? '');
    if (parts != null) {
      final day = int.parse(parts[1]!);
      final month = int.parse(parts[2]!);
      final year = int.parse(parts[3]!);
      final date = DateTime(year, month, day);
      if (date.day == day && date.month == month && date.year == year)
        return null;
    }
    return 'Escribe una fecha válida en DD/MM/AAAA.';
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _saved = true);
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        onChanged: () {
          if (_saved) setState(() => _saved = false);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const ValueKey('gallery-title-field'),
              decoration: const InputDecoration(
                labelText: 'Nombre de la actividad',
                hintText: 'Repasar apuntes',
                floatingLabelBehavior: FloatingLabelBehavior.always,
              ),
              textInputAction: TextInputAction.next,
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Escribe un nombre para la actividad.'
                  : null,
            ),
            const SizedBox(height: CampusSpace.sm),
            TextFormField(
              key: const ValueKey('gallery-date-field'),
              decoration: const InputDecoration(
                labelText: 'Fecha',
                hintText: 'DD/MM/AAAA',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                prefixIcon: Icon(Icons.calendar_today_outlined),
              ),
              keyboardType: TextInputType.datetime,
              textInputAction: TextInputAction.next,
              validator: _dateError,
            ),
            const SizedBox(height: CampusSpace.sm),
            TextFormField(
              key: const ValueKey('gallery-time-field'),
              decoration: const InputDecoration(
                labelText: 'Hora',
                hintText: 'HH:MM',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                prefixIcon: Icon(Icons.schedule_outlined),
              ),
              keyboardType: TextInputType.datetime,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _save(),
              validator: (value) =>
                  RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(value ?? '')
                      ? null
                      : 'Escribe una hora válida en HH:MM.',
            ),
            const SizedBox(height: CampusSpace.md),
            Wrap(
              spacing: CampusSpace.xs,
              runSpacing: CampusSpace.xs,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.check),
                  label: const Text('Guardar ejemplo'),
                  onPressed: _save,
                ),
                OutlinedButton(
                  onPressed: () => _form.currentState!.reset(),
                  child: const Text('Limpiar'),
                ),
              ],
            ),
            if (_saved) ...[
              const SizedBox(height: CampusSpace.md),
              const CampusNotice(
                title: 'Ejemplo guardado',
                message: 'Este formulario usa datos en memoria.',
                tone: CampusTone.success,
                icon: Icons.check_circle_outline,
              ),
            ],
          ],
        ),
      );
}

class _RecommendationExample extends StatefulWidget {
  const _RecommendationExample();

  @override
  State<_RecommendationExample> createState() => _RecommendationExampleState();
}

class _RecommendationExampleState extends State<_RecommendationExample> {
  bool? _accepted;

  @override
  Widget build(BuildContext context) => CampusCard(
        featured: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recomendación',
              style: Theme.of(context)
                  .textTheme
                  .labelLarge!
                  .copyWith(color: CampusColors.lime),
            ),
            const SizedBox(height: CampusSpace.xs),
            Text(
              'Avanza en Ingeniería de Software',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge!
                  .copyWith(color: CampusColors.surface),
            ),
            const SizedBox(height: CampusSpace.xs),
            const Text('09:30–10:30 · 60 min'),
            const SizedBox(height: CampusSpace.md),
            Wrap(
              spacing: CampusSpace.xs,
              runSpacing: CampusSpace.xs,
              children: [
                FilledButton(
                  style: CampusTheme.featuredButton,
                  onPressed: () => setState(() => _accepted = true),
                  child: const Text('Aceptar'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: CampusColors.surface,
                    side: const BorderSide(color: CampusColors.lime),
                  ).copyWith(
                    side: WidgetStateProperty.resolveWith(
                      (states) => BorderSide(
                        color: CampusColors.lime,
                        width: states.contains(WidgetState.focused) ? 3 : 1,
                      ),
                    ),
                  ),
                  onPressed: () => setState(() => _accepted = false),
                  child: const Text('Rechazar'),
                ),
              ],
            ),
            if (_accepted case final accepted?) ...[
              const SizedBox(height: CampusSpace.sm),
              Semantics(
                liveRegion: true,
                child:
                    Text(accepted ? 'Ejemplo aceptado' : 'Ejemplo rechazado'),
              ),
            ],
          ],
        ),
      );
}

class _TaskExample extends StatelessWidget {
  const _TaskExample();

  @override
  Widget build(BuildContext context) => CampusCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Preparar la entrega',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text('Ingeniería de Software · viernes 4 dic.'),
            const SizedBox(height: CampusSpace.sm),
            const Wrap(
              spacing: CampusSpace.xs,
              runSpacing: CampusSpace.xs,
              children: [
                CampusStatusChip(
                  label: 'Prioridad alta',
                  tone: CampusTone.danger,
                  icon: Icons.flag_outlined,
                ),
                CampusStatusChip(
                  label: 'Prioridad media',
                  tone: CampusTone.warning,
                  icon: Icons.flag_outlined,
                ),
                CampusStatusChip(
                  label: 'Prioridad baja',
                  tone: CampusTone.info,
                  icon: Icons.flag_outlined,
                ),
              ],
            ),
            const SizedBox(height: CampusSpace.md),
            const CampusProgress(
              label: 'Tiempo estimado cubierto',
              value: .4,
              valueLabel: '40 %',
            ),
            const SizedBox(height: CampusSpace.xs),
            const Text('60 de 100 min pendientes'),
          ],
        ),
      );
}

enum _ExampleStatus {
  empty(
    'Vacío',
    'Aún no hay tareas',
    'Las tareas que agregues aparecerán aquí.',
    CampusTone.neutral,
    Icons.inbox_outlined,
  ),
  loading(
    'Carga',
    'Cargando tareas',
    'Consultando los datos del ejemplo.',
    CampusTone.info,
    Icons.sync,
  ),
  success(
    'Confirmación',
    'Cambios guardados',
    'El ejemplo está actualizado.',
    CampusTone.success,
    Icons.check_circle_outline,
  ),
  recoverable(
    'Recuperable',
    'No se pudo confirmar el guardado',
    'La operación pendiente sigue disponible.',
    CampusTone.warning,
    Icons.wifi_off_outlined,
  ),
  failure(
    'Definitivo',
    'La tarea ya no está disponible',
    'Vuelve al ejemplo para elegir otra tarea.',
    CampusTone.danger,
    Icons.error_outline,
  );

  const _ExampleStatus(
    this.label,
    this.title,
    this.message,
    this.tone,
    this.icon,
  );

  final String label;
  final String title;
  final String message;
  final CampusTone tone;
  final IconData icon;
}

class StatesExample extends StatefulWidget {
  const StatesExample({super.key});

  @override
  State<StatesExample> createState() => _StatesExampleState();
}

class _StatesExampleState extends State<StatesExample> {
  var _status = _ExampleStatus.empty;

  @override
  Widget build(BuildContext context) => GalleryPanel(
        title: 'Estados y avisos',
        icon: Icons.feedback_outlined,
        children: [
          Wrap(
            spacing: CampusSpace.xs,
            runSpacing: CampusSpace.xs,
            children: [
              for (final status in _ExampleStatus.values)
                ChoiceChip(
                  label: Text(status.label),
                  selected: _status == status,
                  onSelected: (_) => setState(() => _status = status),
                ),
            ],
          ),
          const SizedBox(height: CampusSpace.md),
          CampusNotice(
            title: _status.title,
            message: _status.message,
            tone: _status.tone,
            icon: _status.icon,
            loading: _status == _ExampleStatus.loading,
            action: switch (_status) {
              _ExampleStatus.loading => TextButton(
                  onPressed: () =>
                      setState(() => _status = _ExampleStatus.success),
                  child: const Text('Ver confirmación'),
                ),
              _ExampleStatus.recoverable => OutlinedButton.icon(
                  onPressed: () =>
                      setState(() => _status = _ExampleStatus.loading),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
              _ExampleStatus.failure => TextButton(
                  onPressed: () =>
                      setState(() => _status = _ExampleStatus.empty),
                  child: const Text('Volver al ejemplo'),
                ),
              _ => null,
            },
          ),
        ],
      );
}

class NavigationExample extends StatelessWidget {
  const NavigationExample({super.key});

  @override
  Widget build(BuildContext context) => const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GalleryPanel(
            title: 'Navegación adaptable',
            icon: Icons.space_dashboard_outlined,
            children: [_NavigationPreview()],
          ),
          SizedBox(height: CampusSpace.lg),
          GalleryPanel(
            title: 'Calendario de muestra',
            icon: Icons.event_available_outlined,
            children: [_CalendarPreview()],
          ),
        ],
      );
}

const _destinations = [
  (Icons.today_outlined, 'Hoy'),
  (Icons.checklist_outlined, 'Tareas'),
  (Icons.calendar_month_outlined, 'Agenda'),
  (Icons.school_outlined, 'Materias'),
];

class _NavigationPreview extends StatefulWidget {
  const _NavigationPreview();

  @override
  State<_NavigationPreview> createState() => _NavigationPreviewState();
}

class _NavigationPreviewState extends State<_NavigationPreview> {
  var _selected = 0;

  @override
  Widget build(BuildContext context) {
    final desktop =
        CampusBreakpoints.ofWidth(MediaQuery.sizeOf(context).width) ==
            CampusLayout.desktop;
    final destination = Text(
      'Destino seleccionado: ${_destinations[_selected].$2}',
      style: Theme.of(context).textTheme.titleMedium,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(CampusRadius.control),
      child: ColoredBox(
        color: CampusColors.canvas,
        child: desktop
            ? ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 360),
                child: IntrinsicHeight(
                  child: Row(
                    children: [
                      NavigationRail(
                        selectedIndex: _selected,
                        onDestinationSelected: (value) =>
                            setState(() => _selected = value),
                        labelType: NavigationRailLabelType.all,
                        destinations: [
                          for (final (icon, title) in _destinations)
                            NavigationRailDestination(
                              icon: Icon(icon),
                              label: Text(title),
                            ),
                        ],
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(CampusSpace.md),
                          child: destination,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(CampusSpace.md),
                    child: destination,
                  ),
                  NavigationBar(
                    selectedIndex: _selected,
                    onDestinationSelected: (value) =>
                        setState(() => _selected = value),
                    destinations: [
                      for (final (icon, title) in _destinations)
                        NavigationDestination(icon: Icon(icon), label: title),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

const _days = [
  ('Lun', '30', 'Lunes'),
  ('Mar', '1', 'Martes'),
  ('Mié', '2', 'Miércoles'),
  ('Jue', '3', 'Jueves'),
  ('Vie', '4', 'Viernes'),
  ('Sáb', '5', 'Sábado'),
  ('Dom', '6', 'Domingo'),
];

const _calendar = [
  (
    day: 0,
    time: '08:00–09:30',
    title: 'Matemáticas II',
    type: 'Clase',
    tone: CampusTone.info,
    icon: Icons.school_outlined,
  ),
  (
    day: 1,
    time: '09:30–11:00',
    title: 'Tiempo para estudiar',
    type: 'Disponibilidad',
    tone: CampusTone.success,
    icon: Icons.schedule_outlined,
  ),
  (
    day: 2,
    time: '11:00–12:30',
    title: 'Bases de Datos',
    type: 'Clase',
    tone: CampusTone.info,
    icon: Icons.school_outlined,
  ),
  (
    day: 3,
    time: '15:00–16:00',
    title: 'Gimnasio',
    type: 'Actividad personal',
    tone: CampusTone.warning,
    icon: Icons.directions_run_outlined,
  ),
  (
    day: 4,
    time: '09:30–11:00',
    title: 'Tiempo para estudiar',
    type: 'Disponibilidad',
    tone: CampusTone.success,
    icon: Icons.schedule_outlined,
  ),
  (
    day: 4,
    time: '11:00–12:30',
    title: 'Ingeniería de Software',
    type: 'Clase',
    tone: CampusTone.info,
    icon: Icons.school_outlined,
  ),
  (
    day: 4,
    time: '15:00–16:00',
    title: 'Gimnasio',
    type: 'Actividad personal',
    tone: CampusTone.warning,
    icon: Icons.directions_run_outlined,
  ),
];

class _CalendarPreview extends StatefulWidget {
  const _CalendarPreview();

  @override
  State<_CalendarPreview> createState() => _CalendarPreviewState();
}

class _CalendarPreviewState extends State<_CalendarPreview> {
  final _weekScroll = ScrollController();
  var _weekly = false;
  var _day = 4;

  @override
  void dispose() {
    _weekScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _calendar.where((entry) => entry.day == _day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('30 nov. – 6 dic. · semana de ejemplo'),
        const SizedBox(height: CampusSpace.xs),
        Wrap(
          spacing: CampusSpace.xs,
          children: [
            ChoiceChip(
              label: const Text('Mi día'),
              selected: !_weekly,
              onSelected: (_) => setState(() => _weekly = false),
            ),
            ChoiceChip(
              label: const Text('Horario semanal'),
              selected: _weekly,
              onSelected: (_) => setState(() => _weekly = true),
            ),
          ],
        ),
        const SizedBox(height: CampusSpace.sm),
        if (_weekly)
          _week()
        else ...[
          Wrap(
            spacing: CampusSpace.xs,
            children: [
              for (final (index, day) in _days.indexed)
                ChoiceChip(
                  label: Text(
                    '${day.$1} ${day.$2}',
                    semanticsLabel: '${day.$3} ${day.$2}',
                  ),
                  selected: _day == index,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _day = index),
                ),
            ],
          ),
          const SizedBox(height: CampusSpace.xs),
          if (entries.isEmpty)
            const Text('Sin actividades ese día.')
          else
            for (final entry in entries)
              Padding(
                padding: const EdgeInsets.only(bottom: CampusSpace.xs),
                child: CampusEvent(
                  title: entry.title,
                  time: entry.time,
                  label: entry.type,
                  icon: entry.icon,
                  tone: entry.tone,
                ),
              ),
        ],
      ],
    );
  }

  Widget _week() => LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final gap = CampusSpace.xs;
          final fit =
              (constraints.maxWidth - gap * (_days.length - 1)) / _days.length;
          final minimum = 144 * scale;
          final scrolls = fit < minimum;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (scrolls)
                const Text('Desplaza el calendario para ver los otros días.'),
              Scrollbar(
                controller: _weekScroll,
                thumbVisibility: scrolls,
                child: SingleChildScrollView(
                  key: const ValueKey('gallery-week-scroll'),
                  controller: _weekScroll,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(bottom: CampusSpace.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (index, day) in _days.indexed)
                        Container(
                          width: scrolls ? minimum : fit,
                          margin: EdgeInsets.only(
                            right: index == _days.length - 1 ? 0 : gap,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              OutlinedButton(
                                onPressed: () => setState(() {
                                  _day = index;
                                  _weekly = false;
                                }),
                                child: Text('${day.$3} ${day.$2}'),
                              ),
                              const SizedBox(height: CampusSpace.xs),
                              for (final entry in _calendar.where(
                                (entry) => entry.day == index,
                              ))
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: CampusSpace.xs,
                                  ),
                                  child: CampusEvent(
                                    title: entry.title,
                                    time: entry.time,
                                    label: entry.type,
                                    icon: entry.icon,
                                    tone: entry.tone,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      );
}
