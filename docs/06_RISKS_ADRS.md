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
