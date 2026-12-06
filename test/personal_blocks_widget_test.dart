import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dabe_student_planner/data/in_memory_personal_block_repository.dart';
import 'package:dabe_student_planner/domain/repositories/personal_block_repository.dart';
import 'package:dabe_student_planner/features/personal_blocks/personal_blocks_section.dart';

class _FailingRepository extends InMemoryPersonalBlockRepository {
  @override
  Future<List<PersonalBlock>> getPersonalBlocks() =>
      throw const PersonalBlockFailure();
}

class _FailingSaveRepository extends InMemoryPersonalBlockRepository {
  @override
  Future<PersonalBlock> createPersonalBlock(PersonalBlock block) =>
      throw const PersonalBlockFailure();
}

class _PendingRepository extends InMemoryPersonalBlockRepository {
  final pending = Completer<List<PersonalBlock>>();

  @override
  Future<List<PersonalBlock>> getPersonalBlocks() => pending.future;
}

Future<void> _show(
  WidgetTester tester,
  PersonalBlockRepository repository,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: PersonalBlocksSection(repository: repository),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _fill(
  WidgetTester tester, {
  String title = 'Trabajo',
  String start = '09:00',
  String end = '10:00',
  String from = '2026-11-01',
  String until = '2026-12-01',
}) async {
  await tester.enterText(find.byKey(const ValueKey('block-title')), title);
  await tester.tap(find.byKey(const ValueKey('block-day')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Lunes').last);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('block-start')), start);
  await tester.enterText(find.byKey(const ValueKey('block-end')), end);
  await tester.enterText(find.byKey(const ValueKey('block-from')), from);
  await tester.enterText(find.byKey(const ValueKey('block-until')), until);
}

void main() {
  testWidgets('vacío, crear, editar y eliminar con confirmación',
      (tester) async {
    final repository = InMemoryPersonalBlockRepository();
    await _show(tester, repository);
    expect(find.text('Aún no tienes actividades personales.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('new-personal-block')));
    await tester.pumpAndSettle();
    await _fill(tester);
    await tester.tap(find.byKey(const ValueKey('save-personal-block')));
    await tester.pumpAndSettle();
    expect(find.text('Trabajo'), findsOneWidget);
    expect((await repository.getPersonalBlocks()).single.title, 'Trabajo');

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar actividad'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('block-title')),
      'Deporte',
    );
    await tester.tap(find.byKey(const ValueKey('save-personal-block')));
    await tester.pumpAndSettle();
    expect((await repository.getPersonalBlocks()).single.title, 'Deporte');

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar actividad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect((await repository.getPersonalBlocks()), hasLength(1));
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar actividad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(await repository.getPersonalBlocks(), isEmpty);
  });

  testWidgets('campos, horas y vigencia inválidos se explican', (tester) async {
    final repository = InMemoryPersonalBlockRepository();
    await _show(tester, repository);
    await tester.tap(find.byKey(const ValueKey('new-personal-block')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-personal-block')));
    await tester.pumpAndSettle();
    expect(find.text('Escribe un título.'), findsOneWidget);
    expect(find.text('Selecciona un día.'), findsOneWidget);
    expect(
      find.text('Indica una fecha válida (AAAA-MM-DD).'),
      findsNWidgets(2),
    );
    await _fill(tester, end: '08:00', until: '2026-10-01');
    await tester.tap(find.byKey(const ValueKey('save-personal-block')));
    await tester.pumpAndSettle();
    expect(
      find.text('La hora de fin debe ser posterior al inicio.'),
      findsOneWidget,
    );
    expect(
      find.text('La fecha de fin debe ser igual o posterior a la de inicio.'),
      findsOneWidget,
    );
    expect(await repository.getPersonalBlocks(), isEmpty);
  });

  testWidgets('permite superposiciones y muestra dos registros',
      (tester) async {
    final repository = InMemoryPersonalBlockRepository();
    for (final title in ['Trabajo', 'Deporte']) {
      await repository.createPersonalBlock(
        PersonalBlock(
          title: title,
          weekday: 1,
          startMinute: 540,
          endMinute: 600,
          validFrom: DateTime(2026, 11, 1),
          validUntil: DateTime(2026, 12, 1),
        ),
      );
    }
    await _show(tester, repository);
    expect(find.text('Trabajo'), findsOneWidget);
    expect(find.text('Deporte'), findsOneWidget);
    expect(find.textContaining('Lunes · 09:00–10:00'), findsNWidgets(2));
  });

  testWidgets('acepta 24:00 solo como fin y conserva el minuto 1440',
      (tester) async {
    final repository = InMemoryPersonalBlockRepository();
    await _show(tester, repository);
    await tester.tap(find.byKey(const ValueKey('new-personal-block')));
    await tester.pumpAndSettle();
    await _fill(tester, start: '23:00', end: '24:00');
    await tester.tap(find.byKey(const ValueKey('save-personal-block')));
    await tester.pumpAndSettle();
    expect((await repository.getPersonalBlocks()).single.endMinute, 1440);
    expect(find.textContaining('23:00–24:00'), findsOneWidget);
  });

  testWidgets('rechaza 24:00 como inicio y 24:01 como fin', (tester) async {
    final repository = InMemoryPersonalBlockRepository();
    await _show(tester, repository);
    await tester.tap(find.byKey(const ValueKey('new-personal-block')));
    await tester.pumpAndSettle();
    await _fill(tester, start: '24:00', end: '24:01');
    await tester.tap(find.byKey(const ValueKey('save-personal-block')));
    await tester.pumpAndSettle();
    expect(find.text('Usa HH:mm entre 00:00 y 23:59.'), findsOneWidget);
    expect(find.text('Usa HH:mm entre 00:00 y 24:00.'), findsOneWidget);
    expect(await repository.getPersonalBlocks(), isEmpty);
  });

  testWidgets('selector abre con fechas escritas fuera de 1900–2100',
      (tester) async {
    await _show(tester, InMemoryPersonalBlockRepository());
    await tester.tap(find.byKey(const ValueKey('new-personal-block')));
    await tester.pumpAndSettle();

    for (final (fieldKey, value) in [
      ('block-from', '1800-06-15'),
      ('block-until', '2200-06-15'),
    ]) {
      final field = find.byKey(ValueKey(fieldKey));
      await tester.enterText(field, value);
      await tester.ensureVisible(field);
      await tester.tap(
        find.descendant(of: field, matching: find.byType(IconButton)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(DatePickerDialog), findsOneWidget);
      Navigator.of(tester.element(find.byType(DatePickerDialog))).pop();
      await tester.pumpAndSettle();
      expect(tester.widget<TextFormField>(field).controller!.text, value);
    }
  });

  testWidgets('error de carga ofrece reintentar sin detalles internos',
      (tester) async {
    await _show(tester, _FailingRepository());
    expect(
      find.text('No se pudieron cargar las actividades. Inténtalo de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('Reintentar actividades'), findsOneWidget);
    expect(find.textContaining('PersonalBlockFailure'), findsNothing);
  });

  testWidgets('error de guardado conserva el formulario', (tester) async {
    await _show(tester, _FailingSaveRepository());
    await tester.tap(find.byKey(const ValueKey('new-personal-block')));
    await tester.pumpAndSettle();
    await _fill(tester);
    await tester.tap(find.byKey(const ValueKey('save-personal-block')));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo guardar el cambio. Inténtalo de nuevo.'),
      findsWidgets,
    );
    expect(find.byKey(const ValueKey('block-title')), findsOneWidget);
    expect(find.textContaining('PersonalBlockFailure'), findsNothing);
  });

  testWidgets('formulario cabe en viewport móvil', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _show(tester, InMemoryPersonalBlockRepository());
    await tester.tap(find.byKey(const ValueKey('new-personal-block')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('save-personal-block')), findsOneWidget);
  });

  testWidgets('salir de Horario durante la carga no causa errores',
      (tester) async {
    final repository = _PendingRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PersonalBlocksSection(repository: repository)),
      ),
    );
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    repository.pending.complete([]);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
