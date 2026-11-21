import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/models.dart';
import '../domain/schedule_import.dart';
import '../features/schedule/upsa_pdf_parser.dart';

/// Nombre de la RPC definida en
/// `supabase/migrations/202611170001_apply_confirmed_import.sql`.
const kApplyConfirmedImportRpc = 'apply_confirmed_import';

/// Hay dos FK de schedule_blocks a subjects; se desambigua el embed.
const _subjectEmbed =
    'subjects!schedule_blocks_subject_id_fkey(course_code, group_code, name)';

String formatSqlDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Parámetros de la RPC para un lote ya normalizado. Puro: se prueba sin red.
Map<String, dynamic> buildApplyImportParams(ConfirmedImport batch) => {
  'p_valid_from': formatSqlDate(batch.validFrom),
  'p_valid_until': formatSqlDate(batch.validUntil),
  'p_subjects': [
    for (final s in batch.subjects)
      {
        'code': s.code,
        'grp': s.group,
        'name': s.name,
        'instructor': s.instructor,
      },
  ],
  'p_blocks': [
    for (final b in batch.blocks)
      {
        'code': b.code,
        'grp': b.group,
        'weekday': b.weekday,
        'start_minute': b.startMinute,
        'end_minute': b.endMinute,
        'room': b.room,
      },
  ],
};

/// Fila de `schedule_blocks` (con embed de subjects) → [ScheduleBlock].
/// Los bloques manuales sin materia quedan con `subjectCode` vacío.
ScheduleBlock scheduleBlockFromRow(Map<String, dynamic> row) {
  final subject = row['subjects'] as Map<String, dynamic>?;
  return ScheduleBlock(
    id: row['id'] as String,
    subjectCode: (subject?['course_code'] as String?) ?? '',
    subjectName: subject?['name'] as String?,
    groupCode: subject?['group_code'] as String?,
    room: row['room'] as String?,
    weekday: (row['weekday'] as num).toInt(),
    startMinute: (row['start_minute'] as num).toInt(),
    endMinute: (row['end_minute'] as num).toInt(),
    validFrom: DateTime.parse(row['valid_from'] as String),
    validUntil: DateTime.parse(row['valid_until'] as String),
  );
}

class SupabaseScheduleRepository implements ScheduleRepository {
  final SupabaseClient _client;

  SupabaseScheduleRepository(this._client);

  String _requireUserId() {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Usuario no autenticado.');
    return user.id;
  }

  /// HU-04 · Una sola llamada RPC = una sola transacción en Postgres.
  @override
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  }) async {
    final normalized = normalizeConfirmedImport(
      validFrom: validFrom,
      validUntil: validUntil,
      subjects: subjects,
      blocks: blocks,
    );
    _requireUserId();
    await _client.rpc(
      kApplyConfirmedImportRpc,
      params: buildApplyImportParams(normalized),
    );
  }

  @override
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate) async {
    final userId = _requireUserId();
    final (monday, sunday) = isoWeekBounds(referenceDate);
    final rows = await _client
        .from('schedule_blocks')
        .select(
          'id, weekday, start_minute, end_minute, valid_from, valid_until, room, '
          '$_subjectEmbed',
        )
        .eq('user_id', userId) // RLS es la autoridad; esto solo acota.
        .lte('valid_from', formatSqlDate(sunday))
        .gte('valid_until', formatSqlDate(monday))
        .order('weekday')
        .order('start_minute');
    return [for (final r in rows) scheduleBlockFromRow(r)];
  }

  /// LEGADO (pre HU-04), lo usa `schedule_screen.dart`.
  /// TODO(HU-04, líder): migrar la pantalla a [applyConfirmedImport] pidiendo
  /// la vigencia al estudiante. Este método NO es transaccional, borra todos
  /// los bloques PDF previos e infiere la vigencia (hoy + 6 meses), lo que
  /// contradice `docs/02_DATA_CONTRACTS.md`. Eliminarlo tras la migración.
  Future<void> saveScheduleResult(UpsaScheduleResult result) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw Exception('Usuario no autenticado.');
    }

    final Map<String, String> subjectIdMap = {};

    for (final s in result.subjects) {
      final key = '${s.courseCode}-${s.groupCode}';

      final data = await _client
          .from('subjects')
          .upsert({
            'user_id': user.id,
            'course_code': s.courseCode,
            'group_code': s.groupCode,
            'name': s.name,
          }, onConflict: 'user_id,course_code,group_code',)
          .select('id')
          .single();

      subjectIdMap[key] = data['id'] as String;
    }

    await _client
        .from('schedule_blocks')
        .delete()
        .eq('user_id', user.id)
        .eq('source', 'pdf_upsa');

    final now = DateTime.now();
    final validFrom = now.toIso8601String().split('T').first;
    final validUntil = DateTime(
      now.year,
      now.month + 6,
      now.day,
    ).toIso8601String().split('T').first;

    final blocksToInsert = result.blocks.map((b) {
      final key = '${b.courseCode}-${b.groupCode}';
      final subjectId = subjectIdMap[key];

      return {
        'user_id': user.id,
        'subject_id': subjectId,
        'weekday': b.weekday,
        'start_minute': b.startMinute,
        'end_minute': b.endMinute,
        'room': b.room,
        'source': 'pdf_upsa',
        'valid_from': validFrom,
        'valid_until': validUntil,
      };
    }).toList();

    if (blocksToInsert.isNotEmpty) {
      await _client.from('schedule_blocks').insert(blocksToInsert);
    }
  }

  /// Obtiene la lista de materias del usuario
  Future<List<dynamic>> getSubjects() async {
    final user = _client.auth.currentUser;
    if (user == null) return [];

    final response = await _client
        .from('subjects')
        .select()
        .eq('user_id', user.id)
        .order('name');
    return response as List<dynamic>;
  }

  /// Obtiene los bloques de horario del usuario desambiguando la relación foránea
  Future<List<dynamic>> getScheduleBlocks() async {
    final user = _client.auth.currentUser;
    if (user == null) return [];

    final response = await _client
        .from('schedule_blocks')
        .select(
          '*, subjects!schedule_blocks_subject_id_fkey(name, course_code, group_code)',
        )
        .eq('user_id', user.id)
        .order('weekday')
        .order('start_minute');
    return response as List<dynamic>;
  }
}
