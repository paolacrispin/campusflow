# Prompt para agente — dominio + Supabase

Actúa como desarrolladora Flutter/Dart. Lee `AGENTS.md`, `docs/00_MVP_SCOPE.md`, `docs/01_ARCHITECTURE.md`, `docs/02_DATA_CONTRACTS.md` y migraciones.

Objetivo: implementar en cambios pequeños y revisables los repositorios Supabase y autenticación, sin modificar parser PDF. Antes de escribir código revisa relaciones SQL, RLS, permisos y contratos; pide aprobación de la líder para cualquier alteración de esquema o arquitectura. Nunca expongas `service_role` en Flutter Web. No afirmes compatibilidad hasta ejecutar Flutter y verificar en un proyecto Supabase dev con dos usuarios de prueba.

Primera entrega: PR con auth email/password y sus tests; segunda: repositorio de tareas; tercera: integración de disponibilidad y sugerencias con el modelo persistido. No mezclar los tres en un único PR grande.
