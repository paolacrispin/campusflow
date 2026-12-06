import 'package:flutter/material.dart';

import '../../design_system/campus_components.dart';
import '../../design_system/campus_tokens.dart';
import 'unified_agenda_controller.dart';

const agendaDays = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];
const agendaShortDays = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
const _months = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

String agendaDate(DateTime date) => '${date.day} ${_months[date.month - 1]}';

String agendaTime(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

String agendaDuration(int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return '$rest min';
  return rest == 0 ? '$hours h' : '$hours h $rest min';
}

extension AgendaCategoryStyle on AgendaCategory {
  String get label => switch (this) {
        AgendaCategory.imported => 'Clase importada',
        AgendaCategory.manual => 'Clase manual',
        AgendaCategory.unclassified => 'Clase universitaria',
        AgendaCategory.personal => 'Actividad personal',
        AgendaCategory.free => 'Espacio libre',
      };

  IconData get icon => switch (this) {
        AgendaCategory.imported => Icons.school_outlined,
        AgendaCategory.manual => Icons.edit_calendar_outlined,
        AgendaCategory.unclassified => Icons.school_outlined,
        AgendaCategory.personal => Icons.person_outline,
        AgendaCategory.free => Icons.auto_stories_outlined,
      };

  CampusTone get tone => switch (this) {
        AgendaCategory.imported => CampusTone.info,
        AgendaCategory.manual => CampusTone.success,
        AgendaCategory.unclassified => CampusTone.neutral,
        AgendaCategory.personal => CampusTone.warning,
        AgendaCategory.free => CampusTone.success,
      };
}

class AgendaTimelineEntry extends StatelessWidget {
  const AgendaTimelineEntry({
    super.key,
    required this.entry,
    required this.onOpen,
  });

  final AgendaEntry entry;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final category = entry.category;
    return CampusCard(
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(CampusRadius.control),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: category.tone.background,
                borderRadius: BorderRadius.circular(CampusRadius.control),
              ),
              child: Padding(
                padding: const EdgeInsets.all(CampusSpace.xs),
                child: Icon(category.icon, color: category.tone.foreground),
              ),
            ),
            const SizedBox(width: CampusSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${agendaTime(entry.start)}–${agendaTime(entry.end)} · ${agendaDuration(entry.minutes)}',
                    style: text.labelLarge
                        ?.copyWith(color: category.tone.foreground),
                  ),
                  const SizedBox(height: CampusSpace.xxs),
                  Text(entry.title, style: text.titleMedium),
                  Text(category.label, style: text.bodySmall),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18),
          ],
        ),
      ),
    );
  }
}
