# 02 — Contratos de dominio e integración · v0.1

El principio es **contratos primero**: la compañera implementa el importador sin esperar al backend; la líder implementa los repositorios y el recomendador con modelos sintéticos.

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
- Aceptar recomendación crea feedback; registrar tiempo crea `study_session` y actualiza minutos restantes transaccionalmente.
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
- **Reimportación:** las rutas de importación solo borran `source='pdf_upsa'`; las clases manuales se conservan (probado en `test/manual_class_repository_rls_test.dart`).
- **Sin migración nueva.** TODO(líder): evaluar un CHECK `source <> 'manual' or subject_id is not null` y bloquear cambios de `source` por API directa; hoy la regla vive en Dart y la RLS existente garantiza el aislamiento.
