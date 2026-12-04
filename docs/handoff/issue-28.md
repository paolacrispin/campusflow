## HU-12 · Persistencia de utilidad

Consumir el ID de decisión que devuelve #26 y reutilizar su fila de `recommendation_feedback`. La líder prepara el formulario de #13 con el fake. La líder aprobó valorar decisiones aceptadas y rechazadas, permitir modificar el voto y reservar `reason_code` para una futura iteración.

```dart
Future<RecommendationFeedback> rateRecommendation(RateRecommendation request);
Future<RecommendationFeedback> getFeedback(String decisionId);
```

`RateRecommendation` contiene `operationId`, `decisionId` y `useful: bool`. El resultado `RecommendationFeedback` contiene `decisionId` y `useful: bool?`. `null` significa pendiente de valorar, `true` útil y `false` no útil. Leer o escribir una decisión inexistente o ajena devuelve el mismo `notFound`. Mapear errores de sesión, formato, persistencia y conflicto a `InteractionFailure`.

**SQL propuesto.** Consultar por la PK de la decisión y actualizar solo `useful` en esa fila; la operación no inserta filas de feedback. Mantener `decision`, `reason_code`, tareas y sesiones. Usar el recibo privado acordado en #26, con espacio de claves de valoración por usuario. Confirmar el recibo y la escritura juntos; un replay igual devuelve el resultado histórico y una carga distinta con la misma clave devuelve `operationConflict`. Una valoración deliberadamente nueva usa otra clave. La valoración conserva los vínculos de sesiones de #12 independientemente del estado de la decisión.

**Eliminación lógica aprobada.** Conservar la valoración y su recibo. En consultas operativas, una decisión de una tarea eliminada devuelve `notFound`. Rechazar valoraciones nuevas sobre esa tarea bajo el mismo bloqueo que usa la eliminación. Un reintento autenticado con la clave y carga originales devuelve el recibo previo. Una carga distinta produce `operationConflict`. Coordinar las comprobaciones con el PR de infraestructura de Tareas y los recibos con #26.

**RLS.** Derivar el usuario de `auth.uid()`, leer solo filas propias con la política existente y acotar la RPC al ID y al dueño autenticado. Revisar permisos para impedir que un PATCH directo eluda la escritura por campo. Limitar ejecución a autenticados y mantener la FK compuesta con la tarea.

**Aceptación.** Probar `null`, `true`, `false`, edición en decisiones aceptadas y rechazadas, duplicados, reintento después de un voto nuevo, carga incompatible y pérdida de respuesta. Probar cambio de decisión concurrente con valoración y verificar la conservación mutua. Cubrir decisión ajena, inexistente y sesión ausente, con dos usuarios sintéticos y sin revelar detalles. Incluir una tarea eliminada y verificar que oculta la valoración, rechaza escrituras nuevas y permite recuperar el recibo previo. Adjuntar resultados reales al PR de #28 para integración con #13.
