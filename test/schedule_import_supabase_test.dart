// HU-04 · Integración REAL contra un proyecto Supabase de DESARROLLO.
//
// Se SALTA si faltan variables de entorno, así CI no necesita secretos.
// Requiere aplicada la migración 202611170001_apply_confirmed_import.sql
// y dos cuentas de prueba ya confirmadas (nunca cuentas reales de estudiantes).
//
//   PowerShell:
//     $env:SUPABASE_URL="https://<proyecto>.supabase.co"
//     $env:SUPABASE_ANON_KEY="<publishable/anon key>"
//     $env:TEST_USER_A_EMAIL="..."; $env:TEST_USER_A_PASSWORD="..."
//     $env:TEST_USER_B_EMAIL="..."; $env:TEST_USER_B_PASSWORD="..."
//     flutter test test/schedule_import_supabase_test.dart
//
// Usa datos sintéticos con sigla ZZT* y vigencia en 2099 para no tocar
// datos reales; limpia antes y después.
import 'dart:io';

import 'package:dabe_student_planner/data/supabase_schedule_repository.dart';
import 'package:dabe_student_planner/domain/schedule_import.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _vars = [
  'SUPABASE_URL',
  'SUPABASE_ANON_KEY',
  'TEST_USER_A_EMAIL',
  'TEST_USER_A_PASSWORD',
  'TEST_USER_B_EMAIL',
  'TEST_USER_B_PASSWORD',
];

final _env = Platform.environment;
final _missing = _vars.where((v) => (_env[v] ?? '').isEmpty).toList();

final _from = DateTime(2099, 2, 2);
final _until = DateTime(2099, 6, 27);
final _week = DateTime(2099, 3, 4); // miércoles dentro de la vigencia

const _subjects = [
  ImportedSubject(code: 'ZZT101', group: 'A', name: 'Sintética I'),
  ImportedSubject(code: 'ZZT101', group: 'Z2', name: 'Sintética I'),
  ImportedSubject(code: 'ZZT202', group: 'B', name: 'Sintética II', instructor: 'Docente X'),
];
const _blocks = [
  ImportedBlock(code: 'ZZT101', group: 'A', weekday: 1, startMinute: 450, endMinute: 540, room: 'S-1'),
  ImportedBlock(code: 'ZZT101', group: 'A', weekday: 3, startMinute: 450, endMinute: 540, room: 'S-1'),
  ImportedBlock(code: 'ZZT101', group: 'Z2', weekday: 1, startMinute: 450, endMinute: 540),
  ImportedBlock(code: 'ZZT202', group: 'B', weekday: 2, startMinute: 600, endMinute: 690, room: 'S-2'),
];

/// Acepta la URL base o la copiada del endpoint REST (".../rest/v1/").
String _baseUrl() => _env['SUPABASE_URL']!
    .trim()
    .replaceFirst(RegExp(r'/rest/v1/?$'), '')
    .replaceFirst(RegExp(r'/+$'), '');

Future<SupabaseClient> _signIn(String prefix) async {
  final c = SupabaseClient(
    _baseUrl(),
    _env['SUPABASE_ANON_KEY']!,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  await c.auth.signInWithPassword(
    email: _env['${prefix}_EMAIL']!,
    password: _env['${prefix}_PASSWORD']!,
  );
  return c;
}

Future<void> _cleanup(SupabaseClient c) async {
  final uid = c.auth.currentUser!.id;
  await c.from('schedule_blocks').delete().eq('user_id', uid).gte('valid_from', '2099-01-01');
  await c.from('subjects').delete().eq('user_id', uid).like('course_code', 'ZZT%');
}

Future<List<Map<String, dynamic>>> _rows(SupabaseClient c) async {
  final r = await c
      .from('schedule_blocks')
      .select('id, source, weekday, start_minute, end_minute, room, '
          'subjects!schedule_blocks_subject_id_fkey(course_code, group_code)')
      .gte('valid_from', '2099-01-01');
  return List<Map<String, dynamic>>.from(r);
}

String _identity(Map<String, dynamic> r) {
  final s = r['subjects'] as Map<String, dynamic>?;
  return '${r['source']}|${s?['course_code']}-${s?['group_code']}|'
      '${r['weekday']}|${r['start_minute']}|${r['end_minute']}';
}

void main() {
  late SupabaseClient a;
  late SupabaseClient b;
  late SupabaseScheduleRepository repoA;
  late SupabaseScheduleRepository repoB;
  var ready = false; // true solo si ambos inicios de sesión funcionaron.

  Future<void> importA() => repoA.applyConfirmedImport(
        validFrom: _from,
        validUntil: _until,
        subjects: _subjects,
        blocks: _blocks,
      );

  setUpAll(() async {
    if (_missing.isNotEmpty) return;
    a = await _signIn('TEST_USER_A');
    b = await _signIn('TEST_USER_B');
    expect(a.auth.currentUser!.id, isNot(b.auth.currentUser!.id));
    repoA = SupabaseScheduleRepository(a);
    repoB = SupabaseScheduleRepository(b);
    await _cleanup(a);
    await _cleanup(b);
    ready = true;
  });

  tearDownAll(() async {
    if (_missing.isNotEmpty || !ready) return;
    await _cleanup(a);
    await _cleanup(b);
    await a.dispose();
    await b.dispose();
  });

  final skip = _missing.isEmpty ? null : 'Faltan variables: ${_missing.join(', ')}';

  group('HU-04 Supabase real', skip: skip, () {
    test('importar dos veces no duplica (idempotente)', () async {
      await importA();
      final first = (await _rows(a)).map(_identity).toList()..sort();
      expect(first, hasLength(_blocks.length));

      await importA();
      final second = (await _rows(a)).map(_identity).toList()..sort();
      expect(second, first);

      final week = await repoA.listForWeek(_week);
      expect(week, hasLength(_blocks.length));
    });

    test('reimportar no borra bloques manuales ni duplica uno idéntico', () async {
      final uid = a.auth.currentUser!.id;
      final subj = await a
          .from('subjects')
          .select('id')
          .eq('course_code', 'ZZT101')
          .eq('group_code', 'A')
          .single();
      // Manual distinto a cualquier clase del PDF.
      await a.from('schedule_blocks').insert({
        'user_id': uid,
        'subject_id': subj['id'],
        'weekday': 5,
        'start_minute': 900,
        'end_minute': 960,
        'valid_from': '2099-02-02',
        'valid_until': '2099-06-27',
        'source': 'manual',
      });
      // Manual idéntico a una clase del PDF (lunes 07:30-09:00 ZZT101-A).
      await a.from('schedule_blocks').insert({
        'user_id': uid,
        'subject_id': subj['id'],
        'weekday': 1,
        'start_minute': 450,
        'end_minute': 540,
        'valid_from': '2099-02-02',
        'valid_until': '2099-06-27',
        'source': 'manual',
      });

      await importA();
      final ids = (await _rows(a)).map(_identity).toList();
      expect(ids.where((i) => i.startsWith('manual|')), hasLength(2));
      // La clase idéntica al manual no se vuelve a insertar como PDF.
      expect(ids, isNot(contains('pdf_upsa|ZZT101-A|1|450|540')));
      expect(ids.where((i) => i.endsWith('|ZZT101-A|1|450|540')), hasLength(1));
      expect(ids, hasLength(_blocks.length - 1 + 2));
    });

    test('un lote inválido no deja cambios a medias (atómico)', () async {
      final before = (await _rows(a)).map(_identity).toList()..sort();
      // Saltamos la validación Dart para probar la de la base.
      await expectLater(
        a.rpc(kApplyConfirmedImportRpc, params: {
          'p_valid_from': '2099-02-02',
          'p_valid_until': '2099-06-27',
          'p_subjects': [
            {'code': 'ZZT303', 'grp': 'A', 'name': 'Nueva', 'instructor': null},
          ],
          'p_blocks': [
            {'code': 'ZZT303', 'grp': 'A', 'weekday': 9, 'start_minute': 0, 'end_minute': 60, 'room': null},
          ],
        },),
        throwsA(isA<PostgrestException>()),
      );
      final after = (await _rows(a)).map(_identity).toList()..sort();
      expect(after, before);
      final created = await a.from('subjects').select('id').eq('course_code', 'ZZT303');
      expect(created, isEmpty);
    });

    test('RLS: B no ve, modifica ni borra datos de A', () async {
      final aRows = await _rows(a);
      expect(aRows, isNotEmpty);
      final aIds = aRows.map((r) => r['id'] as String).toList();

      expect(await _rows(b), isEmpty);
      expect(await repoB.listForWeek(_week), isEmpty);
      expect(await b.from('schedule_blocks').select('id').inFilter('id', aIds), isEmpty);
      expect(await b.from('subjects').select('id').like('course_code', 'ZZT%'), isEmpty);

      final updated = await b
          .from('schedule_blocks')
          .update({'room': 'hackeado'})
          .inFilter('id', aIds)
          .select('id');
      expect(updated, isEmpty);
      final deleted = await b.from('schedule_blocks').delete().inFilter('id', aIds).select('id');
      expect(deleted, isEmpty);
      expect((await _rows(a)).length, aRows.length);

      // B no puede insertar filas a nombre de A.
      await expectLater(
        b.from('schedule_blocks').insert({
          'user_id': a.auth.currentUser!.id,
          'weekday': 1,
          'start_minute': 0,
          'end_minute': 60,
          'valid_from': '2099-02-02',
          'valid_until': '2099-06-27',
        }),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('RLS: la importación de B no toca los datos de A', () async {
      final before = (await _rows(a)).map(_identity).toList()..sort();
      await repoB.applyConfirmedImport(
        validFrom: _from,
        validUntil: _until,
        subjects: _subjects,
        blocks: _blocks.take(1).toList(),
      );
      expect((await _rows(b)).map(_identity), ['pdf_upsa|ZZT101-A|1|450|540']);
      final after = (await _rows(a)).map(_identity).toList()..sort();
      expect(after, before);
    });
  });
}
