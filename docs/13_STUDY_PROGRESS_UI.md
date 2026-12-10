# HU-11 · Registrar minutos estudiados (#27)

Desde **Hoy**, acepta una recomendación y pulsa **Registrar avance**. El formulario conserva el ID de la decisión confirmada. En **Tareas**, el botón **Registrar avance** de una tarjeta pendiente con saldo permite registrar un avance independiente. Aceptar una recomendación sigue sin descontar minutos.

El formulario consulta la tarea y muestra su estimación y saldo. Escribe los minutos efectivamente estudiados. El fin inicial es la hora local al abrir el formulario. El inicio se calcula inicialmente restando esa duración al fin. Puedes corregir ambos instantes con los selectores de fecha y hora. En espacios reducidos o con texto ampliado, el selector ofrece campos desplazables de fecha y hora local. Puedes registrar una sesión anterior, que cruce medianoche o que incluya pausas. El intervalo debe terminar después de comenzar y los minutos trabajados pueden diferir de la duración sugerida. El contrato normaliza ambos instantes a UTC al enviar.

El guardado usa una solicitud inmutable con UUID, tarea, intervalo, minutos y vínculo opcional. Si se pierde la respuesta, **Reintentar guardado** reenvía esa solicitud. Si se confirma el registro pero falla la lectura de Tareas, **Reintentar consulta** solo vuelve a leer el saldo. La pantalla usa esa lectura para mostrar el saldo actual, ya que el recibo puede ser histórico. Con saldo cero, la tarea sigue pendiente hasta que el estudiante la complete manualmente. El registro no cambia la estimación.

Si cambias de pestaña durante el guardado, **Ver registro de estudio** vuelve al envío de la misma sesión autenticada. Un cambio de usuario retira el formulario y descarta sus respuestas tardías. La recuperación se mantiene en memoria durante la sesión abierta de la aplicación.

## Demostración con datos sintéticos

Desde la raíz del worktree:

```bash
flutter pub get --enforce-lockfile
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8177 \
  --no-web-resources-cdn --target tool/tasks_study_redesign_demo.dart
```

Abre `http://127.0.0.1:8177` y entra a **Tareas**. Busca «álgebra» por materia, alterna los filtros y prueba el CRUD. Registra 15 minutos en **Preparar la presentación del proyecto** y comprueba que el saldo pasa de 45 a 30 con la misma estimación de 90. La demo usa datos sintéticos en memoria y se reinicia al recargar.

## Integración con Supabase

`StudentPlannerApp.studySessionRepositoryFactory` usa `SupabaseStudySessionRepository` en la aplicación con Supabase. Tras confirmar un recibo, el controlador vuelve a leer la tarea para actualizar saldo y revisión en **Hoy** y **Tareas**. **Materias** recalcula su contador al abrir la pantalla. [Evidencia de integración](11_STUDY_INTERACTIONS.md#integración-de-hu-10-hu-11-y-hu-12-en-flutter-web).

El rediseño visual mantiene el CRUD vigente de HU-05. La revisión de fila, los parches explícitos de saldo y la eliminación lógica se integrarán con los contratos de #59 en la entrega acordada para el cliente.
