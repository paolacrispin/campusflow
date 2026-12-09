import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/models/task_failure.dart';
import '../domain/models/task_item.dart';
import '../domain/models/task_patch.dart';
import '../domain/repositories/task_repository.dart';

final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Valida el ID y la revisión antes de llamar al servidor.
void requireTaskRef(String taskId, int expectedRevision) {
  if (!_uuid.hasMatch(taskId.trim())) {
    throw const TaskFailure(TaskIssue.invalidId);
  }
  if (expectedRevision < 1) throw const TaskFailure(TaskIssue.invalidValue);
}

/// Traduce cualquier error a [TaskFailure] sin exponer detalles SQL.
/// Puro: se prueba sin red.
TaskFailure taskFailureFrom(Object error) {
  if (error is TaskFailure) return error;
  if (error is PostgrestException) {
    switch (error.code) {
      case 'CFA01':
      case 'PGRST301': // JWT vencido o inválido.
      case '42501': // Permiso denegado (p. ej. sin rol autenticado).
        return const TaskFailure(TaskIssue.unauthenticated);
      case 'CFA02':
      case '22P02': // Texto que no es UUID.
        return const TaskFailure(TaskIssue.invalidId);
      case 'CFA03':
        return const TaskFailure(TaskIssue.invalidMinutes);
      case 'CFA04':
        return const TaskFailure(TaskIssue.notFound);
      case 'CFA06':
        return const TaskFailure(TaskIssue.invalidValue);
      case 'CFA07':
        return const TaskFailure(TaskIssue.staleRevision);
      case 'CFA08':
        return const TaskFailure(TaskIssue.remainingAdjustmentRequired);
    }
  }
  if (error is AuthException) {
    return const TaskFailure(TaskIssue.unauthenticated);
  }
  // Red, respuesta incierta u otro fallo de almacenamiento.
  return const TaskFailure(TaskIssue.persistence);
}

class SupabaseTaskRepository implements TaskRepository {
  final SupabaseClient _client;

  SupabaseTaskRepository(this._client);

  @override
  Future<List<TaskItem>> getTasks() async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('Usuario no autenticado.');

    final response = await _client
        .from('tasks')
        .select()
        .eq('user_id', user.id)
        .order('due_at', ascending: true);

    return (response as List<dynamic>)
        .map((row) => TaskItem.fromMap(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<TaskItem> createTask(TaskItem task) async {
    _requireSession();
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const TaskFailure(TaskIssue.unauthenticated);

    // El corte de #59 concede INSERT solo para estas columnas de negocio.
    final payload = {
      'user_id': userId,
      'subject_id': task.subjectId,
      'title': task.title,
      'due_at': task.dueAt.toUtc().toIso8601String(),
      'priority': task.priority,
      'estimated_minutes': task.estimatedMinutes,
      'remaining_minutes': task.remainingMinutes,
      'divisible': task.divisible,
      'status': task.status,
    };
    try {
      final response =
          await _client.from('tasks').insert(payload).select().single();
      return TaskItem.fromMap(response);
    } on PostgrestException catch (error) {
      if (error.code == '23503')
        throw const TaskFailure(TaskIssue.invalidValue);
      if (error.code == '23514' || error.code == '22003') {
        throw const TaskFailure(TaskIssue.invalidMinutes);
      }
      throw taskFailureFrom(error);
    } catch (error) {
      throw taskFailureFrom(error);
    }
  }

  @override
  Future<TaskItem> updateTask(TaskItem task) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('Usuario no autenticado.');

    final payload = task.toMap();
    payload.remove('id');
    payload['user_id'] = user.id;
    payload['subject_id'] = task.subjectId;
    payload['due_at'] = task.dueAt.toUtc().toIso8601String();
    payload['updated_at'] = DateTime.now().toIso8601String();

    final rows = await _client
        .from('tasks')
        .update(payload)
        .eq('id', task.id)
        .eq('user_id', user.id)
        .select();
    if (rows.isEmpty) throw StateError('Task not found or unavailable');

    return TaskItem.fromMap(rows.single);
  }

  @override
  Future<void> toggleTaskCompleted(String taskId, bool isCompleted) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('Usuario no autenticado.');

    final updated = await _client
        .from('tasks')
        .update({
          'status': isCompleted ? 'done' : 'pending',
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', taskId)
        .eq('user_id', user.id)
        .select('id');
    if (updated.isEmpty) throw StateError('Task not found or unavailable');
  }

  @override
  Future<void> deleteTask(String taskId) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('Usuario no autenticado.');

    final deleted = await _client
        .from('tasks')
        .delete()
        .eq('id', taskId)
        .eq('user_id', user.id)
        .select('id');
    if (deleted.isEmpty) throw StateError('Task not found or unavailable');
  }

  // Operaciones con revisión (#59): solo por RPC, que deriva el usuario de la
  // sesión, bloquea la tarea y compara la revisión.

  void _requireSession() {
    final session = _client.auth.currentSession;
    if (session == null || session.isExpired) {
      throw const TaskFailure(TaskIssue.unauthenticated);
    }
  }

  Future<TaskItem> _rpcTask(String fn, Map<String, dynamic> params) async {
    try {
      final rows = await _client.rpc<List<dynamic>>(fn, params: params);
      if (rows.length != 1) {
        throw const TaskFailure(TaskIssue.persistence);
      }
      return TaskItem.fromMap(Map<String, dynamic>.from(rows.single as Map));
    } catch (error) {
      throw taskFailureFrom(error);
    }
  }

  @override
  Future<TaskItem> patchTask(
    String taskId,
    int expectedRevision,
    TaskPatch patch,
  ) async {
    _requireSession();
    requireTaskRef(taskId, expectedRevision);
    return _rpcTask('patch_task', {
      'p_task_id': taskId.trim(),
      'p_expected_revision': expectedRevision,
      'p_patch': patch.toJson(),
    });
  }

  @override
  Future<TaskItem> setTaskCompleted(
    String taskId,
    int expectedRevision,
    bool completed,
  ) async {
    _requireSession();
    requireTaskRef(taskId, expectedRevision);
    return _rpcTask('set_task_status', {
      'p_task_id': taskId.trim(),
      'p_expected_revision': expectedRevision,
      'p_status': completed ? 'done' : 'pending',
    });
  }

  @override
  Future<void> softDeleteTask(String taskId, int expectedRevision) async {
    _requireSession();
    requireTaskRef(taskId, expectedRevision);
    try {
      await _client.rpc<dynamic>(
        'soft_delete_task',
        params: {
          'p_task_id': taskId.trim(),
          'p_expected_revision': expectedRevision,
        },
      );
    } catch (error) {
      throw taskFailureFrom(error);
    }
  }
}
