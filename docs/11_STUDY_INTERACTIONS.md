# Interacciones de estudio · HU-10, HU-11 y HU-12

Paquete para revisión de la líder sobre `dc551f7121beedab31177c146163cc9d1caa8893`. HU-09 está integrada mediante el PR #57. Alcance P0 a partir de [#11](https://github.com/paolacrispin/campusflow/issues/11), [#26 y sus decisiones funcionales](https://github.com/paolacrispin/campusflow/issues/26#issuecomment-7263116038), [#12](https://github.com/paolacrispin/campusflow/issues/12), [#27](https://github.com/paolacrispin/campusflow/issues/27), [#13](https://github.com/paolacrispin/campusflow/issues/13) y [#28](https://github.com/paolacrispin/campusflow/issues/28).

## Arquitectura y datos

| Concepto | Datos y origen | Persistencia |
|---|---|---|
| `Recommendation` | Sugerencia del motor de HU-09 con tarea, hueco, duración sugerida y explicación. `TaskItemAdapter` conserva el ID de la tarea persistida. | Se calcula a demanda. |
| `RecommendationIdentity` | `taskId: String`, `suggestedStartAt: DateTime`, `suggestedMinutes: int`. El repositorio agrega el usuario autenticado a la identidad completa. | Columnas de identidad de `recommendation_feedback`. |
| `RecommendationDecision` | `id: String`, `identity: RecommendationIdentity`, `value: RecommendationDecisionValue` (`accepted`, `rejected`). | Fila de `recommendation_feedback`, con ID estable. |
| `StudySession` | `id: String`, `details: RecordStudySession` con `operationId: String`, `taskId: String`, `startedAt: DateTime`, `endedAt: DateTime`, `minutesWorked: int`. | Fila de `study_sessions`, con FK de tarea y usuario. |
| `RecommendationFeedback` | `decisionId: String`, `useful: bool?`. | Proyección de la misma fila que la decisión. |

```mermaid
erDiagram
    AUTH_USER ||--o{ TASK : posee
    AUTH_USER ||--o{ RECOMMENDATION_FEEDBACK : posee
    AUTH_USER ||--o{ STUDY_SESSION : posee
    TASK ||--o{ RECOMMENDATION_FEEDBACK : "tarea y usuario"
    TASK ||--o{ STUDY_SESSION : "tarea y usuario"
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
- Aprobado en #26: decisiones `accepted` y `rejected`, UTC, reutilización de la tabla, ID estable, aislamiento y conservación de `useful`. Decidir conserva la tarea y jamás genera una sesión. El protocolo propuesto conserva el estado más reciente cuando una solicitud antigua se reenvía después de un cambio de decisión.

### HU-11 · Registrar estudio

- **Firma en borrador.** `recordSession(request)` recibe `RecordStudySession(operationId, taskId, startedAt, endedAt, minutesWorked)`. Requiere tarea propia y pendiente al aplicar por primera vez, minutos positivos, intervalo estricto y saldo permitido. El backend valida y ajusta el saldo junto con la inserción. Devuelve `StudySessionReceipt(session, remainingMinutes)`; el saldo es el confirmado para esa escritura. Errores: `unauthenticated`, `notFound`, `invalidId`, `invalidMinutes`, `invalidInterval`, `taskCompleted`, `insufficientRemaining`, `operationConflict`, `persistence`.
- `listSessions(taskId)` consulta historial bajo demanda. Requiere una tarea propia, incluso si está completada. Devuelve lista vacía si no se registró estudio. Orden: inicio descendente, ID ascendente para desempatar. Errores: `unauthenticated`, `invalidId`, `notFound`, `persistence`. Es una lectura repetible.
- Aprobado: las escrituras nuevas requieren una tarea existente, propia y sin completar; el saldo nunca es negativo, el descuento no se duplica y `estimatedMinutes` se conserva. El backend es la autoridad del saldo. La firma en borrador permite probar el flujo sin fijar la relación con decisiones; si se aprueba vinculación se revisará el parámetro antes de la integración.

### HU-12 · Valorar

- `rateRecommendation(request)` recibe `RateRecommendation(operationId, decisionId, useful)`, con `useful: bool`. Requiere una decisión visible y elegible según política. Actualiza solamente `useful` y devuelve `RecommendationFeedback` con el valor guardado. Errores: `unauthenticated`, `invalidId`, `notFound`, `ineligibleDecision` si se aprueba restringir elegibilidad, `operationConflict`, `persistence`.
- `getFeedback(decisionId)` requiere una decisión propia y devuelve `RecommendationFeedback`; `useful: null` identifica una fila visible sin valorar. Errores: `unauthenticated`, `invalidId`, `notFound`, `persistence`. Es una lectura repetible.
- Reglas dadas: valoración positiva o negativa con actualización por ID, una fila por decisión, sin modificar `decision`, tareas, saldos ni sesiones. La escritura acepta valores booleanos; retirar una valoración queda fuera del contrato. Elegibilidad y uso de `reason_code` están pendientes.

### Errores, reintentos y flujos

La implementación devuelve valores tipados y lanza `InteractionFailure(InteractionIssue issue)` siguiendo el patrón de errores de dominio que la UI presenta con texto propio. Ausencia y registro ajeno son indistinguibles. `persistence` cubre red, un resultado de guardado incierto y fallos de almacenamiento sin exponer el mensaje SQL. Una falla de autorización sin sesión se distingue de `notFound`. La UI puede reintentar una operación incierta; si el usuario cambia los datos o la intención, debe usar otra clave. Vincular feedback o refrescar una tarea usa el resultado del backend, no un ID local ni un saldo calculado por la UI.

**Protocolo propuesto para las tres escrituras.** La clave se limita a (usuario, tipo de operación, ID de operación). Después de autenticar, consultar el registro idempotente con la entrada normalizada. Misma clave y datos: devolver el recibo de esa escritura sin efectos nuevos. Misma clave con otros datos: `operationConflict`. Solo una escritura confirmada consume la clave, incluso si su respuesta se pierde. La confirmación de un reintento es histórica; para estado actual se usan `findDecision`, `getFeedback` o `TaskRepository.getTasks()`. Para operaciones distintas sobre una misma decisión o valoración, prevalece la última escritura que aplica el servidor. La UI evita aplicar un recibo anterior sobre un estado más reciente y recarga cuando no puede determinar el orden.

1. Hoy devuelve una sugerencia para `task-1` a las 10:00 GMT−04, por 20 min. Registrar `(op-1, task-1, 14:00Z, 20, accepted)` devuelve `decision-1`. Reintentar `op-1` conserva la fila. Rechazar con `op-2` devuelve `decision-1` con estado `rejected`.
2. Registrar `(op-3, task-1, 14:05Z, 14:30Z, 20)` con saldo previo 30 devuelve `session-1` y saldo 10. Si se pierde la respuesta, reenviar exactamente `op-3` devuelve el mismo recibo. Otra sesión puede haber cambiado después el saldo actual.
3. Consultar `decision-1` recién creada devuelve `useful: null`. Guardar `(op-4, decision-1, false)` devuelve `false`; cambiar con `(op-5, decision-1, true)` devuelve `true`. Valorar una decisión rechazada en este ejemplo ilustra la política propuesta.

El fake se crea con tareas sintéticas (`InMemoryStudyInteractions(tasks).forUser('usuario-a')`). `beforeOperation` puede esperar un `Completer` o lanzar un fallo antes de persistir; `afterOperation` puede demorar la respuesta o simular que se pierde tras confirmar. `getTaskSnapshot` permite observar el saldo de la fixture. El fake no comparte el almacén de `InMemoryTaskRepository`; para estas pruebas debe usarse su propia fixture al mostrar el saldo. Usar `forUser(null)` para sesión ausente. Cada operación muta el estado en un turno sin `await`, lo que permite simular solicitudes concurrentes sin probar los bloqueos reales de Postgres.

## Decisiones pendientes de aprobación

| Caso | Recomendación P0 y motivo | Alternativa o efecto |
|---|---|---|
| Estudio superior al saldo | Rechazar con `insufficientRemaining`. Evita recortar lo declarado sin consentimiento. | Registrar todo y limitar el descuento al saldo. Exige distinguir minutos trabajados de minutos descontados. |
| Saldo cero | Mantener `pending` hasta que el estudiante complete la tarea. Preserva la separación entre avance y estado. | Marcar `done` en la misma transacción y devolver también el nuevo estado al frontend. |
| Estudio sin recomendación aceptada | Permitirlo. El estudio real depende de la tarea y puede ocurrir fuera de la ventana sugerida. | Exigir decisión aceptada. Cambia la firma y requiere definir qué pasa al rechazar después. |
| Vincular sesión con recomendación | Posponer el vínculo en P0. Una tarea puede recibir varias recomendaciones, así que no se puede inferir atribución por tarea. | Agregar `decisionId` opcional o requerido según el flujo y validar una FK del mismo usuario y tarea. Si el piloto necesita medir la conversión recomendación → sesión de forma directa, acordar el vínculo antes de congelar la firma. |
| Misma clave con datos distintos | Rechazar con `operationConflict`. Detecta errores de reintento sin ocultar un segundo registro de estudio. | Ignorar el nuevo cuerpo y devolver el anterior. Más tolerante, pero oculta un cambio de intención. |
| Respuesta perdida | Reenviar clave y carga y recuperar el recibo original. Conservar la clave hasta que se resuelva la operación. | Agregar consulta por clave para recuperación tras recarga; por ahora, persistir localmente la intención requeriría otro diseño. |
| Sesiones simultáneas | Serializar por tarea y validar contra saldo vigente; ambas proceden si caben. La misma operación aplica una vez. | Versión optimista y conflicto para que el cliente recargue. Más trabajo de reintento con varias sesiones válidas. |
| Elegibilidad de utilidad | Permitir valorar aceptadas y rechazadas. Una sugerencia descartada también puede resultar pertinente; se conserva el voto si cambia la decisión. | Solo aceptadas. Definir cómo leer y conservar una valoración si luego se rechaza. |
| `reason_code` | Reservar el campo. Nuevas filas en `null`; las escrituras preservan cualquier valor existente. | Incorporar códigos de rechazo en una extensión aprobada; si se necesitan motivos del motor, darles significado y campo propios. |

TODO(líder): ratificar estas políticas, el alcance del historial y la prioridad de la atribución para el piloto antes de integrar los adaptadores. La semántica del fake sigue estas recomendaciones mientras se revisan.

## Supabase · inventario y cambios para revisión

La migración inicial `202610300001_initial.sql` crea las ocho tablas con RLS y políticas `*_own` para CRUD por usuario. También concede CRUD a `authenticated` y revoca permisos de `anon`. `202611170001_apply_confirmed_import.sql` añade una RPC de importación con `security invoker` y ejecución solo para autenticados; no cambia las tablas de interacción ni sus políticas. Este inventario corresponde al esquema versionado. Antes de migrar, comparar el esquema efectivo de desarrollo con el repositorio.

| Tabla | Columnas y garantías reutilizables | Cambio requerido o propuesto |
|---|---|---|
| `tasks` | UUID `id` / `user_id`, `subject_id`, `title`, `due_at`, `priority`, `estimated_minutes`, `remaining_minutes`, `divisible`, `status`, `created_at`, `updated_at`. PK, `UNIQUE (id, user_id)`, FK de materia compuesta, `0 <= remaining_minutes <= estimated_minutes`, estados `pending/done`, índice `(user_id, due_at)`. | Reusar checks y FK compuesta. Coordinar con Tareas un control de edición concurrente antes de integrar HU-11. |
| `recommendation_feedback` | UUID `id` / `user_id` / `task_id`, `suggested_start_at timestamptz`, `suggested_minutes > 0`, `decision` restringida, `useful` y `reason_code` nullable, `created_at`. FK `(task_id, user_id)`. | Añadir `UNIQUE (user_id, task_id, suggested_start_at, suggested_minutes)`. El índice único cubre consulta por identidad; la PK cubre lectura por ID. Propuesta: registro privado compartido para recibos de decisión y valoración. |
| `study_sessions` | UUID `id` / `user_id` / `task_id`, `started_at timestamptz`, `ended_at timestamptz` nullable, `minutes_worked > 0`, `created_at`, FK de tarea compuesta. El CHECK actual permite fin ausente o fin igual al inicio. | Añadir `operation_id`, unicidad `(user_id, operation_id)`, `remaining_minutes_after` con CHECK no negativo y fin obligatorio y posterior al inicio para nuevas sesiones. Índice `(user_id, task_id, started_at DESC, id)` para historial. |

### Decisiones y valoraciones

1. Auditar duplicados antes de activar el índice único. Si hay discrepancias de decisión, valoración o referencias, acordar cuál ID y datos conservar. No hay base para inferir la última decisión a partir de `created_at` cuando una fila pudo actualizarse. Desplegar el cambio de unicidad y rutas controladas junto con el adaptador.
2. Propuesta de RPC de decisión: validar sesión, clave y tarea; hacer upsert con la clave única y actualizar únicamente `decision` en caso de conflicto. Para IDs nuevos `useful` comienza en `null`. La RPC de valoración actualiza únicamente `useful` por ID y usuario. Si se aprueba elegibilidad restrictiva, evaluar el estado bajo el mismo bloqueo que la actualización. Lecturas por RLS. Los dos write paths conservan `reason_code`.
3. Para devolver recibos históricos y evitar que un reintento antiguo deshaga un cambio, se propone un registro privado de recibos con unicidad por (usuario, tipo, operación), ID de la fila, carga canónica o campos tipados y resultado de la escritura. La fila del negocio sigue en `recommendation_feedback`. Guardar recibo y efecto en la misma transacción. La alternativa de un único «último ID» en la fila no reconoce un reintento cuando ya se confirmó otra escritura; una operación basada solo en el valor deseado deduplica filas pero tampoco ofrece esta garantía. Si se usa una FK desde el registro, asociar ID y usuario con restricción compuesta; definir retención de recibos mientras el contrato permita reintentos y borrado por eliminación de cuenta.

### Sesiones y saldo

1. Propuesta de RPC `record_study_session`: autenticar y validar tipos. Serializar primero por (usuario, operación), por ejemplo mediante bloqueo consultivo de transacción; conservar el índice único como defensa. Buscar el recibo antes de validar de nuevo el estado de la tarea, para que una operación ya confirmada se recupere incluso si la tarea se completó después. Una clave repetida compara tarea, instantes UTC y minutos. Para una operación nueva, bloquear la fila de tarea propia (`FOR UPDATE`) y evaluar estado y saldo vigentes. Insertar la sesión, guardar su saldo posterior, actualizar `tasks.remaining_minutes` y devolver el recibo en la misma transacción. Cualquier error revierte ambas escrituras. El candado por operación también cubre dos usos simultáneos de la misma clave contra tareas distintas.
2. Antes de endurecer fin, claves y saldo posterior, inventariar las filas previas. Los saldos históricos y los fines omitidos requieren evidencia para rellenarse. Si existen filas incompatibles, acordar compatibilidad de lectura o un saneamiento explícito antes de exigir las nuevas columnas. Las FK actuales de sesiones y feedback omiten `ON DELETE CASCADE` para tareas. Borrar una tarea referenciada puede fallar; acordar retención y comportamiento de borrado con Tareas.
3. El bloqueo de fila ordena sesiones simultáneas, pero `SupabaseTaskRepository.updateTask` envía `remaining_minutes` desde una copia de la tarea. Tras liberar el bloqueo, una edición obsoleta podría restaurar ese saldo. Aprobar una revisión de Tareas antes de integrar, por ejemplo una versión de tarea gestionada por el servidor y actualización condicional con recarga ante conflicto. Revisar ediciones, completar, reabrir y borrar bajo esa política.

### RLS y rutas de escritura

Mantener RLS y FK compuesta en las tablas públicas. Derivar `user_id` del JWT en SQL y filtrar siempre por usuario además del identificador de negocio. La RLS actual separa usuarios, pero concede CRUD directo en filas propias; una inserción directa de sesión podría saltar el descuento y un PATCH de feedback podría alterar ambos campos. Propuesta a revisar: conservar lecturas para autenticados y retirar DML directo sobre sesiones, feedback y recibos; exponer solo RPCs de escritura. La RPC de importación puede ser invocadora porque dispone de DML directo. Para las nuevas RPCs, si se retira ese DML, usar dueño dedicado con los permisos mínimos, sin `BYPASSRLS` ni propiedad de tablas, políticas apropiadas para ese rol, `search_path` fijo y referencias calificadas. Restringir `EXECUTE` a `authenticated`, revocar concesiones a `PUBLIC` y `anon` y verificar permisos efectivos, incluidos los heredados. Revisar también las concesiones de avance en `tasks` junto con la edición ordinaria. Nunca usar una clave privilegiada en Flutter Web.

Pruebas del backend: dos usuarios sintéticos, sesión ausente, IDs ajenos y tareas inexistentes, restricciones y DML directo, concurrencia con conexiones independientes, pérdida de respuesta, reintentos divergentes, preservación cruzada de decisión y voto, rollback ante fallo parcial y carreras entre avance, edición y cierre de tarea. Los fakes cubren semántica Dart; la entrega SQL debe aportar evidencia propia.

## Borradores para compartir

- [#26 · Decisiones](handoff/issue-26.md)
- [#12 · Sesiones](handoff/issue-12.md)
- [#28 · Valoraciones](handoff/issue-28.md)
