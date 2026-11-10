import 'package:supabase_flutter/supabase_flutter.dart';
import '../features/schedule/upsa_pdf_parser.dart';

class SupabaseScheduleRepository {
  final SupabaseClient _client;

  SupabaseScheduleRepository(this._client);

  /// Guarda las materias y bloques extraídos del PDF en Supabase
  Future<void> saveScheduleResult(UpsaScheduleResult result) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw Exception('Usuario no autenticado.');
    }

    // 1. Guardar o actualizar materias
    final Map<String, String> subjectIdMap = {};

    for (final s in result.subjects) {
      final key = '${s.courseCode}-${s.groupCode}';

      final data = await _client
          .from('subjects')
          .upsert(
            {
              'user_id': user.id,
              'course_code': s.courseCode,
              'group_code': s.groupCode,
              'name': s.name,
            },
            onConflict: 'user_id,course_code,group_code',
          )
          .select('id')
          .single();

      subjectIdMap[key] = data['id'] as String;
    }

    // 2. Limpiar bloques previos de PDF para no duplicar
    await _client
        .from('schedule_blocks')
        .delete()
        .eq('user_id', user.id)
        .eq('source', 'pdf_upsa');

    // 3. Rango de vigencia semestral
    final now = DateTime.now();
    final validFrom = now.toIso8601String().split('T').first;
    final validUntil = DateTime(now.year, now.month + 6, now.day)
        .toIso8601String()
        .split('T')
        .first;

    // 4. Insertar bloques horarios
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
