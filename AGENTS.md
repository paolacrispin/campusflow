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
9. Una rama por historia `feat/hu-xx-...`, PR a main; PR debe pasar `flutter analyze`, `flutter test` y `flutter build web`.
10. No asumir que `pdfrx` funcionará hasta verificar API y versiones reales en Flutter Web con PDF de prueba.
11. Las interfaces Flutter Web deben ser **mobile-first responsive**, usables desde navegador móvil, sin desbordamientos ni controles inaccesibles; aprovechar Material 3, `ThemeData` y componentes reutilizables. No hace falta definir la identidad visual final durante cada historia.

## Orden al empezar una historia
- Resume los criterios de aceptación.
- Identifica contratos/archivos afectados y riesgos.
- Implementa código mínimo y tests.
- Ejecuta checks disponibles.
- Prepara PR con evidencia y pendientes.

## Reparto vigente del equipo (noviembre de 2026)
**Líder técnica (frontend e integración):**
- Implementa la interfaz Flutter Web, navegación, formularios, experiencia móvil y pruebas de widgets.
- Aprueba arquitectura, contratos compartidos, cambios de SQL/dependencias, integración entre módulos y cierre funcional de historias.
- Lleva los issues de interfaz como #29 (selección PDF), #4 (revisión editable), #7 (agenda), #16 (clases manuales), #24 (bloqueos), #25 (recomendaciones) y #27 (registro de minutos); también las interfaces de #11 y #13.

**Compañera (dominio, parser y persistencia):**
- Implementa parser UPSA, servicios Dart puros, motores de disponibilidad/recomendación, repositorios Supabase, reglas de dominio, RLS y pruebas técnicas.
- Lleva las partes de backend de #3 (parser), #5 (guardar horario), #30 (clases manuales), #8 (bloqueos), #9 (disponibilidad), #10 (motor), #12 (sesiones), #26 (decisiones) y #28 (feedback).
- No implementa widgets ni pantallas salvo acuerdo explícito con la líder; no altera unilateralmente contratos compartidos.

**Ambas:** trabajan en ramas y PR independientes, prueban sus propios cambios, revisan integración cuando corresponda y no modifican módulos asignados a la otra sin coordinación. Prevalecen los criterios de aceptación de cada issue y las decisiones aprobadas de la líder sobre listas orientativas de responsables.

## Identidad del operador y dependencias
- **No inferir quién está usando Codex** por el usuario del sistema, Git, nombre de rama o este archivo. El prompt debe indicar si actúa la líder o la compañera. Si el rol es imprescindible y no está claro, pedir aclaración antes de asumir permisos o responsabilidades.
- Un frontend puede desarrollarse y cerrarse con mocks si su issue así lo permite; esto no significa que la historia funcional integrada esté cerrada.
- Ejemplo HU-02: el #29 (interfaz PDF) puede cerrarse independientemente al cumplir sus pruebas; el #3 (importación completa) requiere además parser, integración con la UI y pruebas finales.
- Antes de integrar, acordar interfaces y datos entre ambas; no afirmar que una historia está lista solo por haber completado una de sus partes.
