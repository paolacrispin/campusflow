import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/repositories/manual_class_repository.dart';

/// Valor de `schedule_blocks.source` para clases registradas a mano.
const kManualSource = 'manual';

const _columns =
    'id, subject_id, weekday, start_minute, end_minute, valid_from, valid_until, room';

String _sqlDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Columnas editables de una clase manual. Puro: se prueba sin red.
/// `user_id` y `source` los fija el repositorio, nunca el llamador.
Map<String, dynamic> manualClassToRow(ManualClassBlock block) => {
      'subject_id': block.subjectId,
      'weekday': block.weekday,
      'start_minute': block.startMinute,
      'end_minute': block.endMinute,
      'valid_from': _sqlDate(block.validFrom),
      'valid_until': _sqlDate(block.validUntil),
      'room': block.room,
    };

/// Fila de `schedule_blocks` → [ManualClassBlock]. Puro: se prueba sin red.
ManualClassBlock manualClassFromRow(Map<String, dynamic> row) =>
    ManualClassBlock(
      id: row['id'] as String,
      subjectId: (row['subject_id'] as String?) ?? '',
      weekday: (row['weekday'] as num).toInt(),
      startMinute: (row['start_minute'] as num).toInt(),
      endMinute: (row['end_minute'] as num).toInt(),
      validFrom: DateTime.parse(row['valid_from'] as String),
      validUntil: DateTime.parse(row['valid_until'] as String),
      room: row['room'] as String?,
    );

/// Adaptador Supabase de [ManualClassRepository]. RLS (`schedule_blocks_own`)
/// es la autoridad de acceso; los filtros por `user_id` solo acotan.
/// Todas las operaciones filtran `source = 'manual'` para no tocar bloques
/// importados del PDF.
class SupabaseManualClassRepository implements ManualClassRepository {
  final SupabaseClient _client;
  SupabaseManualClassRepository(this._client);

  String get _userId {
    final session = _client.auth.currentSession;
    if (session == null || session.isExpired) {
      throw const ManualClassAccessDenied();
    }
    return session.user.id;
  }

  Never _throwSafe(Object error, {bool writesSubject = false}) {
    if (error is ManualClassAccessDenied ||
        error is ManualClassSubjectNotFound ||
        error is InvalidManualClass) {
      throw error;
    }
    if (error is PostgrestException) {
      switch (error.code) {
        case '23503': // FK (subject_id, user_id): materia ajena o inexistente.
          throw const ManualClassSubjectNotFound();
        case '23514': // CHECK de la tabla.
        case '23502': // NOT NULL.
          throw const InvalidManualClass(ManualClassIssue.rejectedByDatabase);
        case '22P02': // uuid mal formado.
          if (writesSubject) throw const ManualClassSubjectNotFound();
          throw const ManualClassAccessDenied();
        case '42501':
        case 'PGRST301':
        case '401':
        case '403':
          throw const ManualClassAccessDenied();
      }
    }
    throw const ManualClassFailure();
  }

  @override
  Future<List<ManualClassBlock>> getManualClasses() async {
    final userId = _userId;
    try {
      final rows = await _client
          .from('schedule_blocks')
          .select(_columns)
          .eq('user_id', userId)
          .eq('source', kManualSource)
          .order('weekday')
          .order('start_minute');
      return [for (final r in rows) manualClassFromRow(r)];
    } catch (error) {
      _throwSafe(error);
    }
  }

  @override
  Future<ManualClassBlock> createManualClass(ManualClassBlock block) async {
    final userId = _userId;
    try {
      final row = await _client
          .from('schedule_blocks')
          .insert({
            ...manualClassToRow(block),
            'user_id': userId,
            'source': kManualSource,
          })
          .select(_columns)
          .single();
      return manualClassFromRow(row);
    } catch (error) {
      _throwSafe(error, writesSubject: true);
    }
  }

  @override
  Future<ManualClassBlock> updateManualClass(ManualClassBlock block) async {
    final userId = _userId;
    if (block.id.isEmpty) throw const ManualClassAccessDenied();
    try {
      final rows = await _client
          .from('schedule_blocks')
          .update(manualClassToRow(block))
          .eq('id', block.id)
          .eq('user_id', userId)
          .eq('source', kManualSource)
          .select(_columns);
      if (rows.isEmpty) throw const ManualClassAccessDenied();
      return manualClassFromRow(rows.single);
    } catch (error) {
      _throwSafe(error, writesSubject: true);
    }
  }

  @override
  Future<void> deleteManualClass(String id) async {
    final userId = _userId;
    if (id.trim().isEmpty) throw const ManualClassAccessDenied();
    try {
      final rows = await _client
          .from('schedule_blocks')
          .delete()
          .eq('id', id)
          .eq('user_id', userId)
          .eq('source', kManualSource)
          .select('id');
      if (rows.isEmpty) throw const ManualClassAccessDenied();
    } catch (error) {
      _throwSafe(error);
    }
  }
}
