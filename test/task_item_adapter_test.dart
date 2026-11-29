import 'package:flutter_test/flutter_test.dart';

import '../lib/domain/models/task_item.dart' as stored;
import '../lib/domain/task_item_adapter.dart';

/// HU-09 / #10 · Mapeo explícito de la tarea persistida al modelo del motor.
stored.TaskItem _stored({
  String status = 'pending',
  DateTime? dueAt,
  bool divisible = false,
}) =>
    stored.TaskItem(
      id: 'task-1',
      userId: 'user-1',
      subjectId: 'subject-1',
      title: 'Informe sintético',
      dueAt: dueAt ?? DateTime.utc(2030, 3, 5, 14, 30),
      priority: 3,
      estimatedMinutes: 120,
      remainingMinutes: 45,
      divisible: divisible,
      status: status,
      createdAt: DateTime.utc(2030, 3, 1),
      updatedAt: DateTime.utc(2030, 3, 2),
    );

void main() {
  test('copia id, título, fecha, minutos pendientes, prioridad y divisible',
      () {
    final task = toEngineTask(_stored());
    expect(task.id, 'task-1');
    expect(task.title, 'Informe sintético');
    expect(task.dueAt, DateTime.utc(2030, 3, 5, 14, 30));
    expect(task.remainingMinutes, 45); // No los estimados (120).
    expect(task.priority, 3);
    expect(task.divisible, isFalse);
    expect(toEngineTask(_stored(divisible: true)).divisible, isTrue);
  });

  test('status done → completed; pending → no completada', () {
    expect(toEngineTask(_stored(status: 'done')).completed, isTrue);
    expect(toEngineTask(_stored()).completed, isFalse);
  });

  test('conserva el instante de la fecha límite, local o UTC', () {
    final local = DateTime(2030, 3, 5, 10);
    final mapped = toEngineTask(_stored(dueAt: local.toUtc())).dueAt;
    expect(mapped.isAtSameMomentAs(local), isTrue);
  });

  test('respeta los mismos límites que el modelo persistido', () {
    // Prioridad y minutos válidos en el persistido son válidos en el motor.
    for (final priority in [1, 2, 3]) {
      final task = stored.TaskItem(
        id: 't$priority',
        userId: 'u',
        title: 'T',
        dueAt: DateTime.utc(2030),
        priority: priority,
        estimatedMinutes: 1,
        remainingMinutes: 0,
      );
      expect(toEngineTask(task).priority, priority);
      expect(toEngineTask(task).remainingMinutes, 0);
    }
  });
}
