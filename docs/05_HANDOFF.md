# 05 — Handoff: lo necesario para que la compañera comience hoy

## Mensaje inicial de la líder
> Vamos a construir un MVP Flutter Web (2–4 semanas) para estudiantes UPSA. Yo fijo arquitectura y alcance. Tu área principal será la importación del horario PDF y la UI de agenda. El parser debe devolver los contratos de `docs/02_DATA_CONTRACTS.md` sin acceder a Supabase. Primero hacemos un spike de 48 h con el PDF real solo en entorno local; no subirlo a Git ni enviarlo a agentes sin anonimizar. Necesitamos PR pequeño con extracción, resultado verificable y riesgos detectados. Tienes autonomía de implementación dentro de estos límites; si una librería o contrato no funciona, propones cambio y yo lo apruebo.

## Accesos que debe recibir
1. Invitación como **collaborator** al GitHub privado (su usuario GitHub, no su contraseña).
2. Acceso a Jira (si se utiliza) y asignación de su primera historia.
3. Instrucciones de configuración Flutter Web y extensión del editor.
4. Archivo **sintético** de fixture, contratos y captura/análisis del horario sin nombre/identificador de estudiante.
5. Acceso de desarrollo al proyecto Supabase **solo si su historia lo necesita**, nunca claves `service_role` en frontend.

## Primer ticket para compañera (spike PDF)
**Objetivo:** demostrar extracción de día, código, grupo, aula y horas del formato UPSA en Flutter Web.
**Aceptación:** evidencia de detección de 13 bloques en PDF de referencia local; 0 eventos tomados de recordatorios; riesgos y versionado de librería documentados; sin datos personales en commits, logs o PR.
**Archivos permitidos:** `lib/features/import_schedule/**`, `test/import_schedule/**`, y documentación del spike.
**Fuera de alcance:** persistencia, login, motor de recomendaciones, cambios en SQL, OCR o promesas de compatibilidad universal.
**Referencia:** `prompts/pdf_import.md`.

## Primer ticket para la líder
**Objetivo:** contratos estables, esquema SQL seguro, motor de disponibilidad testeable y base de autenticación.
**Aceptación:** `flutter test` y `flutter analyze`; SQL revisado con RLS y 2 usuarios; modelos sincronizados con la compañera.
**Archivos permitidos:** `lib/domain/**`, `lib/data/**`, `lib/features/auth/**`, `supabase/**`, documentación de contratos.
**Referencia:** `prompts/core_backend.md`.

## Cómo reportar progreso
Cada PR debe explicar: ticket, objetivo, cambios, demostración, tests realmente ejecutados, riesgos, archivos con contratos modificados. No escribir «100% listo» sin ejecución comprobable.

## Comandos diarios
```bash
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
```

## Cómo pedir revisión a la líder
Si se necesita cambiar `docs/02_DATA_CONTRACTS.md`, base de datos, librerías núcleo, estrategia de importación, lógica de puntuación o alcance, abrir comentario en Jira/PR con propuesta + impacto y esperar la aprobación de la líder.
