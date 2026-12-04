## HU-11 · Sesiones y descuento atómico

El contrato de Dart está en revisión. #27 usará el fake con las políticas propuestas; acordemos la firma y estas políticas antes de implementar el adaptador. La sesión registra estudio realizado y el servidor confirma el saldo en la misma transacción.

```dart
Future<StudySessionReceipt> recordSession(RecordStudySession request);
Future<List<StudySession>> listSessions(String taskId);
```

`RecordStudySession` contiene `operationId`, `taskId`, `startedAt`, `endedAt` y `minutesWorked`. Normalizar a UTC, exigir minutos positivos y fin posterior al inicio. `StudySession` devuelve su ID persistido y los datos registrados; `StudySessionReceipt` incluye además `remainingMinutes` confirmado en la escritura. El historial es de la tarea propia, ordenado por inicio descendente e ID ascendente. Una tarea completada puede consultarse. Las escrituras nuevas sobre tareas completadas fallan con `taskCompleted`; tarea ajena o inexistente da `notFound`. Mapear también entrada inválida, sesión ausente, conflicto, saldo insuficiente y persistencia a `InteractionFailure`.

**Políticas propuestas para aprobación.** Rechazar minutos que superen el saldo, mantener el estado al llegar a cero y admitir estudio sin aceptación ni vínculo con una recomendación. Evaluar un vínculo explícito si el piloto requiere atribución; ello puede cambiar la firma. Misma clave y carga recuperan el recibo original tras una respuesta perdida, sin descontar otra vez. Misma clave y otra carga da `operationConflict`. Dos sesiones nuevas se ordenan por tarea y se validan con el saldo vigente.

**SQL propuesto.** Añadir clave de operación con unicidad `(user_id, operation_id)` y saldo posterior a `study_sessions`. Exigir un fin estricto para registros nuevos y auditar filas previas con fin ausente o igual al inicio. Indexar `(user_id, task_id, started_at DESC, id)`. En una RPC, autenticar, serializar por usuario y operación y consultar el recibo existente. Para una operación nueva, bloquear la tarea propia, validar estado y saldo, guardar sesión y actualizar `remaining_minutes` en la misma transacción. Conservar `estimated_minutes`. Coordinar con la líder las ediciones de Tareas que envían un saldo anterior y el borrado de tareas con referencias.

**RLS.** Reusar FK de tarea y usuario, y RLS para lecturas propias. Revisar la retirada del DML directo de sesiones y conceder ejecución de la RPC únicamente a autenticados. El servidor deriva el usuario de la sesión. El cliente usa el rol autenticado normal.

**Aceptación.** Probar intervalos y minutos inválidos, tareas inexistentes, ajenas o completadas, saldo insuficiente y cero, histórico y orden, rollback ante fallo parcial, respuesta perdida, cargas incompatibles y concurrencia en conexiones independientes. Probar operaciones paralelas con saldo suficiente e insuficiente y denegación de acceso anónimo o cruzado entre dos usuarios. Verificar la carrera con una edición o cierre de Tareas. Reportar la evidencia del PR de #12 para integración con #27.
