# Instrucciones para agentes de desarrollo — DABE

## Fuente de verdad
Lee `docs/00_MVP_SCOPE.md`, `docs/01_ARCHITECTURE.md` y `docs/02_DATA_CONTRACTS.md` antes de modificar código. Los objetivos del agente están sujetos a los criterios de aceptación de la historia. Si los documentos no encajan, **reporta conflicto y propone ADR; no cambies arquitectura unilateralmente**.

## Restricciones obligatorias
1. Flutter Web + Dart; Supabase Auth/PostgreSQL/RLS; arquitectura modular.
2. Código de dominio puro en `lib/domain`; widgets sin acceso SQL directo; PDF separado de Supabase.
3. No crear microservicios, OCR, LLM, PWA/offline, notificaciones ni otras tecnologías sin aprobación escrita de la líder.
4. No subir PDFs reales de UPSA, nombres de estudiantes, correos, tokens, credenciales, capturas con PII ni logs privados.
5. No ejecutar comandos destructivos, cambios masivos de dependencias, force push, publicación ni migraciones productivas sin autorización.
6. Respetar carpetas asignadas; cambios a modelos, SQL, contratos, dependencias o CI requieren revisión de la líder.
7. Al terminar, listar pruebas ejecutadas realmente, resultados, archivos cambiados, límites y riesgos. No inventar pruebas.
8. Ante requisitos incompletos, implementar lo mínimo reversible y marcar TODO explícito; no suponer la vigencia semestral o las preferencias personales del usuario.
9. Una rama por historia `feat/hu-xx-...`, PR a MASTER; PR debe pasar `flutter analyze`, `flutter test` y `flutter build web`.
10. No asumir que `pdfrx` funcionará hasta verificar API y versiones reales en Flutter Web con PDF de prueba.

## Orden al empezar una historia
- Resume los criterios de aceptación.
- Identifica contratos/archivos afectados y riesgos.
- Implementa código mínimo y tests.
- Ejecuta checks disponibles.
- Prepara PR con evidencia y pendientes.

## División inicial
**Líder:** dominio, repositorios, Supabase, seguridad, motor de recomendaciones.
**Compañera:** parser UPSA, preview/edición y UI de agenda. Ambas revisan cambios; no modificar módulos de otra persona sin coordinación.
