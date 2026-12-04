## HU-11 · Sesiones y descuento atómico

La líder ratificó las reglas funcionales. #27 puede usar el contrato Dart y el fake. El esquema, los permisos y el adaptador Supabase quedan para un PR posterior. La líder aprobó la protección del saldo y la eliminación lógica.

```dart
Future<StudySessionReceipt> recordSession(RecordStudySession request);
Future<List<StudySession>> listSessions(String taskId);
```

`RecordStudySession` contiene `operationId`, `taskId`, `startedAt`, `endedAt`, `minutesWorked` y `recommendationDecisionId: String?`. Normalizar a UTC, exigir minutos positivos y fin posterior al inicio. `StudySession` devuelve su ID persistido, los datos registrados y el mismo ID opcional. `StudySessionReceipt` incluye `remainingMinutes` confirmado en la escritura. El historial propio, incluso de tareas completadas, se ordena por inicio descendente e ID ascendente.

**Vínculo aprobado.** Con ID nulo se registra una sesión independiente. Con ID, una escritura nueva exige una decisión propia de la misma tarea y en estado `accepted`. Los IDs inexistentes, ajenos o de otra tarea devuelven el mismo `notFound`. Para una decisión rechazada de la misma tarea propia, devolver `ineligibleDecision`. Una decisión admite varias sesiones y los minutos reales pueden diferir de los sugeridos. Si después cambia la decisión, las sesiones conservan su vínculo. Para la métrica del piloto se cuenta una decisión con una o más sesiones una sola vez.

**Saldo e idempotencia aprobados.** Rechazar tareas inexistentes, ajenas o completadas, y minutos que excedan el saldo vigente. Con saldo cero, conservar `pending` hasta la confirmación manual. Conservar `estimated_minutes`. Misma clave y carga recuperan el recibo original antes de revalidar saldo, estado o aceptación. Un cambio de carga, incluido pasar de un ID a otro o cambiar entre ID y `null`, devuelve `operationConflict`. Varias operaciones sobre una tarea se serializan y se validan contra el saldo vigente. Mapear los errores a `InteractionFailure` sin exponer datos de terceros.

**SQL propuesto.** Agregar `recommendation_decision_id uuid` nullable y una FK `(recommendation_decision_id, task_id, user_id)` a la clave única `recommendation_feedback(id, task_id, user_id)` de #26. Mantener la FK obligatoria a Tareas con usuario. Añadir clave de operación única por usuario, saldo posterior e índice de historial. En una RPC, obtener el usuario de `auth.uid()`, serializar por usuario y operación y buscar el recibo. Para una operación nueva, bloquear primero la tarea propia y luego la decisión, con un bloqueo que impida modificar el estado mientras se valida. Guardar sesión, descontar y devolver recibo en una transacción. Incrementar la revisión de servidor de la tarea al confirmar un avance nuevo. Un reintento que solo devuelve el recibo conserva la revisión.

**Requisitos previos a la integración real.** La compañera entrega la infraestructura de Tareas en un PR técnico separado. Debe incluir parches parciales con ajuste de minutos explícito, conflictos por revisión obsoleta, cambio de estado, eliminación lógica y lecturas activas. La líder adapta el cliente y mantiene la confirmación de HU-05. Antes de conectar #27, integrar estos cambios y la persistencia de #26 y #12. Probar el cambio coordinado de permisos y adaptadores.

**Eliminación lógica aprobada.** Ocultar tareas eliminadas y su historial en las consultas operativas, conservando sesiones, decisiones, valoraciones y recibos. Rechazar una sesión nueva si la tarea está eliminada. La misma solicitud confirmada sigue devolviendo su recibo histórico y una carga distinta produce conflicto. El plazo de retención y la purga definitiva quedan pendientes.

**RLS.** Mantener lecturas propias y la FK compuesta. Retirar el DML directo que permita insertar sesiones o modificar saldos sin pasar por las operaciones controladas. Conceder ejecución de la RPC únicamente a autenticados. El cliente no suministra el dueño ni usa permisos privilegiados.

**Aceptación.** Probar sesiones independientes y vinculadas, varios registros por decisión, minutos reales distintos de los sugeridos, decisión rechazada, ajena, inexistente y de otra tarea. Probar cambio posterior de decisión, rollback ante fallo parcial, saldo cero con estado pendiente, carrera entre decisión y sesión, sesiones simultáneas, respuesta perdida, reintentos idénticos y cambio del vínculo con una clave usada. Verificar con conexiones independientes las carreras con ajuste de saldo, cierre y eliminación, más aislamiento de dos usuarios, ausencia de sesión y denegación de escrituras directas. Verificar que una tarea eliminada ya no aparece en consultas, rechaza una sesión nueva y conserva los recibos previos sin otro descuento. Reportar evidencia en el PR de #12 para integrar con #27.
