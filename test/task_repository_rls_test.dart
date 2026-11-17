import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../lib/data/supabase_task_repository.dart';
import '../lib/domain/models/task_item.dart';
import 'support/supabase_test_env.dart';

class InMemoryStorage extends GotrueAsyncStorage {
  final Map<String, String> _storage = {};

  @override
  Future<String?> getItem({required String key}) async => _storage[key];

  @override
  Future<void> setItem({required String key, required String value}) async {
    _storage[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _storage.remove(key);
  }
}

void main() {
  test('CRUD de Tareas y verificación de aislamiento RLS con dos usuarios', () async {
    final url = SupabaseTestEnv.url;
    final key = SupabaseTestEnv.publishableKey;

    final clientA = SupabaseClient(
      url,
      key,
      authOptions: AuthClientOptions(
        pkceAsyncStorage: InMemoryStorage(),
      ),
    );

    final clientB = SupabaseClient(
      url,
      key,
      authOptions: AuthClientOptions(
        pkceAsyncStorage: InMemoryStorage(),
      ),
    );

    // Cuentas de prueba desde variables de entorno (nunca en el código).
    final emailUserA = SupabaseTestEnv.emailA;
    final passUserA = SupabaseTestEnv.passwordA;

    final emailUserB = SupabaseTestEnv.emailB;
    final passUserB = SupabaseTestEnv.passwordB;

    // 1. Iniciar sesión con Usuario A
    final authA = await clientA.auth.signInWithPassword(
      email: emailUserA,
      password: passUserA,
    );
    final userA = authA.user;
    expect(userA, isNotNull);

    // 2. Iniciar sesión con Usuario B
    final authB = await clientB.auth.signInWithPassword(
      email: emailUserB,
      password: passUserB,
    );
    final userB = authB.user;
    expect(userB, isNotNull);
    expect(userA!.id, isNot(equals(userB!.id)));

    final repoA = SupabaseTaskRepository(clientA);
    final repoB = SupabaseTaskRepository(clientB);

    // 3. Usuario A crea una tarea
    final newTask = TaskItem(
      id: '',
      userId: userA.id,
      title: 'Práctica de Programación Aplicada - Sistemas Operativos',
      priority: 3,
      estimatedMinutes: 120,
      remainingMinutes: 120,
      dueAt: DateTime.now().add(const Duration(days: 3)),
    );

    final createdTask = await repoA.createTask(newTask);
    expect(createdTask.id, isNotEmpty);
    expect(createdTask.userId, equals(userA.id));

    // 4. Usuario A puede listar su tarea
    final tasksUserA = await repoA.getTasks();
    expect(tasksUserA.any((t) => t.id == createdTask.id), isTrue);

    // 5. Aislamiento RLS: Usuario B NO debe ver la tarea de Usuario A
    final tasksUserB = await repoB.getTasks();
    expect(tasksUserB.any((t) => t.id == createdTask.id), isFalse);

    // 6. Actualizar tarea (completada)
    await repoA.toggleTaskCompleted(createdTask.id, true);
    final tasksAfterUpdate = await repoA.getTasks();
    final updatedTask = tasksAfterUpdate.firstWhere((t) => t.id == createdTask.id);
    expect(updatedTask.isCompleted, isTrue);
    expect(updatedTask.status, 'done');

    // 7. Eliminar tarea de prueba
    await repoA.deleteTask(createdTask.id);
    final tasksAfterDelete = await repoA.getTasks();
    expect(tasksAfterDelete.any((t) => t.id == createdTask.id), isFalse);
  }, skip: SupabaseTestEnv.skipUnless([
    ...SupabaseTestEnv.base,
    ...SupabaseTestEnv.userA,
    ...SupabaseTestEnv.userB,
  ]),);
}