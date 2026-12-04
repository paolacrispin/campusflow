# 06 — Decisiones arquitectónicas y riesgos

## ADR-001 — Flutter Web como primera plataforma
**Estado:** propuesta por ratificar y congelar. **Motivo:** equipo conoce Flutter/Dart, piloto móvil puede distribuirse por enlace. **Consecuencia:** medir UX y rendimiento en Android/iOS browsers; no prometer offline o push.

## ADR-002 — Supabase (Auth + Postgres + RLS)
**Estado:** propuesta. **Motivo:** evita crear backend monolítico adicional, dominio relacional. **Consecuencia:** esquema SQL y políticas se revisan; transacciones críticas requieren RPC.

## ADR-003 — Importación UPSA semiautomática
**Estado:** condicionado a spike. **Motivo:** PDF digital con tabla extraíble; alcance de 2–4 semanas. **Consecuencia:** parser por plantilla + revisión humana, fallback manual. OCR fuera.

## ADR-004 — Recomendador determinístico local
**Estado:** propuesta. **Motivo:** explicabilidad, testabilidad, poca infraestructura. **Consecuencia:** heurísticas iniciales no son aprendizaje automático; pesos revisables tras piloto.

## ADR-005 — Agentes bajo contratos y PR
**Estado:** propuesta. **Motivo:** permitir desarrollo paralelo sin divergencia. **Consecuencia:** revisiones humanas, cambios arquitectónicos requieren visto bueno de líder.

## ADR-006 — Propuesta: instantánea semanal para disponibilidad HU-08
**Estado:** propuesta para revisión; no implementada. **Motivo:** la agenda actual llama `AvailabilityService.freeSlotsForDay()` siete veces en paralelo. Cada llamada lee preferencias, clases y bloqueos en secuencia; además, la vista lee clases y bloqueos una vez. Con preferencias configuradas son hasta 23 lecturas por carga semanal (7 + 8 + 8), aunque `build` no consulta repositorios. Cambiar de pestaña y volver a Agenda inicia otra carga.

**Propuesta:** incorporar en una revisión aprobada un caso de uso de disponibilidad semanal que lea cada fuente una vez, mantenga una instantánea consistente para los siete días y llame a `AvailabilityEngine.calculate` para cada fecha local con el mismo reloj inyectado. La interfaz seguiría presentando clases y bloqueos originales; nunca usaría el `ScheduleBlock` adaptado de un bloqueo como clase. La carga debe invalidarse al cambiar de semana, preferencias, horarios, bloqueos o sesión. Si falla cualquier fuente necesaria para calcular, no publicar huecos; conservar por separado los datos válidos de la vista. Medir primero la latencia autenticada en Supabase de desarrollo y comparar con el flujo actual. No cambiar `AvailabilityService`, `RecommendationService` ni sus contratos hasta aprobar el diseño.

## ADR-007 — Propuesta: escrituras transaccionales para las interacciones de estudio

**Estado** · Pendiente de revisión de la líder. Las políticas RLS vigentes aíslan filas, y el CRUD directo sobre filas propias puede saltarse el descuento atómico de una sesión o alterar a la vez decisión y utilidad. Proponemos RPCs con escrituras acotadas, restricciones de unicidad y recibos transaccionales para reintentos. La fila de negocio de decisión y utilidad se conserva en `recommendation_feedback`. El registro privado de recibos se justifica por la recuperación de reintentos antiguos después de nuevas escrituras. Quedan por revisar las concesiones, el rol de las RPCs y el control de ediciones de Tareas para proteger el saldo frente a copias obsoletas. Véase [diseño y alternativas](11_STUDY_INTERACTIONS.md#supabase--inventario-y-cambios-para-revisión).

## Riesgos priorizados
| Riesgo | Severidad | Mitigación | Señal de alerta |
|---|---|---|---|
| Varía la plantilla UPSA entre usuarios | Alta | 2-3 PDFs adicionales, detector, fallback | Diferentes coordenadas/tablas |
| Flutter Web + motor PDF incompatible | Alta | Spike 48h | Lectura no fiable en teléfono real |
| Dos personas y agentes generan conflictos | Alta | Contratos, ramas y PR pequeños | Conflictos en mismas carpetas |
| Tiempo insuficiente | Alta | Priorizar ciclo vertical P0 | No hay demo integrada al finalizar semana 2 |
| Datos personales de estudiantes | Alta | RLS, consentimientos, excluir PDF de repo | Logs/commits con nombres/códigos |
| Heurística genera malas sugerencias | Media | Tests y feedback de rechazo | Múltiples rechazos repetitivos |
| Falta de horario personal completo | Media | Bloqueos manuales | Se sugiere estudiar en transporte/trabajo |

## Pendientes para primera sesión
- Versiones reales Flutter/Dart y SDK compatibles con `pdfrx`.
- ¿Plazo real: 2, 3 o 4 semanas? ¿Horas por persona?
- Navegadores del piloto y cantidad aproximada de estudiantes.
- Reglas para tareas atrasadas, fines de semana y buffers.
- Fecha de inicio/fin de semestre: no está en el PDF.
- Custodia de información, consentimiento de participantes y eliminación de datos.
