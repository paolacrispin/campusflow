import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/repositories/personal_block_repository.dart';

const _table = 'personal_blocks';
const _columns =
    'id, title, weekday, start_minute, end_minute, valid_from, valid_until';

String _sqlDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Columnas editables de un bloqueo. Puro: se prueba sin red.
/// `user_id` lo fija el repositorio, nunca el llamador.
Map<String, dynamic> personalBlockToRow(PersonalBlock block) => {
      'title': block.title,
      'weekday': block.weekday,
      'start_minute': block.startMinute,
      'end_minute': block.endMinute,
      'valid_from': _sqlDate(block.validFrom),
      'valid_until': _sqlDate(block.validUntil),
    };

/// Fila de `personal_blocks` → [PersonalBlock]. Puro: se prueba sin red.
PersonalBlock personalBlockFromRow(Map<String, dynamic> row) => PersonalBlock(
      id: row['id'] as String,
      title: row['title'] as String,
      weekday: (row['weekday'] as num).toInt(),
      startMinute: (row['start_minute'] as num).toInt(),
      endMinute: (row['end_minute'] as num).toInt(),
      validFrom: DateTime.parse(row['valid_from'] as String),
      validUntil: DateTime.parse(row['valid_until'] as String),
    );

/// Adaptador Supabase de [PersonalBlockRepository]. RLS (`personal_blocks_own`)
/// es la autoridad de acceso; los filtros por `user_id` solo acotan.
class SupabasePersonalBlockRepository implements PersonalBlockRepository {
  final SupabaseClient _client;
  SupabasePersonalBlockRepository(this._client);

  String get _userId {
    final session = _client.auth.currentSession;
    if (session == null || session.isExpired) {
      throw const PersonalBlockAccessDenied();
    }
    return session.user.id;
  }

  Never _throwSafe(Object error) {
    if (error is PersonalBlockAccessDenied || error is InvalidPersonalBlock) {
      throw error;
    }
    if (error is PostgrestException) {
      switch (error.code) {
        case '23514': // CHECK de la tabla.
        case '23502': // NOT NULL.
          throw const InvalidPersonalBlock(
            PersonalBlockIssue.rejectedByDatabase,
          );
        case '22P02': // id con formato inválido: no existe.
        case '42501':
        case 'PGRST301':
        case '401':
        case '403':
          throw const PersonalBlockAccessDenied();
      }
    }
    throw const PersonalBlockFailure();
  }

  @override
  Future<List<PersonalBlock>> getPersonalBlocks() async {
    final userId = _userId;
    try {
      final rows = await _client
          .from(_table)
          .select(_columns)
          .eq('user_id', userId)
          .order('weekday', ascending: true)
          .order('start_minute', ascending: true);
      return [for (final r in rows) personalBlockFromRow(r)];
    } catch (error) {
      _throwSafe(error);
    }
  }

  @override
  Future<PersonalBlock> createPersonalBlock(PersonalBlock block) async {
    final userId = _userId;
    try {
      final row = await _client
          .from(_table)
          .insert({...personalBlockToRow(block), 'user_id': userId})
          .select(_columns)
          .single();
      return personalBlockFromRow(row);
    } catch (error) {
      _throwSafe(error);
    }
  }

  @override
  Future<PersonalBlock> updatePersonalBlock(PersonalBlock block) async {
    final userId = _userId;
    if (block.id.isEmpty) throw const PersonalBlockAccessDenied();
    try {
      final rows = await _client
          .from(_table)
          .update(personalBlockToRow(block))
          .eq('id', block.id)
          .eq('user_id', userId)
          .select(_columns);
      if (rows.isEmpty) throw const PersonalBlockAccessDenied();
      return personalBlockFromRow(rows.single);
    } catch (error) {
      _throwSafe(error);
    }
  }

  @override
  Future<void> deletePersonalBlock(String id) async {
    final userId = _userId;
    if (id.trim().isEmpty) throw const PersonalBlockAccessDenied();
    try {
      final rows = await _client
          .from(_table)
          .delete()
          .eq('id', id)
          .eq('user_id', userId)
          .select('id');
      if (rows.isEmpty) throw const PersonalBlockAccessDenied();
    } catch (error) {
      _throwSafe(error);
    }
  }
}
