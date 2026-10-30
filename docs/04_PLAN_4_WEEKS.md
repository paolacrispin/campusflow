# 04 — Plan de trabajo para dos desarrolladoras

## Reglas
- La líder decide arquitectura, alcance y prioridades; ambas estiman y revisan calidad.
- Implementación por agentes de IA con instrucciones de `AGENTS.md`, usando PRs pequeños.
- Dos checkpoints de integración por semana, 10 minutos de coordinación al inicio de cada jornada de trabajo.
- Un bloque de trabajo = una historia verificable; no dejar funcionalidades aisladas hasta final de semana.

## Responsabilidades principales
**Líder (L):** docs 00–02, GitHub/Supabase/Jira, esquema + RLS, autenticación, repositorios, motor de disponibilidad y recomendación, control de interfaces y despliegue.

**Compañera (C):** Flutter UI mobile-first, importador UPSA, parser posicional, preview editable, agenda visual y pruebas de widget. La líder apoya el spike PDF si bloquea al equipo.

**Ambas (A):** aceptación de contratos, revisiones PR cruzadas, pruebas E2E, pruebas piloto y corrección de bugs.

## Cuatro semanas si hay disponibilidad suficiente
| Semana | Líder | Compañera | Hito |
|---|---|---|---|
| 1 | Repo, arquitectura, SQL y Auth | Spike PDF, parser inicial, diseño de UI | PDF verificado y esqueleto integrado |
| 2 | CRUD tareas + disponibilidad | Preview, edición, agenda | PDF → horarios y CRUD tareas |
| 3 | Recomendación y registro de sesiones | Pantallas sugerencias + polish móvil | Ciclo completo vertical |
| 4 | Seguridad, analítica y piloto | Bugfix, accesibilidad y soporte piloto | MVP probado con estudiantes |

## Plan mínimo para solo dos semanas
Priorizar: Auth; importación de una plantilla + registro asistido; tareas; agenda simple; recomendación a demanda; feedback y avance; seguridad. Recortar métricas avanzadas, notificaciones, múltiples plantillas, visualizaciones elaboradas.

## Puntos de sincronización obligatorios
- Día 1: contratos y carpetas acordadas.
- Día 2: decisión stop/go sobre PDF.
- Día 4–5: PRs integrados de modelos, parser y repositorio (aunque UI sea temporal).
- Fin de semana 2: recorrido completo demostrable, sin depender de mocks.

## Regla de balance
Si importación consume >40% de la capacidad de la compañera, pasarle a líder una parte aislada (tests del parser, layout UI, etc.) o posponer otras vistas. Evitar división rígida por capas que cause bloqueos.
