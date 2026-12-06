import 'dart:async';

import 'package:dabe_student_planner/app_shell.dart';
import 'package:dabe_student_planner/data/in_memory_study_preferences_repository.dart';
import 'package:dabe_student_planner/design_system/campus_form_editor.dart';
import 'package:dabe_student_planner/domain/auth_repository.dart';
import 'package:dabe_student_planner/domain/availability_service.dart';
import 'package:dabe_student_planner/domain/models.dart'
    show ScheduleBlock, StudyPreferences;
import 'package:dabe_student_planner/domain/repositories/personal_block_repository.dart';
import 'package:dabe_student_planner/features/agenda/agenda_week_grid.dart';
import 'package:dabe_student_planner/features/agenda/unified_agenda_screen.dart';
import 'package:dabe_student_planner/features/navigation/campus_navigation.dart';
import 'package:dabe_student_planner/features/schedule/import_review_page.dart';
import 'package:dabe_student_planner/features/schedule/upsa_pdf_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/support/agenda_fixture.dart';
import 'widget_test.dart' show FakeAuth;

const _calendarScroll = ValueKey('unified-agenda');
const _horizontalGrid = ValueKey('agenda-week-horizontal');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target, warnIfMissed: true);
  await tester.pumpAndSettle();
}

Future<void> _nav(WidgetTester tester, String destination) async {
  final navigation = find.byType(NavigationBar).evaluate().isEmpty
      ? find.byType(NavigationRail)
      : find.byType(NavigationBar);
  await _tap(
    tester,
    find.descendant(of: navigation, matching: find.text(destination)),
  );
}

Finder _outerScroll() => find
    .descendant(
      of: find.byKey(_calendarScroll),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _reveal(WidgetTester tester, Finder target, double delta) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, delta, scrollable: _outerScroll());
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<void> _view(WidgetTester tester, AgendaView view) async {
  final chip = find.byKey(ValueKey(view));
  if (chip.evaluate().isEmpty) {
    tester.state<ScrollableState>(_outerScroll()).position.jumpTo(0);
    await tester.pumpAndSettle();
  }
  await _reveal(tester, chip, 100);
  await _tap(tester, chip);
}

Future<void> _add(WidgetTester tester, String choice) async {
  await _tap(tester, find.text('Añadir'));
  await _tap(tester, find.widgetWithText(MenuItemButton, choice));
}

Finder _day(String source, String id) =>
    find.byKey(ValueKey('agenda-day-entry-$source-$id'));
Finder _week(String source, String id) =>
    find.byKey(ValueKey('agenda-week-event-$source-$id'));

Future<void> _mount(
  WidgetTester tester,
  AgendaFixture fixture, {
  AgendaSources? sources,
  FakeAuth? auth,
  Size size = const Size(980, 1100),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final login = auth ?? FakeAuth(AuthUser(fixture.user));
  addTearDown(login.changes.close);
  await tester.pumpWidget(
    StudentPlannerApp(
      repository: login,
      taskRepositoryFactory: (_) => fixture.tasks,
      subjectRepositoryFactory: (_, __) => fixture.subjects,
      studyPreferencesRepositoryFactory: (_) => fixture.preferences,
      agendaSources: sources ?? fixture.sources(),
      clock: () => fixture.now,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester, String key, String value) async {
  final field = find.byKey(ValueKey(key));
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'Mi día respeta vigencias, unión de ocupados, buffer y sesión mínima',
      (tester) async {
    final fixture = AgendaFixture('a');
    await fixture.seed();
    await fixture.personal.createPersonalBlock(
      PersonalBlock(
        title: 'Actividad caducada',
        weekday: DateTime.friday,
        startMinute: 12 * 60,
        endMinute: 13 * 60,
        validFrom: fixture.firstDate,
        validUntil: DateTime(2026, 12, 3),
      ),
    );
    await _mount(tester, fixture);
    await _nav(tester, 'Agenda');
    expect(find.text('Viernes, 4 dic'), findsOneWidget);
    expect(find.text('7 h 10 min disponibles para estudiar'), findsOneWidget);
    final imported = _day('imported', 'pdf-3');
    final manual = _day('manual', 'manual-3');
    final personal = _day('personal', 'personal-5');
    expect(imported, findsOneWidget);
    expect(manual, findsOneWidget);
    expect(personal, findsOneWidget);
    expect(
      tester.getTopLeft(imported).dy,
      lessThan(tester.getTopLeft(manual).dy),
    );
    expect(
      tester.getTopLeft(manual).dy,
      lessThan(tester.getTopLeft(personal).dy),
    );
    expect(find.text('08:00–08:25 · 25 min'), findsOneWidget);
    expect(find.text('11:05–14:55 · 3 h 50 min'), findsOneWidget);
    expect(find.text('Actividad caducada'), findsNothing);

    await _tap(tester, find.byKey(const ValueKey('agenda-day-2')));
    expect(find.text('Martes, 1 dic'), findsOneWidget);
    expect(find.text('Disponibilidad desde hoy'), findsOneWidget);
    expect(find.text('Tiempo para estudiar'), findsNothing);
    expect(find.text('Bases de datos'), findsOneWidget);
    await _tap(tester, find.byTooltip('Semana siguiente'));
    expect(find.text('Martes, 8 dic'), findsOneWidget);
    expect(find.textContaining('disponibles para estudiar'), findsOneWidget);
    await _tap(tester, find.text('Volver a hoy'));
    expect(find.text('Viernes, 4 dic'), findsOneWidget);
    expect(find.text('7 h 10 min disponibles para estudiar'), findsOneWidget);
  });

  testWidgets('la cuadrícula separa superposiciones y los filtros son visuales',
      (tester) async {
    final fixture = AgendaFixture('a');
    await fixture.seed();
    await fixture.personal.createPersonalBlock(
      PersonalBlock(
        title: 'Cierre del día',
        weekday: DateTime.friday,
        startMinute: 1439,
        endMinute: 1440,
        validFrom: fixture.firstDate,
        validUntil: fixture.lastDate,
      ),
    );
    await _mount(tester, fixture, size: const Size(1440, 900));
    await _nav(tester, 'Agenda');
    await _view(tester, AgendaView.week);

    final imported = _week('imported', 'pdf-3');
    final manual = _week('manual', 'manual-3');
    final personal = _week('personal', 'personal-5');
    expect(imported, findsOneWidget);
    expect(manual, findsOneWidget);
    expect(personal, findsOneWidget);
    final a = tester.getRect(imported);
    final b = tester.getRect(manual);
    expect(a.top, lessThan(b.top));
    expect(a.bottom, greaterThan(b.top));
    expect(a.right, lessThanOrEqualTo(b.left));
    expect(find.text('Tiempo para estudiar'), findsNothing);
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('24:00'), findsOneWidget);
    final lastMinute = _week('personal', 'personal-8');
    for (final event in [manual, imported, personal, lastMinute]) {
      final size = tester.getSize(event);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
    final interval = find.descendant(
      of: lastMinute,
      matching: find.byKey(const ValueKey('agenda-week-short-interval')),
    );
    expect(tester.getSize(interval).height, closeTo(56 / 60, 0.01));
    expect(
      tester.getBottomLeft(interval).dy,
      closeTo(tester.getTopLeft(find.text('24:00')).dy, 0.01),
    );

    final eventContent = find.descendant(
      of: imported,
      matching: find.byType(LayoutBuilder),
    );
    Focus.of(tester.element(eventContent)).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Aula A-201'), findsOneWidget);
    expect(find.text('Editar'), findsNothing);
    expect(find.text('Eliminar'), findsNothing);
    await _tap(tester, find.text('Cerrar'));
    await _tap(tester, lastMinute);
    expect(find.text('23:59–24:00 · 1 min'), findsOneWidget);
    await _tap(tester, find.text('Cerrar'));

    final reads = fixture.schedule.reads;
    await _tap(tester, find.text('Personal'));
    expect(imported, findsNothing);
    expect(personal, findsOneWidget);
    await _tap(tester, find.text('Clases'));
    expect(manual, findsOneWidget);
    expect(personal, findsNothing);
    expect(fixture.schedule.reads, reads);
    await _view(tester, AgendaView.day);
    expect(find.text('7 h 10 min disponibles para estudiar'), findsOneWidget);
    expect(_day('personal', 'personal-5'), findsOneWidget);
  });

  testWidgets(
      'distingue preferencias ausentes, cero huecos y fallos de lectura',
      (tester) async {
    final fixture = AgendaFixture('a');
    await fixture.seed();
    final prefs = InMemoryStudyPreferencesRepository();
    await _mount(
      tester,
      fixture,
      sources: fixture.sources(
        service: AvailabilityService(
          preferences: prefs,
          classes: fixture.schedule,
          personalBlocks: fixture.personal,
        ),
      ),
    );
    await _nav(tester, 'Agenda');
    expect(find.text('Configura tus preferencias'), findsOneWidget);
    expect(find.text('Gimnasio'), findsOneWidget);
    expect(find.text('Tiempo para estudiar'), findsNothing);

    fixture.schedule.failReads = true;
    await _tap(tester, find.byTooltip('Actualizar agenda'));
    expect(find.text('Disponibilidad sin calcular'), findsOneWidget);
    expect(find.text('Tiempo para estudiar'), findsNothing);
    expect(find.text('Gimnasio'), findsOneWidget);
    expect(find.textContaining('sintética no disponible'), findsNothing);

    fixture.schedule.failReads = false;
    await prefs.saveStudyPreferences(
      const StudyPreferences(startMinute: 900, endMinute: 960),
    );
    await _tap(tester, find.text('Reintentar agenda'));
    expect(find.text('0 min disponibles para estudiar'), findsOneWidget);
    expect(
      find.text('No hay espacios disponibles para este día.'),
      findsOneWidget,
    );
  });

  testWidgets('Añadir abre clase y actualiza la materia al regresar',
      (tester) async {
    final fixture = AgendaFixture('a');
    await _mount(tester, fixture);
    await _nav(tester, 'Agenda');
    await _add(tester, 'Clase universitaria');
    expect(find.text('Primero añade una materia'), findsOneWidget);
    await _tap(tester, find.text('Entendido'));
    await _nav(tester, 'Materias');
    await _tap(tester, find.text('Nueva materia'));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'CAL120');
    await tester.enterText(fields.at(1), 'A');
    await tester.enterText(fields.at(2), 'Cálculo renovado');
    await _tap(tester, find.text('Guardar'));
    await _nav(tester, 'Agenda');
    await _add(tester, 'Clase universitaria');
    expect(find.byKey(const ValueKey('save-manual-class')), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('class-subject')));
    await _tap(tester, find.text('CAL120 · A · Cálculo renovado').last);
    expect(
      tester
          .state<FormFieldState<String>>(
            find.byKey(const ValueKey('class-subject')),
          )
          .value,
      (await fixture.subjects.getSubjects()).single.id,
    );
  });

  testWidgets(
      'alta, cambios y eliminación de una actividad actualizan el calendario',
      (tester) async {
    final fixture = AgendaFixture('a');
    await fixture.seed();
    await _mount(tester, fixture);
    await _nav(tester, 'Agenda');
    await _add(tester, 'Actividad personal');
    await _fill(tester, 'block-title', 'Tutoría');
    await _tap(tester, find.byKey(const ValueKey('block-day')));
    await _tap(tester, find.text('Viernes').last);
    await _fill(tester, 'block-start', '16:30');
    await _fill(tester, 'block-end', '17:30');
    await _fill(tester, 'block-from', '2026-12-04');
    await _fill(tester, 'block-until', '2026-12-31');
    await _tap(tester, find.byKey(const ValueKey('save-personal-block')));
    expect(find.text('5 h 40 min disponibles para estudiar'), findsOneWidget);
    final activity = _day('personal', 'personal-8');
    await _reveal(tester, activity, 150);
    await _tap(tester, activity);
    await _tap(tester, find.text('Editar'));
    await _fill(tester, 'block-title', 'Tutoría actualizada');
    await _fill(tester, 'block-end', '17:00');
    await _tap(tester, find.byKey(const ValueKey('save-personal-block')));
    await _reveal(tester, activity, 150);
    expect(find.text('Tutoría actualizada'), findsOneWidget);
    expect(find.text('6 h 10 min disponibles para estudiar'), findsOneWidget);
    await _reveal(tester, activity, 150);
    await _tap(tester, activity);
    await _tap(tester, find.text('Eliminar'));
    await _tap(tester, find.text('Eliminar'));
    expect(activity, findsNothing);
    expect(find.text('7 h 10 min disponibles para estudiar'), findsOneWidget);
  });

  testWidgets('el PDF sintético conserva revisión, tamaño, pestaña y vistas',
      (tester) async {
    final fixture = AgendaFixture('a');
    await fixture.seed();
    await _mount(tester, fixture, size: const Size(390, 844));
    await _nav(tester, 'Agenda');
    await _add(tester, 'Importar horario UPSA');
    await _tap(tester, find.byKey(const ValueKey('pick-pdf')));
    expect(
      find.textContaining('Extracción terminada: 1 materias y 1 bloques'),
      findsOneWidget,
    );
    await _tap(tester, find.byKey(const ValueKey('review-pdf')));
    final name = find.byWidgetPredicate(
      (widget) =>
          widget is TextFormField &&
          widget.key.toString().contains('subject-name-'),
    );
    await tester.enterText(name, 'Proyecto revisado');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Volver a la agenda'));
    await _view(tester, AgendaView.week);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    await _nav(tester, 'Materias');
    await _nav(tester, 'Agenda');
    await _add(tester, 'Importar horario UPSA');
    await _tap(tester, find.byKey(const ValueKey('review-pdf')));
    expect(find.text('Proyecto revisado'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('confirm-button')));
    await _tap(tester, find.text('Sí, importar'));
    await _fill(tester, 'campus-local-date', '04/12/2026');
    await _tap(tester, find.text('Confirmar fecha'));
    await _fill(tester, 'campus-local-date', '31/12/2026');
    await _tap(tester, find.text('Confirmar fecha'));
    await _view(tester, AgendaView.day);
    final imported = _day('imported', 'pdf-1');
    await _reveal(tester, imported, 150);
    expect(find.text('Proyecto revisado'), findsOneWidget);
    expect((await fixture.manual.getManualClasses()), hasLength(3));
    expect((await fixture.personal.getPersonalBlocks()), hasLength(7));
    expect(tester.takeException(), isNull);
  });

  testWidgets('la confirmación actualiza Agenda si ya se cerró la revisión',
      (tester) async {
    final fixture = AgendaFixture('a');
    await fixture.seed();
    final confirmation = Completer<void>();
    fixture.schedule.delayedImport = confirmation.future;
    await _mount(tester, fixture, size: const Size(390, 844));
    await _nav(tester, 'Agenda');
    await _add(tester, 'Importar horario UPSA');
    await _tap(tester, find.byKey(const ValueKey('pick-pdf')));
    await _tap(tester, find.byKey(const ValueKey('review-pdf')));
    await _tap(tester, find.byKey(const ValueKey('confirm-button')));
    await _tap(tester, find.text('Sí, importar'));
    await _fill(tester, 'campus-local-date', '04/12/2026');
    await _tap(tester, find.text('Confirmar fecha'));
    await _fill(tester, 'campus-local-date', '31/12/2026');
    await _tap(tester, find.text('Confirmar fecha'));

    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Volver a la agenda'));
    final reads = fixture.schedule.reads;
    confirmation.complete();
    await tester.pumpAndSettle();

    expect(fixture.schedule.reads, greaterThan(reads));
    final imported = _day('imported', 'pdf-1');
    await _reveal(tester, imported, 150);
    expect(find.text('PROYECTO SINTETICO'), findsOneWidget);
  });

  testWidgets('un cambio de semana invalida lecturas tardías', (tester) async {
    final fixture = AgendaFixture('a');
    final delayed = Completer<List<ScheduleBlock>>();
    fixture.schedule.delayedRead = delayed.future;
    await _mount(tester, fixture);
    // Mientras Mi día calcula, evitamos esperar la animación de carga.
    await tester.tap(find.text('Agenda'));
    await tester.pump();
    expect(find.text('Calculando disponibilidad…'), findsOneWidget);
    fixture.schedule.delayedRead = null;
    await tester.tap(find.byTooltip('Semana siguiente'));
    await tester.pumpAndSettle();
    delayed.complete([
      ScheduleBlock(
        id: 'confidential',
        subjectCode: 'RE100',
        subjectName: 'Respuesta de semana anterior',
        weekday: DateTime.friday,
        startMinute: 480,
        endMinute: 540,
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Viernes, 11 dic'), findsOneWidget);
    expect(find.text('Respuesta de semana anterior'), findsNothing);
    expect(find.text('11 h disponibles para estudiar'), findsOneWidget);
  });

  testWidgets('al cambiar de cuenta se descarta un PDF que estaba extrayéndose',
      (tester) async {
    final fixture = AgendaFixture('a');
    final auth = FakeAuth(const AuthUser('a'));
    final parsing = Completer<UpsaScheduleResult>();
    var began = false;
    await _mount(
      tester,
      fixture,
      auth: auth,
      sources: fixture.sources(
        parsePdf: (_) {
          began = true;
          return parsing.future;
        },
      ),
    );
    await _nav(tester, 'Agenda');
    await _add(tester, 'Importar horario UPSA');
    await tester.tap(find.byKey(const ValueKey('pick-pdf')));
    for (var i = 0; i < 5 && !began; i++) {
      await tester.pump();
    }
    expect(began, isTrue);
    auth.user = const AuthUser('b');
    auth.changes.add(auth.user);
    await tester.pumpAndSettle();
    parsing.complete(UpsaScheduleResult(subjects: [], blocks: [], issues: []));
    await tester.pumpAndSettle();
    await _nav(tester, 'Agenda');
    await _add(tester, 'Importar horario UPSA');
    expect(
      find.text('Sin archivo seleccionado. Elige un PDF de horario UPSA.'),
      findsOneWidget,
    );
    expect(find.byType(ImportReviewPage), findsNothing);
  });

  testWidgets(
    'creación y edición separan etiquetas y permiten guardar con teclado al 200 %',
    (tester) async {
      final fixture = AgendaFixture('a');
      await fixture.seed();
      await _mount(tester, fixture, size: const Size(320, 720), scale: 2);
      addTearDown(tester.view.resetViewInsets);
      await _nav(tester, 'Agenda');

      for (final (flow, saveKey, textKey, entry) in [
        (
          'Clase universitaria',
          'save-manual-class',
          'class-room',
          _day('manual', 'manual-3'),
        ),
        (
          'Actividad personal',
          'save-personal-block',
          'block-title',
          _day('personal', 'personal-5'),
        ),
      ]) {
        await _add(tester, flow);
        for (final editing in [false, true]) {
          if (editing) {
            await _reveal(tester, entry, 150);
            await _tap(tester, entry);
            await _tap(tester, find.text('Editar'));
          }
          final fields = find.byType(CampusFormField);
          for (var i = 0; i < fields.evaluate().length; i++) {
            final field = fields.at(i);
            final label = find
                .descendant(
                  of: field,
                  matching: find.byType(ExcludeSemantics),
                )
                .first;
            final input = find
                .descendant(
                  of: field,
                  matching: find.byWidgetPredicate(
                    (widget) => widget is FormField || widget is OutlinedButton,
                  ),
                )
                .first;
            expect(
              tester.getTopLeft(input).dy - tester.getBottomLeft(label).dy,
              closeTo(8, 0.1),
            );
            if (i > 0) {
              expect(
                tester.getTopLeft(field).dy -
                    tester.getBottomLeft(fields.at(i - 1)).dy,
                closeTo(16, 0.1),
              );
            }
          }
          if (flow == 'Clase universitaria' && !editing) {
            await _tap(tester, find.byKey(const ValueKey('class-from')));
            expect(find.text('Inicio de vigencia'), findsOneWidget);
            await _fill(tester, 'campus-local-date', '04/12/2026');
            await _tap(tester, find.text('Confirmar fecha'));
          }
          await _fill(tester, textKey, 'Dato de prueba');
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          await tester.pumpAndSettle();
          expect(tester.testTextInput.isVisible, isTrue);
          final save = find.byKey(ValueKey(saveKey));
          await tester.ensureVisible(save);
          await tester.pumpAndSettle();
          expect(save.hitTestable(), findsOneWidget);
          expect(tester.getBottomLeft(save).dy, lessThanOrEqualTo(420));
          expect(tester.takeException(), isNull);
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          await _tap(tester, find.text('Cancelar'));
        }
        tester.state<ScrollableState>(_outerScroll()).position.jumpTo(0);
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets('Agenda móvil crea, edita y elimina una clase manual',
      (tester) async {
    final fixture = AgendaFixture('a');
    await fixture.seed();
    await _mount(tester, fixture, size: const Size(390, 844));
    await _nav(tester, 'Agenda');
    await _add(tester, 'Clase universitaria');
    await _tap(tester, find.byKey(const ValueKey('class-subject')));
    await _tap(tester, find.textContaining('Matemáticas II').last);
    await _tap(tester, find.byKey(const ValueKey('class-day')));
    await _tap(tester, find.text('Viernes').last);
    await _fill(tester, 'class-start', '17:00');
    await _fill(tester, 'class-end', '18:00');
    await _fill(tester, 'class-room', 'A-500');
    for (final (key, value) in [
      ('class-from', '04/12/2026'),
      ('class-until', '31/12/2026'),
    ]) {
      await _tap(tester, find.byKey(ValueKey(key)));
      await _fill(tester, 'campus-local-date', value);
      await _tap(tester, find.text('Confirmar fecha'));
    }
    final save = find.byKey(const ValueKey('save-manual-class'));
    await _tap(tester, save);
    final created = (await fixture.manual.getManualClasses())
        .singleWhere((block) => block.room == 'A-500');
    final entry = _day('manual', created.id);
    await _reveal(tester, entry, 150);
    await _tap(tester, entry);
    expect(find.text('Aula A-500'), findsOneWidget);
    await _tap(tester, find.text('Editar'));
    await _fill(tester, 'class-room', 'A-501');
    await _tap(tester, save);
    await _reveal(tester, entry, 150);
    await _tap(tester, entry);
    expect(find.text('Aula A-501'), findsOneWidget);
    await _tap(tester, find.text('Eliminar'));
    await _tap(tester, find.text('Eliminar'));
    expect((await fixture.manual.getManualClasses()), hasLength(3));
    expect(entry, findsNothing);
  });

  for (final (width, height, scale) in [
    (320.0, 720.0, 1.0),
    (360.0, 740.0, 1.0),
    (390.0, 844.0, 1.0),
    (430.0, 932.0, 1.0),
    (768.0, 1024.0, 1.0),
    (1024.0, 768.0, 1.0),
    (1440.0, 900.0, 1.0),
    (844.0, 390.0, 1.0),
    (320.0, 720.0, 2.0),
    (844.0, 390.0, 2.0),
    (1440.0, 900.0, 2.0),
  ]) {
    testWidgets('Agenda cabe a ${width}×$height con escala $scale',
        (tester) async {
      final fixture = AgendaFixture('a');
      await fixture.seed();
      await _mount(tester, fixture, size: Size(width, height), scale: scale);
      await _nav(tester, 'Agenda');
      expect(find.text('Mi agenda'), findsOneWidget);
      final sunday = find.byKey(const ValueKey('agenda-day-7'));
      await _reveal(tester, sunday, 120);
      expect(sunday.hitTestable(), findsOneWidget);
      await _view(tester, AgendaView.week);
      final grid = find.byType(AgendaWeekGrid);
      await tester.scrollUntilVisible(
        grid,
        140,
        scrollable: find
            .descendant(
              of: find.byKey(_calendarScroll),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.byKey(_horizontalGrid), findsOneWidget);
      final horizontal = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(_horizontalGrid),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      if (width <= 430) {
        expect(horizontal.position.maxScrollExtent, greaterThan(0));
        horizontal.position.jumpTo(horizontal.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(horizontal.position.pixels, greaterThan(0));
      } else if (width == 1440 && scale == 1) {
        expect(horizontal.position.maxScrollExtent, closeTo(0, 0.1));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
