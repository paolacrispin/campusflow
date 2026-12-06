import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:dabe_student_planner/data/in_memory_manual_class_repository.dart';
import 'package:dabe_student_planner/data/in_memory_personal_block_repository.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/data/in_memory_subject_repository.dart';
import 'package:dabe_student_planner/data/in_memory_task_repository.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:dabe_student_planner/domain/models.dart'
    show ScheduleBlock, StudyPreferences;
import 'package:dabe_student_planner/domain/models/subject.dart';
import 'package:dabe_student_planner/domain/repositories/manual_class_repository.dart';
import 'package:dabe_student_planner/domain/repositories/personal_block_repository.dart';
import 'package:dabe_student_planner/domain/repositories/subject_repository.dart';
import 'package:dabe_student_planner/domain/repositories/task_repository.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:dabe_student_planner/features/agenda/unified_agenda_screen.dart';
import 'package:dabe_student_planner/features/schedule/pdf_selection.dart';
import 'package:dabe_student_planner/features/schedule/schedule_screen.dart';
import 'package:dabe_student_planner/features/schedule/upsa_pdf_parser.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Synthetic fixtures only. The combined read joins the same stores that CRUD edits.
class AgendaFixture {
  AgendaFixture(
    this.user, {
    TaskRepository? tasks,
    InMemoryStudyPreferencesRepository? preferences,
  })  : tasks = tasks ?? InMemoryTaskRepository(user),
        preferences = preferences ??
            InMemoryStudyPreferencesRepository(
              const StudyPreferences(
                startMinute: 8 * 60,
                endMinute: 19 * 60,
                minSessionMinutes: 25,
              ),
            );

  final String user;
  final now = DateTime(2026, 12, 4, 8);
  final firstDate = DateTime(2026, 11, 30);
  final lastDate = DateTime(2026, 12, 31);
  final TaskRepository tasks;
  late final InMemorySubjectRepository subjects = _AgendaFixtureSubjects(this);
  final manual = InMemoryManualClassRepository();
  final personal = InMemoryPersonalBlockRepository();
  final InMemoryStudyPreferencesRepository preferences;
  late final schedule = AgendaFixtureSchedule(this);
  late final availability = AvailabilityService(
    preferences: preferences,
    classes: schedule,
    personalBlocks: personal,
  );

  AgendaSources sources({
    AvailabilityService? service,
    PickPdf? pickPdf,
    ParsePdf? parsePdf,
  }) =>
      AgendaSources(
        availability: service ?? availability,
        manualClasses: manual,
        buildImport: (_, onConfirmed, isSessionCurrent) => ScheduleScreen(
          repository: schedule,
          importOnly: true,
          pickPdf: pickPdf ?? pickAgendaExample,
          parsePdf:
              parsePdf ?? (bytes) async => UpsaPdfParser.parsePdfBytes(bytes),
          onScheduleChanged: onConfirmed,
          isSessionCurrent: isSessionCurrent,
        ),
      );

  Future<void> seed() async {
    final software = await subjects.createSubject(
      Subject(
        id: '',
        userId: user,
        courseCode: 'IS210',
        groupCode: 'A',
        name: 'Ingeniería de Software',
      ),
    );
    await schedule.applyConfirmedImport(
      validFrom: firstDate,
      validUntil: lastDate,
      subjects: [
        const ImportedSubject(
          code: 'MAT205',
          group: 'A',
          name: 'Matemáticas II',
        ),
        const ImportedSubject(
          code: 'BD220',
          group: 'B',
          name: 'Bases de datos',
        ),
      ],
      blocks: [
        for (final day in [1, 3, 5])
          ImportedBlock(
            code: 'MAT205',
            group: 'A',
            weekday: day,
            startMinute: 510,
            endMinute: 600,
            room: 'A-201',
          ),
        for (final day in [2, 4])
          ImportedBlock(
            code: 'BD220',
            group: 'B',
            weekday: day,
            startMinute: 620,
            endMinute: 705,
            room: 'Lab 2',
          ),
      ],
    );
    for (final day in [1, 3, 5]) {
      await manual.createManualClass(
        ManualClassBlock(
          subjectId: software.id,
          weekday: day,
          startMinute: 570,
          endMinute: 660,
          validFrom: firstDate,
          validUntil: lastDate,
          room: 'Lab 1',
        ),
      );
    }
    for (var day = 1; day <= 7; day++) {
      await personal.createPersonalBlock(
        PersonalBlock(
          title: 'Gimnasio',
          weekday: day,
          startMinute: 15 * 60,
          endMinute: 16 * 60,
          validFrom: firstDate,
          validUntil: lastDate,
        ),
      );
    }
  }
}

class _AgendaFixtureSubjects extends InMemorySubjectRepository {
  _AgendaFixtureSubjects(this.fixture) : super(fixture.user, fixture.tasks);

  final AgendaFixture fixture;

  @override
  Future<void> deleteSubject(String id) async {
    final manual = await fixture.manual.getManualClasses();
    if (manual.any((block) => block.subjectId == id) ||
        fixture.schedule._imported.any((block) => block.$2 == id)) {
      throw const SubjectInUse();
    }
    await super.deleteSubject(id);
  }
}

class AgendaFixtureSchedule implements ScheduleRepository {
  AgendaFixtureSchedule(this.fixture);

  final AgendaFixture fixture;
  final _imported = <(String, String, ImportedBlock, DateTime, DateTime)>[];
  int reads = 0;
  bool failReads = false;
  Future<List<ScheduleBlock>>? delayedRead;
  Future<void>? delayedImport;

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async {
    reads++;
    if (failReads) throw StateError('Agenda sintética no disponible');
    if (delayedRead case final pending?) return pending;
    final (monday, sunday) = isoWeekBounds(referenceDate);
    bool withinWeek(DateTime from, DateTime until) =>
        !from.isAfter(sunday) && !until.isBefore(monday);
    final subjects = await fixture.subjects.getSubjects();
    final byId = {for (final subject in subjects) subject.id: subject};
    final manual = await fixture.manual.getManualClasses();
    return [
      for (final (id, subjectId, block, from, until) in _imported)
        if (withinWeek(from, until))
          ScheduleBlock(
            id: id,
            subjectCode: block.code,
            subjectName: byId[subjectId]?.name,
            groupCode: block.group,
            room: block.room,
            weekday: block.weekday,
            startMinute: block.startMinute,
            endMinute: block.endMinute,
            validFrom: from,
            validUntil: until,
          ),
      for (final block in manual)
        if (withinWeek(block.validFrom, block.validUntil))
          ScheduleBlock(
            id: block.id,
            subjectCode: byId[block.subjectId]?.courseCode ?? '',
            subjectName: byId[block.subjectId]?.name,
            groupCode: byId[block.subjectId]?.groupCode,
            room: block.room,
            weekday: block.weekday,
            startMinute: block.startMinute,
            endMinute: block.endMinute,
            validFrom: block.validFrom,
            validUntil: block.validUntil,
          ),
    ];
  }

  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {
    await delayedImport;
    final batch = normalizeConfirmedImport(
      validFrom: validFrom,
      validUntil: validUntil,
      subjects: subjects,
      blocks: blocks,
    );
    final existing = {
      for (final subject in await fixture.subjects.getSubjects())
        (subject.courseCode, subject.groupCode): subject,
    };
    final byCode = <(String, String), String>{};
    for (final item in batch.subjects) {
      final key = (item.code, item.group);
      final old = existing[key];
      final subject = Subject(
        id: old?.id ?? '',
        userId: fixture.user,
        courseCode: item.code,
        groupCode: item.group,
        name: item.name,
        instructor: item.instructor,
      );
      final saved = old == null
          ? await fixture.subjects.createSubject(subject)
          : await fixture.subjects.updateSubject(subject);
      byCode[key] = saved.id;
    }
    _imported.clear();
    for (final block in batch.blocks) {
      _imported.add(
        (
          'pdf-${_imported.length + 1}',
          byCode[(block.code, block.group)]!,
          block,
          batch.validFrom,
          batch.validUntil,
        ),
      );
    }
  }
}

Future<PdfSelection> pickAgendaExample() async {
  final document = PdfDocument();
  document.pageSettings.margins.all = 0;
  final graphics = document.pages.add().graphics;
  final font = PdfStandardFont(PdfFontFamily.helvetica, 11);
  const lines = [
    'SIGLA MATERIA DOCENTE',
    'CS300 - A',
    'PROYECTO SINTETICO',
    '*** HORARIO ***',
    'CS300 A',
    'A-303',
    '13:00 - 14:00',
  ];
  for (var i = 0; i < lines.length; i++) {
    graphics.drawString(
      lines[i],
      font,
      bounds: Rect.fromLTWH(i < 4 ? 60 : 396, 45 + i * 22, 180, 18),
    );
  }
  final bytes = Uint8List.fromList(document.saveSync());
  document.dispose();
  return PdfSelection(
    name: 'horario-sintetico.pdf',
    size: bytes.length,
    readBytes: () async => bytes,
  );
}
