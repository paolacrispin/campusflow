# 08 — Plan de pruebas y aceptación

## Niveles
- **Unitarias:** normalización, slots, buffer, solapamientos, días sin clases, preferencias, ranking y tareas no factibles.
- **Integración:** parseo del PDF real local (fuera de Git), repo SQL, reimportación y actualización transaccional.
- **E2E:** login → PDF → preview → confirmar → agenda → tarea → sugerencia → aceptar → avance.
- **Seguridad:** usuario A no ve ni modifica recursos de B (RLS y referencias cruzadas); sin PDF/PII en logs.
- **Mobile UX:** Chrome Android y navegador adicional si se decide; carga, scroll, correcciones, errores y teclado.

## Casos mínimos P0
| ID | Entrada | Resultado esperado |
|---|---|---|
| PDF-01 | UPSA digital válido | Bloques recuperados y editables antes del guardado |
| PDF-02 | PDF sin texto | Aviso + alta manual |
| PDF-03 | PDF corrupto | Error controlado |
| PDF-04 | PDF real UPSA de referencia | 13 bloques, 0 de recordatorios (validar en Flutter) |
| PDF-05 | Grupo A y grupo Z2 de una misma sigla | Grupos no se mezclan |
| PDF-06 | Archivo reimportado | No duplica clases ni borra modificaciones manuales |
| CAL-01 | Clases 08-10 y 12-14 | Hueco bruto 10-12 (antes de buffers) |
| CAL-02 | Clases cruzadas | Intervalos ocupados se fusionan |
| REC-01 | Tarea divisible 90min, hueco 30min | Sesión parcial si respeta mínimo |
| REC-02 | Tarea indivisible 90min, hueco 30min | No recomendar |
| REC-03 | Todas las tareas completadas | Ninguna recomendación |
| SEC-01 | Usuario A consulta registros de B | Rechazado por RLS |
| E2E-01 | Recorrido principal | Finaliza y mantiene datos tras cerrar sesión |

## Meta exploratoria piloto
- 8–12 estudiantes (si es posible) con consentimiento, 1–2 semanas de uso dentro del plazo.
- Medir importación completa, recomendación entendida/aceptada/útil, sesión registrada.
- No atribuir causalidad sobre calificaciones o rendimiento académico.

## Estado actual de pruebas
Hay tests de ejemplo en `test/` para el dominio y el widget esqueleto. **No ejecutados aquí** por ausencia de Flutter SDK. No existe aún cobertura del importador ni E2E.
