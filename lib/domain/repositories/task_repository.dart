import '../models/task_item.dart';

abstract class TaskRepository {
  Future<List<TaskItem>> getTasks();
  Future<TaskItem> createTask(TaskItem task);
  Future<TaskItem> updateTask(TaskItem task);
  Future<void> toggleTaskCompleted(String taskId, bool isCompleted);
  Future<void> deleteTask(String taskId);
}