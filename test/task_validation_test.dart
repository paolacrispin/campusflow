import 'package:flutter_test/flutter_test.dart';
import '../lib/domain/models/task_item.dart';

void main() {
  group('TaskItem - Validaciones de Dominio', () {
    final validDueAt = DateTime.now().add(const Duration(days: 2));

    test('Creación exitosa con parámetros válidos', () {
      final task = TaskItem(
        id: 'task-1',
        userId: 'user-1',
        title: 'Estudiar para Sistemas Operativos',
        priority: 2,
        estimatedMinutes: 90,
        remainingMinutes: 90,
        dueAt: validDueAt,
      );

      expect(task.title, 'Estudiar para Sistemas Operativos');
      expect(task.priority, 2);
      expect(task.estimatedMinutes, 90);
      expect(task.remainingMinutes, 90);
      expect(task.isCompleted, false);
      expect(task.status, 'pending');
    });

    test('Rechaza título vacío', () {
      expect(
        () => TaskItem(
          id: 'task-1',
          userId: 'user-1',
          title: '   ',
          priority: 2,
          estimatedMinutes: 60,
          remainingMinutes: 60,
          dueAt: validDueAt,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('Rechaza prioridad fuera de rango (menor a 1 o mayor a 3)', () {
      expect(
        () => TaskItem(
          id: 'task-1',
          userId: 'user-1',
          title: 'Tarea Inválida',
          priority: 0,
          estimatedMinutes: 60,
          remainingMinutes: 60,
          dueAt: validDueAt,
        ),
        throwsA(isA<ArgumentError>()),
      );

      expect(
        () => TaskItem(
          id: 'task-1',
          userId: 'user-1',
          title: 'Tarea Inválida',
          priority: 4,
          estimatedMinutes: 60,
          remainingMinutes: 60,
          dueAt: validDueAt,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('Rechaza minutos restantes negativos', () {
      expect(
        () => TaskItem(
          id: 'task-1',
          userId: 'user-1',
          title: 'Tarea Inválida',
          priority: 1,
          estimatedMinutes: 60,
          remainingMinutes: -15,
          dueAt: validDueAt,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('Rechaza minutos estimados menores o iguales a 0', () {
      expect(
        () => TaskItem(
          id: 'task-1',
          userId: 'user-1',
          title: 'Tarea Inválida',
          priority: 1,
          estimatedMinutes: 0,
          remainingMinutes: 0,
          dueAt: validDueAt,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}