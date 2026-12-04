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

## ADR-007 — Escrituras transaccionales para las interacciones de estudio

**Estado** · La líder aprobó los contratos funcionales, los parches parciales con revisión de servidor y la eliminación lógica para el MVP. La infraestructura queda pendiente de implementación. La retención y purga definitiva quedan por decidir.

**Reglas ratificadas.** La sesión se guarda con su descuento atómico, o falla si excede el saldo. El saldo cero conserva el estado pendiente. Un vínculo opcional referencia una decisión propia, aceptada y de la misma tarea al registrar. El vínculo histórico se conserva si cambia la decisión. Los reintentos idénticos recuperan el recibo y los incompatibles fallan. Se pueden valorar ambas decisiones y `reason_code` queda reservado.

**Persistencia propuesta.** FK compuesta por decisión, tarea y usuario, validación de aceptación bajo bloqueo y RPCs con recibos transaccionales. Las políticas RLS actuales aíslan filas, pero permiten CRUD directo sobre filas propias. Retirar las escrituras directas que eludan los invariantes. El registro privado de recibos de decisión y valoración evita que un reintento antiguo revierta un cambio posterior.

**Tareas.** Las ediciones expresan los cambios intencionales, y toda mutación confirmada actualiza la revisión gestionada por el servidor. El bloqueo de tarea coordina avance, edición, cambio de estado y eliminación. Una edición, cambio de estado o eliminación con revisión obsoleta genera un conflicto controlado. La eliminación lógica conserva sesiones, decisiones, valoraciones y recibos. Mantiene la confirmación de HU-05, excluye la tarea de los flujos operativos y rechaza escrituras nuevas. Un reintento confirmado puede recuperar el recibo histórico.

**Integración.** La infraestructura de revisión y eliminación y el cliente compatible de Tareas son requisitos previos para conectar HU-11 a Supabase. La compañera implementa el backend y la líder adapta el cliente en un PR separado. Ambas verifican la transición de permisos, los conflictos, la exclusión de tareas y el comportamiento de los reintentos. Véanse [el diseño y el reparto de trabajo](11_STUDY_INTERACTIONS.md#reparto-de-trabajo-y-requisitos-de-integración-de-hu-11).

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
