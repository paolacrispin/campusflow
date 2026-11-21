# 01 — Arquitectura base · propuesta v0.1

## Diagrama lógico

```mermaid
flowchart TD
  Student[Estudiante - navegador móvil] --> UI[Flutter Web - vistas]
  UI --> Controller[Controladores / estado]
  Controller --> Pdf[Importador UPSA - PDFium + parser Dart]
  Controller --> Rules[Motor Dart - agenda y recomendación]
  Controller --> Repo[Repositorios / autenticación]
  Pdf --> Preview[Modelo horario + vista previa editable]
  Preview --> Controller
  Repo <--> Auth[Supabase Auth]
  Repo <--> DB[(Supabase PostgreSQL + RLS)]
```

## Decisión de arquitectura
**Monolito modular cliente + Backend as a Service**. Sin API propia ni microservicios en v0. Motor determinístico y parser independientes de Flutter. Solo los repositorios acceden a Supabase; ningún widget consulta SQL directamente.

## Principios de diseño
- `lib/domain`: datos y algoritmos puros, probables sin Internet y sin SDK Flutter.
- `lib/features/import_schedule`: acceso PDF y adaptador UPSA; no conoce Supabase.
- `lib/features/schedule`, `tasks`, `agenda`, `recommendations`, `auth`: UI + controladores de aplicación.
- `lib/data`: implementaciones de repositorios para Supabase.
- `supabase/migrations`: SQL bajo control de versiones; RLS desde el inicio.
- UI mobile-first responsive; sin prometer PWA/offline en este momento.

## Dependencias permitidas
`UI → controller → caso de uso/domain → abstracción repo → adapter Supabase`; importador PDF devuelve contratos de dominio. El motor no importa `supabase_flutter`, `pdfrx` o widgets.

## Proveedores / librerías
- Flutter Web + Dart: seleccionado por habilidades del equipo y entrega por enlace.
- Supabase Auth + Postgres + RLS: persistencia y control de acceso.
- `pdfrx`: **candidato, pendiente spike**; verificar lectura posicional y compatibilidad real Flutter Web antes de fijarlo. Considerar alternativa si falla.
- Estado: no fijar Riverpod hasta que el equipo decida; usar solución conocida más sencilla compatible con tests.
- CI: GitHub Actions con analyze + test + build web.

## Modelo de datos
Véase `docs/02_DATA_CONTRACTS.md` y la migración SQL. Entidades mínimas:
`profiles`, `subjects`, `schedule_blocks`, `tasks`, `personal_blocks`, `study_sessions`, `recommendation_feedback`, `user_preferences`.

## Riesgos de privacidad
PDF original y datos personales se mantienen localmente; solo se almacenan campos académicos confirmados. Nunca subir PDF real al repositorio/CI ni pasarlo a un agente remoto sin anonimización. RLS obligatoria en cada tabla; pruebas con dos usuarios distintos. HTTPS en hosting.

## Decisiones funcionales de dominio v0
- Horario semanal: `weekday` ISO 1..7, minutos locales desde medianoche `[inicio, fin)`; vigencia `valid_from/valid_until`.
- Tareas: `remaining_minutes`, `due_at` con zona horaria, prioridad 1–3, divisible.
- Slots: intersección del horario de estudio con complemento de clases y bloqueos, con buffer y duración mínima.
- Ranking: entre tareas factibles usar urgencia, prioridad, ajuste al hueco y finalización (pesos provisionales 40/30/20/10); se devuelven motivos explicables.
- Recalcular ante apertura de «Hoy», cambio de horario o cambios de tareas; no procesos de segundo plano.
- La aceptación de una sugerencia **no** finaliza la tarea; el avance se registra aparte.

## Reimportación
En v0 se muestran diferencias antes de guardar. Guardado de lote será transaccional; no borrar bloques manuales ni hacer importación silenciosa. HU-04 implementa la RPC `apply_confirmed_import` (migración `202611170001`, pendiente de revisión y de aplicar); ver `docs/02_DATA_CONTRACTS.md` § HU-04.

## No implementado en el esqueleto
En este paquete el `main.dart` es una pantalla de arranque, y `domain` implementa una primera heurística de prueba. HU-01 incorpora Supabase Auth y protege la pantalla de arranque. Los repositorios académicos y el parser PDF siguen pendientes de sus historias.
