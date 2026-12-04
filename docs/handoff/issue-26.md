## HU-10 · Persistencia de decisiones

La líder aprobó el contrato de #26 para integrar con #11 y ratificó la eliminación lógica de tareas. Las reglas de identidad y decisión se acordaron en [este comentario](https://github.com/paolacrispin/campusflow/issues/26#issuecomment-7263116038). La implementación de Supabase y la revisión de la migración quedan para un PR técnico.

```dart
Future<RecommendationDecision> recordDecision(
  RecordRecommendationDecision request,
);
Future<RecommendationDecision?> findDecision(RecommendationIdentity identity);
```

`RecordRecommendationDecision` contiene `operationId`, `identity` y `value` (`accepted` o `rejected`). `RecommendationIdentity` contiene `taskId`, `suggestedStartAt` normalizado a UTC y `suggestedMinutes` positivos. El servidor obtiene el usuario de `auth.uid()`. El resultado incluye `id` persistido, `identity` y `value`. Una decisión ausente o ajena devuelve `null` en lectura; una tarea inexistente o ajena da `notFound` al escribir. Mapear sesión ausente, entrada inválida, conflicto y persistencia a `InteractionFailure`, sin detalles de SQL.

**SQL propuesto.** Reusar `recommendation_feedback`, su FK compuesta y sus CHECK. Auditar posibles duplicados y agregar unicidad por `(user_id, task_id, suggested_start_at, suggested_minutes)`. Hacer un upsert atómico que en conflicto actualice solo `decision` y devuelva el mismo ID. `useful` comienza en `null` y se preserva en cada cambio. `reason_code` queda reservado y se preserva. Exponer una clave única `(id, task_id, user_id)` para que #12 pueda referenciar la decisión por FK compuesta. Cambiar a `rejected` conserva las sesiones vinculadas. Coordinar con #12 el orden tarea → decisión cuando se toman ambos bloqueos. Acordar con #28 un registro privado de recibos por usuario, tipo y operación, persistido con la decisión. Una clave repetida con la misma carga devuelve el recibo previo aunque haya una decisión posterior; contra otra carga devuelve `operationConflict`. Una nueva intención usa otra clave. El registro privado conserva recibos, y la fila de la recomendación sigue en la tabla existente.

**Eliminación lógica aprobada.** Una tarea eliminada queda fuera de la consulta de decisiones y rechaza escrituras nuevas. Se conservan la decisión, su utilidad y sus recibos. Tras autenticar, recuperar primero el recibo de una operación ya confirmada. El mismo cuerpo devuelve el resultado histórico y otro cuerpo produce `operationConflict`. Para escrituras nuevas, verificar que la tarea siga activa bajo el bloqueo que comparte con la eliminación. Coordinar esa comprobación con el PR de infraestructura de Tareas.

**RLS.** Lecturas con la política por dueño. La RPC deriva `user_id` de la sesión, valida la tarea propia y no recibe IDs de usuario. Revisar permisos efectivos, restringir la RPC a autenticados y evitar que el DML directo se salte la escritura acotada. Utilizar la cuenta autenticada normal en Flutter.

**Aceptación.** Probar aceptación y rechazo, consulta presente y ausente, concurrencia con claves iguales y distintas, cambio de decisión con el mismo ID, replay antiguo, carga incompatible y recuperación de respuesta perdida. Verificar `useful = null` en la creación, preservación de `true` y `false`, conservación de sesiones atribuidas si se rechaza después de registrarlas, carrera entre cambio de decisión y alta de sesión, ausencia de cambios en tareas, y aislamiento de dos usuarios más sesión ausente. Incluir tarea eliminada, rechazo de nuevas escrituras y recuperación del recibo anterior sin reactivar la tarea. Adjuntar resultados reales al PR independiente de #26. La líder integra con #11.
