import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/models/task_item.dart';
import '../domain/repositories/task_repository.dart';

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
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('Usuario no autenticado.');

    final payload = task.toMap();
    payload['user_id'] = user.id;

    final response = await _client
        .from('tasks')
        .insert(payload)
        .select()
        .single();

    return TaskItem.fromMap(response);
  }

  @override
  Future<TaskItem> updateTask(TaskItem task) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('Usuario no autenticado.');

    final payload = task.toMap();
    payload.remove('id');
    payload['user_id'] = user.id;
    payload['updated_at'] = DateTime.now().toIso8601String();

    final response = await _client
        .from('tasks')
        .update(payload)
        .eq('id', task.id)
        .eq('user_id', user.id)
        .select()
        .single();

    return TaskItem.fromMap(response);
  }

  @override
  Future<void> toggleTaskCompleted(String taskId, bool isCompleted) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('Usuario no autenticado.');

    await _client
        .from('tasks')
        .update({
          'status': isCompleted ? 'done' : 'pending',
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', taskId)
        .eq('user_id', user.id);
  }

  @override
  Future<void> deleteTask(String taskId) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('Usuario no autenticado.');

    await _client
        .from('tasks')
        .delete()
        .eq('id', taskId)
        .eq('user_id', user.id);
  }
}