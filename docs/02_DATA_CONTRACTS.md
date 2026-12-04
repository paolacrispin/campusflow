# 02 — Contratos de dominio e integración · v0.1

El principio es **contratos primero**. Para HU-10 a HU-12, la líder desarrolla la interfaz con fakes y la compañera implementa los adaptadores Supabase después de acordar los contratos.

## Clave de materia
`subjectCode` + `groupCode` identifica un **grupo académico**; `subjectCode` o nombre de materia por separado puede repetirse con otro grupo. Una materia puede tener varios bloques de clase.

## ScheduleBlock (dominio)
- `id: String`
- `subjectCode: String`
- `weekday: int` ISO lunes=1...domingo=7
- `startMinute/endMinute: int`, minutos desde medianoche local, `[inicio, fin)`, end<=1440
- `validFrom/validUntil: DateTime?` para semestre

Nota: la versión de persistencia SQL añade `user_id`, `subject_id`, grupo, aula, origen, `import_batch_id`; mapeo mediante repositorios. Ajustar modelo por ADR si no basta.

## TaskItem (dominio)
`id`, `title`, `dueAt` (instante con zona UTC en DB), `remainingMinutes`, `priority` (1..3), `divisible`, `completed`.

## StudyPreferences
`startMinute`, `endMinute`, `minSessionMinutes`, `bufferMinutes`. Valores de prueba: 08:00–22:00, sesión 20 min, buffer 5 min. No imponer como verdaderas preferencias del estudiante.

## Contrato importador PDF (objetivo, no implementado)

```dart
abstract interface class ScheduleImporter {
  Future<ScheduleImportDraft> parse(Uint8List bytes);
}

class ScheduleImportDraft {
  final String templateId; // p.ej. upsa_p3_0_2_i2_v0
  final List<ImportedSubject> subjects;
  final List<ImportedBlock> blocks;
  final List<ImportIssue> issues;
  final bool requiresReview;
}
```

Para implementación real, definir `ImportedSubject(code, group, name, instructor?)`, `ImportedBlock(code, group, weekday, startMinute, endMinute, room?, pageNumber?)`, `ImportIssue(severity, message, location?)`. Nunca pasar referencias de pdf a los repositorios.

## Contrato de persistencia (objetivo)

```dart
abstract interface class ScheduleRepository {
  Future<void> applyConfirmedImport({
    required DateTime validFrom,
    required DateTime validUntil,
    required List<ImportedSubject> subjects,
    required List<ImportedBlock> blocks,
  });
  Future<List<ScheduleBlock>> listForWeek(DateTime referenceDate);
}
```

El método es **atómico** y solo se llama luego de confirmación. Todavía no existe en el código de este starter; su implementación SQL/RPC debe pasar pruebas de idempotencia y aislamiento.

## Contrato de disponibilidad y recomendación implementado en starter
- `AvailabilityEngine.calculate(day, now, schedule, preferences) → List<FreeSlot>`.
- `RecommendationEngine.nextForDay(day, now, schedule, tasks, preferences) → Recommendation?`.
- Usar reloj inyectado (`now`) en tests y UI; nunca depender de `DateTime.now()` dentro del dominio.
- No recomendar tareas completadas, vencidas, imposibles de fragmentar o con duración inviable.

## Restricciones por validar
- Reglas sobre tareas atrasadas: se excluyen del recomendador inicial, pero siguen visibles en tareas; cambiar si piloto lo exige.
- Disponibilidad significa **tiempo autorizado para estudiar**, no solo no tener clases.
- Registrar una decisión crea o actualiza la fila de `recommendation_feedback`; registrar avance crea una `study_session` y actualiza minutos restantes en una transacción. Véanse HU-10 a HU-12.
- No inferir vigencia semestral a partir de fecha de emisión del PDF.

## Ejemplo de fixture
`fixtures/synthetic_schedule.json` es **sintético**. Los PDFs reales permanecen fuera de Git y se usan solo localmente tras anonimizar si se comparten.

## Autenticación (HU-01)

`lib/domain/auth_repository.dart` define `AuthUser(id)` y `AuthRepository`: `currentUser`, `userChanges`, `signIn`, `signUp` y `signOut`. `signUp` devuelve true cuando hay que confirmar el correo; un usuario sin sesión no abre la agenda. `AuthFailure` solo transporta mensajes seguros para la UI.

El adaptador Supabase vive en `lib/data`, y `AuthGate`/`AuthScreen` en `lib/features/auth`. El SDK guarda y renueva la sesión; el dominio no recibe tokens. Sesiones expiradas no abren la vista protegida. Ante un error del stream se consulta de nuevo `currentUser`: un error de enlace de confirmación no oculta una sesión vigente, mientras que una sesión ausente o expirada sí retira la vista. El cambio de id recrea el árbol privado para descartar estado del usuario anterior.

Las políticas RLS existentes siguen siendo la autoridad de acceso a datos, sin filtros de UI como sustituto. No se crean perfiles ni preferencias implícitas al registrarse. Los futuros repositorios académicos deben usar el cliente autenticado y respetar las políticas existentes.

## Clases manuales (HU-15 / #30) — aprobado por la líder (nov-2026)

- **Dominio** (`lib/domain/models/manual_class_block.dart`): `ManualClassBlock(id, subjectId, weekday, startMinute, endMinute, validFrom, validUntil, room?)`. El factory valida y normaliza; lanza `InvalidManualClass(ManualClassIssue)` (`missingSubject`, `invalidWeekday`, `invalidTimeRange`, `invalidValidity`, `rejectedByDatabase`). La UI decide el texto.
- **Reglas:** materia obligatoria (`subjectId` = `subjects.id` del usuario, que aporta código y grupo); día ISO 1..7; `[inicio, fin)` con `0 <= inicio < fin <= 1440`; `validUntil >= validFrom` (solo fechas, las indica el estudiante, nunca se infieren). **Se permiten choques** de horario con otras clases.
- **Repositorio** (`lib/domain/repositories/manual_class_repository.dart`): `ManualClassRepository` con `getManualClasses()` (orden día/inicio), `createManualClass`, `updateManualClass`, `deleteManualClass(id)`. Errores: `ManualClassAccessDenied` (sin sesión, fila ajena, inexistente o no manual), `ManualClassSubjectNotFound` (materia ajena o inexistente, FK compuesta), `ManualClassFailure` (red/servidor, sin detalles).
- **Adaptadores:** `SupabaseManualClassRepository` (`lib/data`) usa `schedule_blocks` con `source='manual'` fijado por el repositorio; editar y borrar filtran `source='manual'`, por lo que nunca tocan bloques `pdf_upsa`. `InMemoryManualClassRepository` para desarrollar la UI de #16 sin backend.
- **Reimportación:** `applyConfirmedImport` llama a la RPC `apply_confirmed_import`, que solo reemplaza `source='pdf_upsa'` en la vigencia indicada; las clases manuales se conservan (probado en `test/manual_class_repository_rls_test.dart`).
- **Sin migración nueva.** TODO(líder): evaluar un CHECK `source <> 'manual' or subject_id is not null` y bloquear cambios de `source` por API directa; hoy la regla vive en Dart y la RLS existente garantiza el aislamiento.

## Persistencia de horario importado (HU-04) — propuesta pendiente de revisión de la líder

- **Dominio** (`lib/domain/schedule_import.dart`): `ImportedSubject(code, group, name, instructor?)`, `ImportedBlock(code, group, weekday, startMinute, endMinute, room?, pageNumber?)`, `ScheduleRepository` con la firma de arriba (`applyConfirmedImport` → `Future<void>`, `listForWeek`). `normalizeConfirmedImport` recorta textos, valida y quita bloques idénticos; lanza `InvalidImportException` sin tocar la red.
- **Adaptador** (`lib/data/supabase_schedule_repository.dart`): una única llamada a la RPC `apply_confirmed_import` = una transacción Postgres. Sin sesión → `StateError`.
- **Caso de uso** (`lib/features/schedule/confirm_import_use_case.dart`): `ConfirmImportUseCase(repo)(confirmed: ImportReviewResult, validFrom, validUntil)`. Solo acepta lo que devuelve `ImportReviewController.buildResult()` tras confirmar.
- **RPC** (`supabase/migrations/202611170001_apply_confirmed_import.sql`), `security invoker` (RLS aplica):
  1. Upsert de materias por `(user_id, course_code, group_code)`; actualiza nombre/docente.
  2. Borra solo bloques `source='pdf_upsa'` del usuario cuya vigencia **se cruza** con `[validFrom, validUntil]`.
  3. Inserta los bloques sin duplicados; **omite** los que ya existen como bloque `manual` idéntico (misma materia, día, horas y vigencia cruzada).
  4. Nunca borra ni modifica bloques `manual`. Materias que ya no vienen en el PDF no se borran (pueden tener bloques manuales/tareas).
  5. Serializa importaciones concurrentes del mismo usuario (`pg_advisory_xact_lock`). Límites: 1–50 materias, ≤200 bloques.
- **Vigencia:** la indica el estudiante en la UI. TODO(líder): pantalla que la solicite antes de confirmar.
- **Pruebas:** `test/schedule_import_test.dart` (unitarias), `test/schedule_import_supabase_test.dart` (integración real con dos usuarios; se salta sin variables de entorno), `supabase/tests/hu04_apply_confirmed_import.sql` (RLS e idempotencia en SQL Editor, termina en `ROLLBACK`).
- **Decisiones a confirmar por la líder:** (a) criterio "vigencia cruzada" para reemplazar; (b) omitir PDF idéntico a manual; (c) `ScheduleBlock.subjectCode` no lleva grupo (bloques manuales sin materia → `''`).

## Bloqueos personales (HU-07 / #8) — aprobado por la líder (nov-2026)

- **Entidad independiente:** un bloqueo personal **no es una clase académica** ni tiene materia. Se guarda en `personal_blocks`, separado de `schedule_blocks`, y la UI lo presenta como bloqueo, nunca como materia.
- **Dominio** (`lib/domain/models/personal_block.dart`): `PersonalBlock(id, title, weekday, startMinute, endMinute, validFrom, validUntil)`. El factory valida y normaliza; lanza `InvalidPersonalBlock(PersonalBlockIssue)` (`missingTitle`, `invalidWeekday`, `invalidTimeRange`, `invalidValidity`, `rejectedByDatabase`). La UI decide el texto.
- **Reglas aprobadas:**
  1. Título libre obligatorio, **sin categorías** (no requiere migración).
  2. Vigencia obligatoria con inicio y fin: `validUntil >= validFrom`, solo fechas, las indica el estudiante y nunca se infieren.
  3. **Un registro por día** (ISO 1..7); bloquear varios días son registros independientes. `[inicio, fin)` con `0 <= inicio < fin <= 1440`; un bloqueo que cruza medianoche se registra como dos.
  4. **Se permiten superposiciones** con clases y con otros bloqueos.
  5. Se aplica **el mismo buffer** que a las clases.
- **Repositorio** (`lib/domain/repositories/personal_block_repository.dart`): `PersonalBlockRepository` con `getPersonalBlocks()` (orden día/inicio, incluye los no vigentes), `createPersonalBlock`, `updatePersonalBlock`, `deletePersonalBlock(id)`. Errores: `PersonalBlockAccessDenied` (sin sesión, fila ajena o inexistente), `PersonalBlockFailure` (red/servidor, sin detalles).
- **Adaptadores** (`lib/data`): `SupabasePersonalBlockRepository` sobre `personal_blocks`, con `user_id` fijado por el repositorio; `InMemoryPersonalBlockRepository` para la UI de #24.
- **Disponibilidad (aprobado):** `PersonalBlock.toScheduleBlock()` se mantiene como adaptador **solo para el cálculo de disponibilidad**: produce el intervalo ocupado que se suma a `schedule` en `AvailabilityEngine`/`RecommendationEngine`, sin cambiar su firma. Quien llame al motor debe incluir los bloqueos. El `ScheduleBlock` resultante no debe mostrarse ni guardarse como clase o materia.
- **Sin migración nueva.** Usa tabla, CHECK y RLS de `202610300001`. La base no impide un título en blanco por API directa; esa regla vive en Dart.
- **Pruebas:** `test/personal_block_test.dart`, `test/personal_block_availability_test.dart`, `test/supabase_personal_block_repository_test.dart` (HTTP simulado), `test/personal_block_repository_rls_test.dart` (Supabase local; se salta sin variables) y `supabase/tests/hu07_personal_blocks.sql` (CHECK y RLS con dos usuarios, termina en `ROLLBACK`).
- **Pendiente para cerrar HU-07:** prueba del repositorio Dart contra el Supabase real de desarrollo, con datos sintéticos y limpieza controlada; UI #24 (líder); exclusión efectiva verificada en la integración con #9.

## Disponibilidad con datos persistidos (HU-08 / #9) — etapa 2, pendiente de revisión de la líder

Decisiones aprobadas por la líder (#9): el buffer no cruza de día; `StudyPreferences` es el contrato de preferencias; las preferencias se leen de datos persistidos; si faltan, se informa configuración pendiente en lugar de calcular con valores inventados.

- **Limitación documentada:** el buffer se aplica solo dentro del día calculado; no se extiende al día anterior ni al siguiente (comentario en `AvailabilityEngine`). El algoritmo del motor no cambia.
- **Preferencias** (`lib/domain/repositories/study_preferences_repository.dart`): `StudyPreferencesRepository` con `getStudyPreferences()` → `StudyPreferences?` (`null` = el estudiante no tiene fila: configuración pendiente) y `saveStudyPreferences(p)` (crea o reemplaza). `areValidStudyPreferences` replica los CHECK de la tabla. Errores: `StudyPreferencesAccessDenied`, `InvalidStudyPreferences` (antes de la red o rechazo de CHECK/NOT NULL) y `StudyPreferencesFailure`. Los valores por defecto de la tabla o de `StudyPreferences` **nunca** se usan como preferencias del estudiante.
- **Adaptadores** (`lib/data`): `SupabaseStudyPreferencesRepository` sobre `user_preferences` (una fila por usuario; `upsert` con `on_conflict=user_id`, `user_id` fijado por el repositorio) e `InMemoryStudyPreferencesRepository`, que empieza sin preferencias, para la UI. **Sin migración nueva:** usa tabla, CHECK y RLS (`user_preferences_own`) de `202610300001`.
- **Servicio** (`lib/domain/availability_service.dart`): `AvailabilityService(preferences, classes: ScheduleRepository, personalBlocks).freeSlotsForDay(day, now)`. Carga preferencias, clases académicas (PDF y manuales, `listForWeek`) y bloqueos (adaptador `toScheduleBlock()` aprobado en #8) y llama a `AvailabilityEngine.calculate`, sin cambiar su firma. Resultado `AvailabilityResult`:
  - `AvailabilityReady(slots, preferences)`: `slots` vacío significa que el día no tiene tiempo libre; no es un error.
  - `AvailabilityNeedsPreferences`: no hay preferencias guardadas; no se cargan ni calculan huecos.
  - `AvailabilityLoadFailed(source, error)`: falló `preferences`, `classes` o `personalBlocks`; nunca se ofrecen huecos. `error` es para registro interno, no para la UI.
- **Requisito de fechas locales:** quien llame a `AvailabilityService.freeSlotsForDay(day, now)` debe pasar `day` y `now` en horario local (`DateTime` local). El motor utiliza los campos `hour` y `minute` de `now` para recortar el día; pasar UTC directamente produce una hora de referencia incorrecta. Convertir un reloj UTC con `toLocal()` antes de llamar. No cambia el algoritmo de disponibilidad.
- **Pruebas:** `test/availability_service_test.dart` (repositorios simulados: preferencias, errores por origen, combinación, vigencias, superposiciones, sesión mínima, hora actual y medianoche), `test/supabase_study_preferences_repository_test.dart` (HTTP simulado) y `test/availability_service_dev_test.dart` (validación con datos persistidos: local, o desarrollo con `CAMPUSFLOW_TEST_ALLOW_REMOTE=1` y dos usuarios de prueba fijos; falla si los usuarios ya tienen datos y borra lo creado).
- **Pendiente:** presentación en la agenda y pantalla de preferencias (líder); la UI debe ofrecer configurar preferencias ante `AvailabilityNeedsPreferences`.

## Recomendación con datos persistidos (HU-09 / #10) — integrada

Decisiones aprobadas por la líder (#10):

- **Duración máxima aprobada por la líder para el MVP (#25/#10):** `RecommendationEngine.maxSessionMinutes = 90`. Las tareas divisibles se sugieren en sesiones parciales de hasta 90 minutos (el hueco o la fecha límite pueden acortarlas). Una tarea **indivisible de más de 90 minutos nunca se recomienda**, porque no cabe en una sola sesión. Queda probado en `test/recommendation_engine_edge_cases_test.dart`. Si la sesión mínima de las preferencias supera 90, solo se sugieren tareas que se terminan en una sesión.
- **Política v0 de hueco, ratificada por la líder para el MVP (#25/#10):** se elige el primer hueco cronológico que admite alguna tarea viable, aunque una tarea más urgente solo quepa después. Se mantiene sin cambiar la puntuación ni la lógica de selección; su utilidad se evaluará durante las pruebas con estudiantes.
- **Dos `TaskItem`:** no se unifican. `toEngineTask` (`lib/domain/task_item_adapter.dart`) adapta la tarea persistida (`models/task_item.dart`) a la del motor (`models.dart`): copia `id`, `title`, `dueAt`, `remainingMinutes`, `priority` y `divisible`; `completed = status == 'done'`. El `id` se conserva para ubicar la tarea persistida.

Contratos:

- **Motor:** `nextForDay` conserva su firma. Se agrega `RecommendationEngine.nextInSlots(slots, now, tasks, preferences)`, que elige entre huecos ya calculados (por `AvailabilityService`, #9); `nextForDay` lo usa internamente, con el mismo resultado.
- **Servicio** (`lib/domain/recommendation_service.dart`): `RecommendationService(tasks: TaskRepository, availability: AvailabilityService).nextForDay(day, now)` → `RecommendationResult`:
  - `RecommendationReady(recommendation)`.
  - `RecommendationNoTasks`: sin tareas pendientes (ninguna, o todas completadas, sin minutos o vencidas). No calcula disponibilidad.
  - `RecommendationNoFreeSlots`: hay tareas, pero el día no tiene espacios libres.
  - `RecommendationNoViableTask`: hay tareas y espacios, pero ninguna cabe.
  - `RecommendationNeedsPreferences`: el estudiante no configuró sus preferencias (#9).
  - `RecommendationLoadFailed(source, error)`: falló `tasks`, `preferences`, `classes` o `personalBlocks`; no se recomienda nada. `error` es para registro interno.
- **Requisito de fechas locales:** `RecommendationService.nextForDay(day, now)` también recibe `day` y `now` locales porque delega a `AvailabilityService`. Las fechas límite persistidas siguen siendo instantes UTC; el adaptador conserva el instante y la comparación con `now` es temporal. La UI de Hoy convierte el reloj con `toLocal()` y presenta el vencimiento en hora local.
- **Pruebas:** `test/task_item_adapter_test.dart` (mapeo), `test/recommendation_service_test.dart` (integración con repositorios simulados y `AvailabilityService` real: los seis resultados, clases, bloqueos, buffer, fechas límite, duración y prioridades) y `test/recommendation_engine_edge_cases_test.dart` (sesión máxima y equivalencia de `nextInSlots` con `nextForDay` en 3000 casos).
- **UI #25:** integrada en `main` por el PR #57; la validación autenticada figura en [la documentación de la interfaz](10_RECOMMENDATIONS_UI.md).

## Decisiones, sesiones y utilidad (HU-10 a HU-12)

| Historia | Contrato de dominio | Condición principal |
|---|---|---|
| HU-10 / #11, #26 | `RecommendationDecisionRepository` | La identidad combina al usuario autenticado, la tarea, el inicio UTC y los minutos sugeridos. Aceptar o rechazar conserva el ID y la utilidad de la fila. |
| HU-11 / #12, #27 | `StudySessionRepository` | Sesión independiente o vinculada a una decisión aceptada de la misma tarea y usuario. Sesión y descuento atómicos, con recibo por operación. Un saldo cero conserva el estado `pending`. |
| HU-12 / #13, #28 | `RecommendationFeedbackRepository` | El ID de decisión identifica la valoración. `null` significa sin valorar y se distingue de `false`. Se admiten decisiones aceptadas y rechazadas. |

La líder aprobó estos contratos y las reglas de protección del saldo y eliminación lógica. Antes de conectar HU-11 a Supabase deben estar operativos los parches parciales con revisión de servidor, la exclusión de tareas eliminadas de las consultas y escrituras nuevas, y la recuperación de recibos previos. Las firmas, el esquema propuesto, el reparto y los requisitos de integración están en [Interacciones de estudio](11_STUDY_INTERACTIONS.md). La implementación de infraestructura y la política de retención y purga definitiva quedan pendientes.
