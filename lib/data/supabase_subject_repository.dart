import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/models/subject.dart';
import '../domain/repositories/subject_repository.dart';

class SupabaseSubjectRepository implements SubjectRepository {
  final SupabaseClient _client;
  SupabaseSubjectRepository(this._client);

  String get _userId {
    final session = _client.auth.currentSession;
    if (session == null || session.isExpired) throw const SubjectAccessDenied();
    return session.user.id;
  }

  Subject _fromRow(Map<String, dynamic> row) => Subject(
        id: row['id'] as String,
        userId: row['user_id'] as String,
        courseCode: row['course_code'] as String,
        groupCode: row['group_code'] as String,
        name: row['name'] as String,
        instructor: row['instructor'] as String?,
      );

  Never _throwSafe(Object error) {
    if (error is PostgrestException) {
      if (error.code == '23505') throw const SubjectConflict();
      if (error.code == '23503') throw const SubjectInUse();
      if (error.code == '42501' ||
          error.code == 'PGRST301' ||
          error.code == '401' ||
          error.code == '403') {
        throw const SubjectAccessDenied();
      }
    }
    throw const SubjectFailure();
  }

  @override
  Future<List<Subject>> getSubjects() async {
    final userId = _userId;
    try {
      final rows = await _client
          .from('subjects')
          .select()
          .eq('user_id', userId)
          .order('name');
      return rows.map((row) => _fromRow(row)).toList();
    } catch (error) {
      _throwSafe(error);
    }
  }

  @override
  Future<Subject> createSubject(Subject subject) async {
    final userId = _userId;
    try {
      final row = await _client
          .from('subjects')
          .insert({
            'user_id': userId,
            'course_code': subject.courseCode.trim(),
            'group_code': subject.groupCode.trim(),
            'name': subject.name.trim(),
            'instructor': subject.instructor,
          })
          .select()
          .single();
      return _fromRow(row);
    } catch (error) {
      _throwSafe(error);
    }
  }

  @override
  Future<Subject> updateSubject(Subject subject) async {
    final userId = _userId;
    try {
      final rows = await _client
          .from('subjects')
          .update({
            'course_code': subject.courseCode.trim(),
            'group_code': subject.groupCode.trim(),
            'name': subject.name.trim(),
            'instructor': subject.instructor,
          })
          .eq('id', subject.id)
          .eq('user_id', userId)
          .select();
      if (rows.isEmpty) throw const SubjectAccessDenied();
      return _fromRow(rows.single);
    } on SubjectAccessDenied {
      rethrow;
    } catch (error) {
      _throwSafe(error);
    }
  }

  @override
  Future<void> deleteSubject(String id) async {
    final userId = _userId;
    try {
      final rows = await _client
          .from('subjects')
          .delete()
          .eq('id', id)
          .eq('user_id', userId)
          .select('id');
      if (rows.isEmpty) throw const SubjectAccessDenied();
    } on SubjectAccessDenied {
      rethrow;
    } catch (error) {
      _throwSafe(error);
    }
  }
}
