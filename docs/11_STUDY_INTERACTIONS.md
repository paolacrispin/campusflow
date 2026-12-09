# Interacciones de estudio · HU-10, HU-11 y HU-12

La líder aprobó los contratos de `8b7f2c7c6ac88b21cb803056aa95d934db968c74`, los parches parciales con revisión de servidor y la eliminación lógica para el MVP. Esta entrega fija los contratos Dart y el comportamiento esperado. Los adaptadores, las migraciones y la política de purga y retención quedan pendientes. HU-09 está integrada mediante el PR #57. Alcance P0 a partir de [#11](https://github.com/paolacrispin/campusflow/issues/11), [#26 y sus decisiones funcionales](https://github.com/paolacrispin/campusflow/issues/26#issuecomment-7263116038), [#12](https://github.com/paolacrispin/campusflow/issues/12), [#27](https://github.com/paolacrispin/campusflow/issues/27), [#13](https://github.com/paolacrispin/campusflow/issues/13) y [#28](https://github.com/paolacrispin/campusflow/issues/28).

## Arquitectura y datos

| Concepto | Datos y origen | Persistencia |
|---|---|---|
| `Recommendation` | Sugerencia del motor de HU-09 con tarea, hueco, duración sugerida y explicación. `TaskItemAdapter` conserva el ID de la tarea persistida. | Se calcula a demanda. |
| `RecommendationIdentity` | `taskId: String`, `suggestedStartAt: DateTime`, `suggestedMinutes: int`. El repositorio agrega el usuario autenticado a la identidad completa. | Columnas de identidad de `recommendation_feedback`. |
| `RecommendationDecision` | `id: String`, `identity: RecommendationIdentity`, `value: RecommendationDecisionValue` (`accepted`, `rejected`). | Fila de `recommendation_feedback`, con ID estable. |
| `StudySession` | `id: String`, `details: RecordStudySession` con `operationId: String`, `taskId: String`, `startedAt: DateTime`, `endedAt: DateTime`, `minutesWorked: int`, `recommendationDecisionId: String?`. `StudySession` expone el mismo ID opcional de `details`. | Fila de `study_sessions`, con FK de tarea y usuario y vínculo opcional a la decisión. |
| `RecommendationFeedback` | `decisionId: String`, `useful: bool?`. | Proyección de la misma fila que la decisión. |

```mermaid
erDiagram
    AUTH_USER ||--o{ TASK : posee
    AUTH_USER ||--o{ RECOMMENDATION_FEEDBACK : posee
    AUTH_USER ||--o{ STUDY_SESSION : posee
    TASK ||--o{ RECOMMENDATION_FEEDBACK : "tarea y usuario"
    TASK ||--o{ STUDY_SESSION : "tarea y usuario"
    RECOMMENDATION_FEEDBACK |o--o{ STUDY_SESSION : "decisión aceptada al registrar"
    RECOMMENDATION_FEEDBACK {
        uuid id PK "ID de decisión y referencia de valoración"
        uuid task_id FK
        timestamptz suggested_start_at
        int suggested_minutes
        text decision
        bool useful "nullable"
    }
    STUDY_SESSION {
        uuid id PK
        uuid task_id FK
        timestamptz started_at
        timestamptz ended_at
        int minutes_worked
        uuid recommendation_decision_id FK "nullable"
    }
```

`RecommendationService` y los motores conservan sus contratos. El controlador futuro extrae la clave con `RecommendationIdentity.fromRecommendation`: usa medianoche local del día del hueco más `slot.startMinute`, como el motor, y toma `suggestedMinutes` de la recomendación. Conserva la clave capturada al enviar y durante el reintento, ya que un recálculo puede producir otro inicio. El motor recibe fechas locales. Los modelos de interacción aceptan instantes UTC o locales equivalentes y los normalizan a UTC; el adaptador envía ISO 8601 con zona y la presentación convierte con `toLocal()`. Se mantiene el comportamiento del motor en cambios de hora local. El progreso usa los instantes reales de estudio, que pueden diferir de la sugerencia.

La líder implementa #11, #27 y #13 con las interfaces de `lib/domain/repositories` y el fake `InMemoryStudyInteractions` de `lib/data`. El controlador valida entradas, evita dobles envíos accidentales, conserva los parámetros de una operación hasta recuperar su resultado y descarta respuestas de una sesión de autenticación anterior. La compañera implementa #26, #12 y #28 en adaptadores Supabase, con validación de servidor, restricciones, autenticación y transacciones. Ambas acuerdan el SQL y prueban juntas la integración antes del cierre. Los DTO carecen de `userId`; cada adaptador real usa la sesión Supabase y el servidor obtiene el usuario mediante `auth.uid()`.

## Firmas Dart

```dart
abstract interface class RecommendationDecisionRepository {
  Future<RecommendationDecision> recordDecision(
    RecordRecommendationDecision request,
  );
  Future<RecommendationDecision?> findDecision(RecommendationIdentity identity);
}

abstract interface class StudySessionRepository {
  Future<StudySessionReceipt> recordSession(RecordStudySession request);
  Future<List<StudySession>> listSessions(String taskId);
}

abstract interface class RecommendationFeedbackRepository {
  Future<RecommendationFeedback> rateRecommendation(RateRecommendation request);
  Future<RecommendationFeedback> getFeedback(String decisionId);
}
```

Los IDs son opacos para los modelos Dart y deben contener al menos un carácter que no sea espacio. En Supabase los IDs de fila son UUID. Para claves de operación se propone usar UUID generados por el cliente y estables por intención. Los fakes admiten identificadores sintéticos. Un campo con formato inválido se traduce a un error tipado en el límite del adaptador. El dominio valida minutos positivos y fin estrictamente posterior al inicio. En P0 el intervalo y los minutos activos son campos independientes. Si se impone un límite basado en el intervalo, la líder debe acordar el redondeo y el tratamiento de pausas antes de añadir esa validación.

### HU-10 · Decidir

- `recordDecision(request)` recibe `RecordRecommendationDecision(operationId, identity, value)`. Con sesión válida y tarea propia, crea la fila con `useful = null` o actualiza únicamente `decision`; devuelve la decisión registrada y el ID persistido. La misma identidad conserva su ID aunque se cambie el valor. El backend verifica la tarea, aplica unicidad y persiste la decisión. Errores: `unauthenticated`, `notFound`, `invalidId`, `invalidMinutes`, `operationConflict`, `persistence`. La validación Dart del parámetro puede fallar antes de llamar.
- `findDecision(identity)` recibe la misma clave y devuelve la decisión actual o `null` cuando no hay fila visible. Requiere autenticación; errores de autenticación, validación de formato y persistencia. Es una lectura repetible.
- Aprobado en #26: decisiones `accepted` y `rejected`, UTC, reutilización de la tabla, ID estable, aislamiento y conservación de `useful`. Decidir conserva la tarea y jamás genera una sesión. El protocolo de reintentos conserva el estado más reciente cuando una solicitud antigua se reenvía después de un cambio de decisión.

### HU-11 · Registrar estudio

- `recordSession(request)` recibe `RecordStudySession(operationId, taskId, startedAt, endedAt, minutesWorked, recommendationDecisionId: …)`. El último campo es opcional. Con `null` la sesión es independiente. Con un ID, la primera escritura exige una decisión propia, aceptada y de la misma tarea. Una decisión inexistente, ajena o de otra tarea produce `notFound`. Solo una decisión rechazada de la misma tarea propia produce `ineligibleDecision`. Una recomendación puede vincular varias sesiones y sus minutos reales pueden diferir de los sugeridos.
- La tarea debe ser propia y estar pendiente al aplicar por primera vez. El backend valida minutos positivos, intervalo estricto y saldo vigente, y devuelve `StudySessionReceipt(session, remainingMinutes)` tras guardar y descontar en una transacción. Si los minutos exceden el saldo, devuelve `insufficientRemaining`. El estado sigue en `pending` al llegar a cero hasta que el estudiante confirme la finalización. El descuento nunca altera `estimatedMinutes`.
- `listSessions(taskId)` devuelve historial propio, incluso de una tarea completada, ordenado por inicio descendente e ID ascendente en caso de empate. Una tarea sin sesiones devuelve una lista vacía. La sesión conserva el ID de decisión aunque después cambie a `rejected`. La validación de aceptación ocurre solo al aplicar por primera vez. Un reintento idéntico devuelve el recibo original; cambiar el ID del vínculo, incluso de `null` a un ID válido, da `operationConflict`.
- Errores de sesión: `unauthenticated`, `notFound`, `invalidId`, `invalidMinutes`, `invalidInterval`, `taskCompleted`, `insufficientRemaining`, `ineligibleDecision`, `operationConflict`, `persistence`. El historial puede devolver `unauthenticated`, `invalidId`, `notFound` o `persistence`.

El vínculo permite contar recomendaciones con al menos una sesión registrada para la métrica del piloto. Contar cada ID de decisión una vez en el numerador, aun con varias sesiones o si después se rechazó. Las sesiones independientes no se atribuyen. Para un porcentaje de recomendaciones **mostradas**, el denominador requiere observaciones de exposición durante el piloto. Las filas de decisión por sí solas solo permiten calcular un porcentaje entre recomendaciones **con decisión**. Véase [Métricas del MVP](00_MVP_SCOPE.md#métricas-de-prueba-exploratoria-no-son-resultados).

### HU-12 · Valorar

- `rateRecommendation(request)` recibe `RateRecommendation(operationId, decisionId, useful)`, con `useful: bool`. Requiere una decisión propia, aceptada o rechazada. Actualiza solamente `useful` y devuelve `RecommendationFeedback` con el valor guardado. Errores: `unauthenticated`, `invalidId`, `notFound`, `operationConflict`, `persistence`.
- `getFeedback(decisionId)` requiere una decisión propia y devuelve `RecommendationFeedback`. `useful: null` identifica una fila visible sin valorar. Errores: `unauthenticated`, `invalidId`, `notFound`, `persistence`.
- Se conserva la decisión, las tareas y las sesiones vinculadas. La escritura acepta valores booleanos. Retirar una valoración queda fuera del contrato. `reason_code` queda reservado para otra iteración: nuevas filas en `null` y los valores previos se preservan.

### Errores, reintentos y flujos

La implementación devuelve valores tipados y lanza `InteractionFailure(InteractionIssue issue)` siguiendo el patrón de errores de dominio que la UI presenta con texto propio. Ausencia y registro ajeno son indistinguibles. `persistence` cubre red, un resultado de guardado incierto y fallos de almacenamiento sin exponer el mensaje SQL. Una falla de autorización sin sesión se distingue de `notFound`. La UI puede reintentar una operación incierta; si el usuario cambia los datos o la intención, debe usar otra clave. Vincular feedback o refrescar una tarea usa el resultado del backend, no un ID local ni un saldo calculado por la UI.

**Semántica aprobada para las tres escrituras.** La clave se limita a (usuario, tipo de operación, ID de operación). Después de autenticar, consultar el registro idempotente con la entrada normalizada. Misma clave y datos: devolver el recibo de esa escritura sin efectos nuevos. Misma clave con otros datos: `operationConflict`. Solo una escritura confirmada consume la clave, incluso si su respuesta se pierde. La confirmación de un reintento es histórica; para estado actual se usan `findDecision`, `getFeedback` o `TaskRepository.getTasks()`. Para operaciones distintas sobre una misma decisión o valoración, prevalece la última escritura que aplica el servidor. La UI evita aplicar un recibo anterior sobre un estado más reciente y recarga cuando no puede determinar el orden.

1. Hoy devuelve una sugerencia para `task-1` a las 10:00 GMT−04, por 20 min. Registrar `(op-1, task-1, 14:00Z, 20, accepted)` devuelve `decision-1`. Reintentar `op-1` conserva la fila. Rechazar con `op-2` devuelve `decision-1` con estado `rejected`.
2. Registrar `(op-3, task-1, 14:05Z, 14:30Z, 20)` con saldo previo 30 devuelve `session-1` y saldo 10. El ejemplo es una sesión independiente. Para atribuirla a `decision-1`, se debe enviar ese ID mientras la decisión esté aceptada. Si se pierde la respuesta, reenviar exactamente `op-3` devuelve el mismo recibo. Otra sesión puede haber cambiado después el saldo actual.
3. Consultar `decision-1` recién creada devuelve `useful: null`. Guardar `(op-4, decision-1, false)` devuelve `false`; cambiar con `(op-5, decision-1, true)` devuelve `true`. El voto puede registrarse aunque la decisión esté rechazada.

El fake se crea con tareas sintéticas (`InMemoryStudyInteractions(tasks).forUser('usuario-a')`). `beforeOperation` puede esperar un `Completer` o lanzar un fallo antes de persistir; `afterOperation` puede demorar la respuesta o simular que se pierde tras confirmar. `getTaskSnapshot` permite observar el saldo de la fixture. El fake no comparte el almacén de `InMemoryTaskRepository`; para estas pruebas debe usarse su propia fixture al mostrar el saldo. Usar `forUser(null)` para sesión ausente. Cada operación muta el estado en un turno sin `await`, lo que permite simular solicitudes concurrentes sin probar los bloqueos reales de Postgres.

## Estado de las decisiones

**Aprobado.** Avance independiente o con vínculo explícito a una decisión aceptada, rechazo del exceso, saldo cero con finalización manual, serialización por tarea, recibo original en reintentos idénticos y conflicto por cambios en la carga. Las valoraciones de decisiones aceptadas y rechazadas son editables y conservan la decisión. `reason_code` queda reservado.

**Aprobado para Tareas.** Toda mutación de tarea actualiza la revisión que gestiona el servidor. Editar, completar, reabrir y eliminar con una revisión anterior devuelve un conflicto controlado. Registrar avance usa el saldo vigente bajo bloqueo. La eliminación lógica conserva las filas y recibos históricos y los excluye de la operación normal.

**Implementado en #26, pendiente de revisión de la líder.** La migración `202612080001_recommendation_decisions.sql` audita duplicados y agrega `UNIQUE (user_id, task_id, suggested_start_at, suggested_minutes)` y `UNIQUE (id, task_id, user_id)`. También crea el registro privado `private.interaction_receipts`, con clave (usuario, tipo, operación) y tipos `decision` y `feedback`, este último para #28. La RPC `record_recommendation_decision` tiene como dueño al rol `campusflow_interactions` (`NOLOGIN`, sin `BYPASSRLS`) y fija `search_path`. Supabase no permite dar a ese rol acceso al esquema `auth`, por lo que el usuario se obtiene con `private.request_user_id()`, una copia exacta de `auth.uid()`. La migración comprueba que ambas devuelven lo mismo. Solo la ejecuta `authenticated`. Primero recupera el recibo y después bloquea la tarea propia con `FOR SHARE`. Hace un upsert que solo cambia `decision` y guarda el recibo en la misma transacción. Se retiran todos los privilegios directos de `anon` y `authenticated` sobre `recommendation_feedback`, incluido `TRUNCATE`, que Supabase concede por defecto. Solo queda la lectura filtrada por RLS. Errores: `CFA01` sin sesión, `CFA02` ID inválido, `CFA03` minutos inválidos, `CFA04` tarea inexistente o ajena, `CFA05` conflicto de clave y `CFA06` valor inválido. `SupabaseRecommendationDecisionRepository` los traduce a `InteractionFailure`. Pruebas: `test/supabase_recommendation_decision_repository_test.dart` (sin red), `supabase/tests/hu10_recommendation_decisions.sql` (transacción con `ROLLBACK`) y `test/recommendation_decision_repository_rls_test.dart` (concurrencia real). Evidencia del 2026-12-08 en Supabase de desarrollo (PostgreSQL 17): la migración aplicó sus comprobaciones de permisos, el script SQL llegó al final sin dejar filas y la prueba de concurrencia pasó con dos usuarios de prueba. Después se limpiaron los datos sintéticos. Quedan para #59 la condición de tarea activa en la RPC y en la lectura, y las pruebas con tarea eliminada. Quedan para #12 la conservación de sesiones vinculadas al rechazar y la carrera entre el cambio de decisión y el alta de una sesión.

**Implementado en #28, pendiente de revisión de la líder.** La migración `202612090001_recommendation_feedback.sql` depende de la de #26. Reutiliza el rol `campusflow_interactions`, `private.request_user_id()` y los recibos privados con tipo `feedback`. Al rol solo se le concede `UPDATE (useful)`. La RPC `rate_recommendation(p_operation_id, p_decision_id, p_useful)` solo la ejecuta `authenticated`. Primero recupera el recibo y después busca la decisión propia. Luego bloquea la tarea con `FOR SHARE`, con el mismo orden tarea → decisión que #26, y cambia solo `useful`. No inserta filas ni modifica `decision`, `reason_code`, tareas ni sesiones. Guarda el recibo en la misma transacción. Una decisión inexistente o ajena devuelve el mismo `CFA04`. Un voto nulo devuelve `CFA06`. Los demás códigos son los de #26. `SupabaseRecommendationFeedbackRepository` reutiliza la traducción de errores de #26. `getFeedback` lee por RLS y devuelve `notFound` si la fila no es visible. Pruebas:

**Implementado en #59, pendiente de revisión de la líder.** Contrato propuesto en #59 y aprobado de palabra por la líder. La migración aditiva `202612090002_tasks_revision_soft_delete.sql` agrega a `tasks` `revision` (entero, empieza en 1) y `deleted_at`. El trigger `private.tasks_before_write` fija en el alta la revisión 1, la tarea activa y las fechas del servidor. Incrementa la revisión en toda actualización confirmada, también por la ruta directa anterior al corte. Impide modificar una tarea eliminada y solo deja marcar `deleted_at` a las RPCs. Las RPCs `patch_task(p_task_id, p_expected_revision, p_patch jsonb)`, `set_task_status(…, p_status)` y `soft_delete_task(…)` pertenecen a `campusflow_interactions`. Bloquean la tarea con `FOR UPDATE` y comparan la revisión. `patch_task` solo cambia las claves enviadas y cambia el saldo solo con `remaining_minutes` explícito. Si el nuevo estimado queda bajo el saldo sin ajuste, falla con `CFA08`. Errores nuevos: `CFA07` revisión obsoleta y `CFA08` ajuste requerido. Las tareas inexistentes, ajenas o eliminadas dan el mismo `CFA04`. Las políticas de lectura ocultan las tareas eliminadas y sus decisiones, valoraciones y sesiones, también ante acceso directo, y rechazan sesiones nuevas sobre ellas. `record_recommendation_decision` y `rate_recommendation` exigen tarea activa para operaciones nuevas, bajo el bloqueo que usa la eliminación, y siguen devolviendo los recibos previos. En Dart:

- `TaskItem.revision`, `TaskPatch` y `TaskFailure(TaskIssue)`.
- `TaskRepository.patchTask`, `setTaskCompleted` y `softDeleteTask`, implementados en Supabase y en memoria.
- `updateTask`, `toggleTaskCompleted` y `deleteTask` se conservan hasta el corte. La eliminación con revisión se llama `softDeleteTask` porque Dart no admite dos `deleteTask`; puede renombrarse al retirar la ruta anterior.

**Corte de permisos.** `supabase/pending/202612090003_tasks_cutover.sql` retira `UPDATE`, `DELETE` y `TRUNCATE` directos y limita el alta a las columnas de negocio. **No está aplicado.** Se aplica junto con el PR del cliente de Tareas de la líder. `supabase/tests/hu59_tasks_cutover.sql` lo verifica dentro de una transacción con `ROLLBACK`. Decisiones por defecto, a confirmar por la líder:

- Errores en un `TaskFailure` propio.
- Reabrir una tarea con saldo 0 se permite sin ajuste.
- Una materia con tareas eliminadas lógicamente no se puede borrar mientras exista la FK; no se cambia Materias en este PR.

Pruebas:

- `test/task_revision_test.dart` (sin red).
- `supabase/tests/hu59_tasks_revision.sql` (transacción con `ROLLBACK`).
- `supabase/tests/hu59_tasks_cutover.sql` (corte con `ROLLBACK`).
- `test/task_revision_repository_rls_test.dart` (concurrencia real).

Evidencia del 2026-12-09 en Supabase de desarrollo:

- Un ensayo con `ROLLBACK` ejecutó la migración y los dos scripts SQL completos.
- Después se aplicó la migración aditiva.
- Pasaron las pruebas de concurrencia de #59 (ediciones simultáneas, carrera edición/cierre/eliminación, carrera decisión/eliminación, recibos con tarea eliminada y aislamiento), #28 y #26.
- Los datos sintéticos se limpiaron.

Quedan para #12 que cada sesión nueva incremente la revisión y las carreras de avance con edición, cierre y eliminación. La retención y la purga definitiva siguen pendientes de decisión.

- `test/supabase_recommendation_feedback_repository_test.dart` (sin red).
- `supabase/tests/hu12_recommendation_feedback.sql` (transacción con `ROLLBACK`).
- `test/recommendation_feedback_repository_rls_test.dart` (concurrencia real, incluido un cambio de decisión simultáneo con la valoración).

Evidencia del 2026-12-09 en Supabase de desarrollo:

- Un ensayo con `ROLLBACK` ejecutó la migración y el script SQL completo sin errores y sin dejar rastros.
- Después se aplicó la migración, que superó sus comprobaciones de permisos.
- Las pruebas de concurrencia de #28 y #26 pasaron con dos usuarios de prueba.
- Los datos sintéticos se limpiaron con `supabase/tests/hu12_cleanup_synthetic.sql`.

Quedan para #59 la condición de tarea activa en la RPC y en la lectura, y las pruebas con tarea eliminada. Quedan para #12 las pruebas de conservación de sesiones vinculadas al valorar.

**Implementado en #12, pendiente de revisión de la líder.** La migración aditiva `202612090004_study_sessions.sql` depende de las de #26, #28 y #59. Agrega a `study_sessions`:

- `operation_id`, con `UNIQUE (user_id, operation_id)`;
- `recommendation_decision_id`, con FK compuesta `(recommendation_decision_id, task_id, user_id)` hacia `recommendation_feedback(id, task_id, user_id)`;
- `remaining_minutes_after`, que es el saldo devuelto en el recibo;
- un índice de historial `(user_id, task_id, started_at desc, id)`.

Las columnas nuevas admiten nulos para no forzar un relleno de filas previas. Al aplicar la migración, la tabla de desarrollo no tenía filas. Las sesiones nuevas siempre las llenan.

La RPC `record_study_session(p_operation_id, p_task_id, p_started_at, p_ended_at, p_minutes_worked, p_recommendation_decision_id)` pertenece a `campusflow_interactions` y solo la ejecuta `authenticated`. Sigue la propuesta de «RPC de sesiones y vínculo SQL»:

1. Valida la entrada.
2. Serializa por (usuario, operación) y busca el recibo en la propia sesión. Compara el vínculo con `IS NOT DISTINCT FROM`. Si la carga es otra, devuelve `CFA05`.
3. Bloquea la tarea activa y propia con `FOR UPDATE` y luego la decisión con `FOR SHARE`, en el orden tarea → decisión.
4. Inserta la sesión y descuenta el saldo en la misma transacción.

El descuento pasa por el trigger de #59, así que cada sesión incrementa la revisión y la tarea sigue en `pending` aunque el saldo llegue a 0. Una sesión nueva sobre una tarea eliminada da `CFA04`. Un reintento idéntico devuelve el recibo original aunque la tarea se haya completado o eliminado, o la decisión haya cambiado después.

Errores nuevos:

- `CFA09`: tarea completada.
- `CFA10`: saldo insuficiente.
- `CFA11`: decisión no aceptada.
- `CFA12`: intervalo inválido.

`decisionFailureFrom` los traduce para los tres adaptadores.

Permisos: se retiran los privilegios directos de `anon` y `authenticated` sobre `study_sessions`. Solo queda la lectura. La política `study_sessions_active` de #59 se reemplaza por `study_sessions_select_active`, que permite leer solo sesiones de tareas activas.

`SupabaseStudySessionRepository` implementa `recordSession` y `listSessions`. `listSessions` devuelve `notFound` si la tarea no es visible.

Pruebas:

- `test/supabase_study_session_repository_test.dart` (sin red).
- `supabase/tests/hu11_study_sessions.sql` (transacción con `ROLLBACK`). Incluye que las sesiones vinculadas se conservan al cambiar la decisión y al valorar.
- `test/study_session_repository_rls_test.dart` (concurrencia real): ráfagas que exceden el saldo, misma clave en paralelo, respuesta perdida, carreras con rechazo de la decisión, ajuste de saldo, cierre y eliminación, y aislamiento.
- `supabase/tests/hu59_tasks_revision.sql` se ajustó para crear su sesión histórica como dueño y usar la RPC al comprobar la tarea eliminada.

Evidencia del 2026-12-09 en Supabase de desarrollo:

- Un ensayo con `ROLLBACK` ejecutó la migración y los scripts de HU-11 y #59 completos.
- Después se aplicó la migración, que superó sus comprobaciones de permisos.
- Se repitieron los dos scripts SQL sobre la base migrada.
- Pasaron las pruebas de concurrencia de #12, #59, #28 y #26.
- Los datos sintéticos de HU-10, HU-11, HU-12 y #59 se limpiaron; `supabase/tests/hu11_cleanup_synthetic.sql` borra primero las sesiones por la FK hacia la decisión.

Sigue pendiente conectar la UI de HU-11 (#27), que depende del corte de permisos de Tareas y del cliente de la líder.

**Pendiente de implementación.** Revisar y entregar RPCs, migraciones, permisos, cambios en los adaptadores y actualización del cliente de Tareas. Los fakes cubren las reglas de las tres interacciones sobre tareas de prueba activas. La revisión de fila y la eliminación lógica se verificarán con sus cambios de infraestructura. La política de retención y purga definitiva sigue pendiente de decisión.

## Supabase · inventario y cambios para revisión

La migración inicial `202610300001_initial.sql` crea las ocho tablas con RLS y políticas `*_own` para CRUD por usuario. También concede CRUD a `authenticated` y revoca permisos de `anon`. `202611170001_apply_confirmed_import.sql` añade una RPC de importación con `security invoker` y ejecución solo para autenticados; no cambia las tablas de interacción ni sus políticas. Este inventario corresponde al esquema versionado. Antes de migrar, comparar el esquema efectivo de desarrollo con el repositorio.

| Tabla | Columnas y garantías reutilizables | Cambio requerido o propuesto |
|---|---|---|
| `tasks` | UUID `id` / `user_id`, `subject_id`, `title`, `due_at`, `priority`, `estimated_minutes`, `remaining_minutes`, `divisible`, `status`, `created_at`, `updated_at`. PK, `UNIQUE (id, user_id)`, FK de materia compuesta, `0 <= remaining_minutes <= estimated_minutes`, estados `pending/done`, índice `(user_id, due_at)`. | Reusar checks y FK compuesta. Implementar revisión de servidor, marca de eliminación y rutas de lectura y escritura controladas antes de integrar HU-11. |
| `recommendation_feedback` | UUID `id` / `user_id` / `task_id`, `suggested_start_at timestamptz`, `suggested_minutes > 0`, `decision` restringida, `useful` y `reason_code` nullable, `created_at`. FK `(task_id, user_id)`. | Añadir `UNIQUE (user_id, task_id, suggested_start_at, suggested_minutes)`. El índice único cubre consulta por identidad; la PK cubre lectura por ID. Propuesta: registro privado compartido para recibos de decisión y valoración. Agregar una clave única `(id, task_id, user_id)` como destino de la FK de sesión. |
| `study_sessions` | UUID `id` / `user_id` / `task_id`, `started_at timestamptz`, `ended_at timestamptz` nullable, `minutes_worked > 0`, `created_at`, FK de tarea compuesta. El CHECK actual permite fin ausente o fin igual al inicio. | Añadir `recommendation_decision_id uuid` nullable, `operation_id`, unicidad `(user_id, operation_id)`, `remaining_minutes_after` con CHECK no negativo y fin obligatorio y posterior al inicio para nuevas sesiones. Índice `(user_id, task_id, started_at DESC, id)` para historial. |

### Decisiones y valoraciones

1. Auditar duplicados antes de activar el índice único. Si hay discrepancias de decisión, valoración o referencias, acordar cuál ID y datos conservar. No hay base para inferir la última decisión a partir de `created_at` cuando una fila pudo actualizarse. Desplegar el cambio de unicidad y rutas controladas junto con el adaptador.
2. Propuesta de RPC de decisión: validar sesión, clave y tarea; hacer upsert con la clave única y actualizar únicamente `decision` en caso de conflicto. Para IDs nuevos `useful` comienza en `null`. La RPC de valoración actualiza únicamente `useful` por ID y usuario. Lecturas por RLS. Ambos procedimientos conservan `reason_code`, el ID de la decisión y los vínculos de sesiones.
3. Para devolver recibos históricos y evitar que un reintento antiguo deshaga un cambio, se propone un registro privado de recibos con unicidad por (usuario, tipo, operación), ID de la fila, carga canónica o campos tipados y resultado de la escritura. La fila del negocio sigue en `recommendation_feedback`. Guardar recibo y efecto en la misma transacción. La alternativa de un único «último ID» en la fila no reconoce un reintento cuando ya se confirmó otra escritura; una operación basada solo en el valor deseado deduplica filas pero tampoco ofrece esta garantía. Si se usa una FK desde el registro, asociar ID y usuario con restricción compuesta; definir retención de recibos mientras el contrato permita reintentos y borrado por eliminación de cuenta.

### RPC de sesiones y vínculo SQL

1. Propuesta de RPC `record_study_session`: autenticar, validar tipos y serializar por (usuario, operación). El índice único protege también contra el uso simultáneo de la misma clave. Buscar el recibo antes de comprobar elegibilidad y saldo de nuevo. Comparar tarea, instantes UTC, minutos y `recommendation_decision_id` con igualdad que trate dos `null` como iguales. Esto recupera respuestas perdidas aun si la tarea se completó o la decisión cambió después.
2. Para una operación nueva, bloquear primero la fila de tarea propia (`FOR UPDATE`) y verificar el estado y saldo vigentes. Si hay ID de decisión, buscar con el predicado conjunto de ID, usuario y tarea. Tomar un bloqueo que impida cambiar `decision` hasta confirmar (por ejemplo, `FOR SHARE`, que bloquea la actualización de columnas aun si no cambia la clave). Verificar `accepted` bajo ese bloqueo. En las mutaciones de interacciones que toman ambos bloqueos, respetar el orden tarea → decisión y comprobar nuevamente los predicados bajo bloqueo. Si el rechazo se confirma antes de validar, la sesión falla; si la sesión se confirma primero, se conserva su vínculo.
3. Insertar la sesión con su saldo posterior, descontar de `tasks.remaining_minutes` y devolver el recibo en la misma transacción. Cualquier error revierte ambas escrituras. Se conserva el estado de la tarea incluso con saldo cero.
4. Agregar una FK compuesta `(recommendation_decision_id, task_id, user_id)` hacia `recommendation_feedback(id, task_id, user_id)`. Con `MATCH SIMPLE`, el ID nulo omite solo esa relación. La FK obligatoria a `tasks(id, user_id)` sigue verificando propietario y tarea. El índice de referencia en sesiones puede cubrir `(recommendation_decision_id, task_id, user_id)` para consultas de atribución y comprobaciones de la FK. El vínculo no es único. La aceptación es una precondición transaccional, no una propiedad permanente de la sesión ni parte de la FK.
5. Auditar filas previas antes de exigir los nuevos campos obligatorios de operación, saldo y fin. Los saldos históricos y los fines omitidos necesitan evidencia para un relleno. El vínculo nuevo es nullable y las sesiones previas sin atribución permanecen independientes.

### Protección de saldo al editar Tareas · estrategia aprobada

La copia del formulario incluye `remainingMinutes`, `estimatedMinutes` y `status`. `SupabaseTaskRepository.updateTask` serializa toda la copia y filtra por ID y usuario sin condición de revisión. Si se abre una tarea con saldo 30, se registra una sesión de 20 y luego se guarda solo un nuevo título, el update puede restaurar saldo 30 y el CHECK actual lo acepta. El bloqueo de la sesión solo serializa la escritura; no detecta que los valores enviados se leyeron antes.

| Cambio | Comportamiento aprobado |
|---|---|
| Editar título, fecha, materia, prioridad o divisibilidad | Enviar únicamente cambios intencionales. El saldo, estado y estimación se conservan si el usuario no los modificó. |
| Ajustar minutos pendientes | Enviar un valor explícito solo cuando el usuario confirma un ajuste de saldo. Conservar una copia de la revisión y del saldo que vio. Un campo prellenado o vuelto a su valor original no expresa un ajuste. Un ajuste corrige el saldo y no crea una sesión. |
| Cambiar minutos estimados | Preservar el saldo vigente. Si la nueva estimación quedaría por debajo del saldo, rechazar y pedir un saldo nuevo explícito en la misma edición. Validar en conjunto `estimated_minutes > 0` y `0 <= remaining_minutes <= estimated_minutes`. Subir el estimado tampoco aumenta el saldo implícitamente. |
| Completar o reabrir | Usar una operación explícita de estado, que conserva el saldo. Editar los demás campos no cambia el estado. |
| Eliminar | Usar una operación explícita después de la confirmación. Si la tarea cambió, recargar y volver a confirmar para que la acción no se aplique sobre una copia anterior. |

Usar parches parciales **y** una revisión entera gestionada por el servidor. Los parches eliminan la escritura accidental de campos, pero por sí solos no detectan un ajuste intencional basado en saldo viejo. Cada edición, cambio de estado y eliminación envía la revisión vista por el usuario. Bajo el bloqueo de la tarea, el backend compara la revisión y devuelve un conflicto si cambió. El servidor inicializa la revisión al crear la tarea e incrementa la revisión con cada mutación confirmada, incluida una sesión nueva, una edición, un cambio de estado o la eliminación lógica. Reenviar un recibo histórico no incrementa la revisión. El cliente vuelve a leer y deja al estudiante decidir sobre el estado actual. `updated_at` generado hoy en el cliente no es un sustituto de este control.

El registro de avance resta del saldo **actual** bajo el mismo bloqueo, aunque el formulario de estudio se haya abierto antes. Si una edición de saldo se confirma primero, la sesión se valida con el saldo editado. Si la sesión se confirma primero, la edición con revisión anterior falla. Si la tarea se completa o elimina primero, una escritura nueva de avance falla (`taskCompleted` o `notFound`); si la sesión se confirma primero, el cambio de estado o eliminación con revisión anterior devuelve conflicto. Retirar rutas de escritura directa que puedan omitir la revisión o mutar el saldo. Los adaptadores de Tareas, incluyendo los clientes anteriores, requieren un corte coordinado con las RPCs y los permisos.

### Eliminación lógica de tareas · política aprobada

Las FK `study_sessions(task_id, user_id)` y `recommendation_feedback(task_id, user_id)` apuntan a `tasks(id, user_id)` sin acción de borrado explícita (por defecto, `NO ACTION`). Hoy el borrado físico de HU-05 puede fallar si la tarea tiene dependencias. La FK nueva entre sesiones y decisiones agrega otra relación que se debe contemplar.

| Alternativa | Historial y métricas | Privacidad e idempotencia |
|---|---|---|
| Cascada con confirmación explícita | Elimina sesiones y decisiones junto con la tarea. Las métricas derivadas de las filas vivas cambian al borrar; un agregado previo exigiría consentimiento y reglas de retención. | Facilita el borrado físico. Destruir los recibos impide replay histórico; habría que aprobar una excepción al contrato o conservar un registro separado de operaciones retiradas, con sus propios requisitos de privacidad. |
| Eliminación lógica | Retira la tarea del flujo habitual conservando relaciones, recibos y métricas dentro de la retención del piloto. | Conserva datos tras la acción de interfaz. Requiere comunicar qué se retiene y un borrado definitivo al retirar el consentimiento, al eliminar la cuenta o al vencer la retención. Los recibos propios se pueden recuperar por operación durante la retención. |
| Restricción si hay registros asociados | Mantiene historia y métricas. | Conserva la idempotencia, pero impide la eliminación individual de tareas que ya se usaron. Haría falta otra ruta para el borrado definitivo. |

**Política del MVP.** La confirmación actual de HU-05 precede a una escritura que marca la tarea como eliminada e incrementa su revisión. Se conservan las sesiones, decisiones, valoraciones y recibos. Tareas, Hoy, las recomendaciones y las demás consultas operativas excluyen la tarea eliminada y sus interacciones. Las lecturas de interacción tratan los registros asociados como no disponibles mediante el resultado de ausencia de cada método (`null` o `notFound`).

Las escrituras nuevas de sesión, decisión o utilidad se rechazan. Después de autenticar al dueño, las rutas de escritura buscan primero el recibo confirmado y comparan la carga. Un reintento idéntico devuelve el resultado histórico sin reactivar la tarea. Una clave confirmada con otra carga sigue devolviendo `operationConflict`. La comprobación de tarea activa para una operación nueva ocurre bajo el mismo bloqueo que usa la eliminación.

**Pendiente de decisión.** Definir plazo de retención, condiciones de acceso a las métricas y procedimiento de purga definitiva al retirar el consentimiento, eliminar la cuenta o vencer el plazo. La purga deberá considerar sesiones, decisiones y recibos en orden de dependencias, y qué resultados agregados pueden preservarse. El borrado lógico del MVP conserva datos y recibos. Su implementación no depende de inventar un plazo de retención en este contrato.

### RLS y rutas de escritura

Mantener RLS y FK compuesta en las tablas públicas. Derivar `user_id` del JWT en SQL y filtrar siempre por usuario además del identificador de negocio. La RLS actual separa usuarios, pero concede CRUD directo en filas propias; una inserción directa de sesión podría saltar el descuento y un PATCH de feedback podría alterar ambos campos. Propuesta a revisar: conservar lecturas para autenticados y retirar DML directo sobre sesiones, feedback y recibos; exponer solo RPCs de escritura. La RPC de importación puede ser invocadora porque dispone de DML directo. Para las nuevas RPCs, si se retira ese DML, usar dueño dedicado con los permisos mínimos, sin `BYPASSRLS` ni propiedad de tablas, políticas apropiadas para ese rol, `search_path` fijo y referencias calificadas. Restringir `EXECUTE` a `authenticated`, revocar concesiones a `PUBLIC` y `anon` y verificar permisos efectivos, incluidos los heredados. Retirar también el acceso directo a `UPDATE` y `DELETE` de `tasks` antes de habilitar esta integración. Exponer edición, estado y eliminación por RPC con comprobación de revisión. Preservar el alta por una ruta que fije dueño, revisión y marcas internas en servidor. Las lecturas ordinarias deben ocultar filas asociadas a tareas eliminadas, también ante acceso directo. Definir políticas o rutas de lectura con ese filtro y acceso histórico acotado a la recuperación autorizada del recibo. Las rutas antiguas deben quedar deshabilitadas al activar la integración. Nunca usar una clave privilegiada en Flutter Web.

Pruebas del backend: dos usuarios sintéticos, sesión ausente, IDs ajenos y tareas inexistentes, restricciones y DML directo, concurrencia con conexiones independientes, pérdida de respuesta, reintentos divergentes, preservación cruzada de decisión y voto, vínculo ajeno, rechazado y de otra tarea, rollback ante fallo parcial y carreras entre aceptación, rechazo, avance, edición, cierre y eliminación de tareas. Probar también parches sin edición de saldo, ajustes deliberados desde revisiones obsoletas, reducción de estimado y tratamiento de recibos al eliminar. Los fakes cubren semántica Dart; la entrega SQL debe aportar evidencia propia.

## Reparto de trabajo y requisitos de integración de HU-11

| Entrega posterior | Responsable propuesto | Alcance y orden |
|---|---|---|
| Infraestructura de Tareas | Compañera, revisión de la líder | Un PR técnico para la revisión de fila, parches explícitos, estado, eliminación lógica, lecturas activas y permisos. Publicar el contrato de RPCs y errores antes de conectar la UI. Implementar y verificar las carreras y la denegación de escrituras directas. |
| Adaptación del cliente de Tareas | Líder, revisión de la compañera | Un PR separado para el estado del formulario, la intención de ajuste de saldo, el manejo de conflictos y la confirmación existente de HU-05. Puede avanzar con fakes cuando se acuerde el contrato técnico. La compañera conserva la responsabilidad sobre los adaptadores Supabase. Acordar puntos de integración antes de tocar un archivo compartido. |
| Persistencia de interacciones | Compañera, revisión de la líder | PRs de #26, #12 y #28. #26 provee el ID y la clave de la decisión. #12 usa esa clave y la infraestructura de Tareas para registrar y descontar. #28 comparte los recibos con #26 y aplica las reglas de tarea activa. |
| Interfaces de interacciones e integración | Líder, verificación conjunta | #11, #27 y #13 pueden avanzar con los fakes en sus propias ramas. Conectar #27 al backend tras cumplir los requisitos de integración. |

**Requisitos previos para conectar HU-11 al backend.** Deben estar integrados la protección de saldo, la eliminación lógica, el cliente de Tareas compatible y las rutas autenticadas de #26 y #12 necesarias para registrar sesiones vinculadas. Probar con dos usuarios sintéticos y conexiones independientes las carreras de avance con edición, finalización y eliminación. Verificar que las consultas excluyen eliminadas, las nuevas escrituras se rechazan, los reintentos confirmados conservan su recibo y la API no permite saltarse las RPCs. Coordinar la activación de permisos y adaptadores para que una versión anterior de Tareas no pueda sobrescribir el saldo.

## Borradores para compartir

- [#26 · Decisiones](handoff/issue-26.md)
- [#12 · Sesiones](handoff/issue-12.md)
- [#28 · Valoraciones](handoff/issue-28.md)
