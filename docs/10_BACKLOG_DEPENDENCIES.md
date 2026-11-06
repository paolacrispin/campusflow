# CampusFlow — Plan de Issues, responsables y dependencias

**Propósito:** evitar que las dos desarrolladoras compartan ramas o esperen innecesariamente a terminar un módulo completo. La líder aprueba alcance, arquitectura, contratos y merge a `main`.

## Convenciones

- **HU (#N):** historia funcional. Se cierra cuando el recorrido del estudiante funciona integrado y está probado.
- **TECH (#N):** tarea de implementación de una sola persona. Se cierra al integrar su PR y verificar sus pruebas.
- **Dependencia para comenzar:** lo mínimo necesario para trabajar con mocks o fixtures.
- **Dependencia para cerrar:** lo que debe estar integrado y verificado con datos/servicios reales.
- Las tareas TECH están **vinculadas por referencias y checklists** a la HU; no se presentan como sub-issues nativos.
- Una rama por tarea y PR hacia `main`. Ninguna desarrolladora debe editar directamente `main`.
- **Líder:** frontend, decisiones y cierre de las historias. **Compañera:** parser, persistencia, dominio, RLS y pruebas de servicios; no frontend.
- No modificar contratos, SQL, alcance o arquitectura sin acuerdo previo de la líder.

## Trabajo ya completado: no reabrir

- [#19 — Bootstrap Flutter Web](https://github.com/paolacrispin/campusflow/issues/19): **cerrado/completado**.
- [#2 — Autenticación](https://github.com/paolacrispin/campusflow/issues/2): **cerrado/completado**.
- Los tickets técnicos [#20](https://github.com/paolacrispin/campusflow/issues/20) y [#21](https://github.com/paolacrispin/campusflow/issues/21) contienen evidencias de esas entregas y también están cerrados.

## 1. Gestión de materias y tareas — prioridad siguiente

| Nivel | Issue | Responsable | Depende para comenzar |
| --- | --- | --- | --- |
| HU, integración | [#6 — HU-05](https://github.com/paolacrispin/campusflow/issues/6) | Líder cierra | #2 completado + contrato |
| Implementación UI | [#22 — Frontend tareas](https://github.com/paolacrispin/campusflow/issues/22) | Líder | #19 + #2 completos; mocks |
| Implementación repositorios | [#23 — Supabase tareas](https://github.com/paolacrispin/campusflow/issues/23) | Compañera | #2 completo + contrato + Supabase dev |

**Se pueden desarrollar #22 y #23 en paralelo.** No dependen del PDF #18/#3. Para cerrar #6, integrar ambos PR y pasar CRUD, validaciones y RLS con dos usuarios.

## 2. Horarios PDF y entrada manual

| Issue | Dueña del trabajo | Para comenzar | Para cerrar |
| --- | --- | --- | --- |
| [#18 — Spike PDF](https://github.com/paolacrispin/campusflow/issues/18) | Compañera | #19 completo | Evidencia técnica de extracción |
| [#3 — Parser PDF](https://github.com/paolacrispin/campusflow/issues/3) | Compañera | #18 y contrato | Parser + UI #29 integrados |
| [#29 — Selección de PDF](https://github.com/paolacrispin/campusflow/issues/29) | Líder | #19 + mocks | Integración con parser #3 |
| [#4 — Revisión visual](https://github.com/paolacrispin/campusflow/issues/4) | Líder | #19 + draft sintético | Parser #3 integrado; confirmación explícita |
| [#5 — Guardar horarios](https://github.com/paolacrispin/campusflow/issues/5) | Compañera | #2 + contrato + fixtures | Parser/revisión/persistencia, RLS e idempotencia probadas |
| [#16 — Registro manual](https://github.com/paolacrispin/campusflow/issues/16) | Líder | #19 + contrato de bloques | UI + repositorio #30 integrado |
| [#30 — Repositorio manual](https://github.com/paolacrispin/campusflow/issues/30) | Compañera | #2 + contrato de bloques | CRUD y RLS; sin dependencia del parser PDF |
| [#7 — Agenda semanal](https://github.com/paolacrispin/campusflow/issues/7) | Líder | #19 + mocks | Datos persistidos (#5/#30) visibles |

**Importante:** no bloquear el backend de horarios por una pantalla; tampoco bloquear entrada manual por el PDF.

## 3. Bloqueos, disponibilidad y recomendaciones

| Issue | Responsable principal | Para comenzar | Para cerrar |
| --- | --- | --- | --- |
| [#8 — Bloqueos de tiempo](https://github.com/paolacrispin/campusflow/issues/8) | Compañera, dominio y persistencia | #2 + contrato | UI #24 integrada y verificada |
| [#24 — UI de bloqueos](https://github.com/paolacrispin/campusflow/issues/24) | Líder | #19 + mocks | Integrar con #8 |
| [#9 — Motor de disponibilidad](https://github.com/paolacrispin/campusflow/issues/9) | Compañera | Modelos y fixtures | Integración con #5 y #8 |
| [#10 — Motor de recomendaciones](https://github.com/paolacrispin/campusflow/issues/10) | Compañera | Modelos de tarea, slots y recomendación | Tareas #6, disponibilidad #9 y UI #25 integrados |
| [#25 — UI de recomendaciones](https://github.com/paolacrispin/campusflow/issues/25) | Líder | #19 + mocks | Integrar con #10 |
| [#11 — Aceptar/rechazar](https://github.com/paolacrispin/campusflow/issues/11) | Líder, UI | Contrato + mocks | Persistencia #26 + motor #10 |
| [#26 — Persistir decisión](https://github.com/paolacrispin/campusflow/issues/26) | Compañera | Auth + contrato | Integrar con #11 |
| [#12 — Registrar minutos](https://github.com/paolacrispin/campusflow/issues/12) | Compañera, dominio y datos | Contrato de tareas | UI #27 y repositorios #23 integrados |
| [#27 — UI registrar minutos](https://github.com/paolacrispin/campusflow/issues/27) | Líder | #19 + mocks | Integrar con #12 |
| [#13 — Feedback](https://github.com/paolacrispin/campusflow/issues/13) | Líder, UI | Contrato + mocks | Persistencia #28 y flujo #11 |
| [#28 — Persistir feedback](https://github.com/paolacrispin/campusflow/issues/28) | Compañera | Auth + contrato | Integrar con #13 |

## 4. Calidad y piloto

- [#14 — CI y tests](https://github.com/paolacrispin/campusflow/issues/14): trabajo continuo; su configuración básica comenzó en #19, pero hay que agregar pruebas de nuevos módulos y RLS.
- [#17 — Navegador móvil](https://github.com/paolacrispin/campusflow/issues/17): la líder puede empezar responsive ahora; cerrar solo tras probar flujos prioritarios reales por HTTPS.
- [#15 — Piloto con estudiantes](https://github.com/paolacrispin/campusflow/issues/15): preparación temprana, ejecución tras integrar flujos principales.

## Puertas de control para el seguimiento de la compañera

Cada tarea debe registrar en su Issue: rama y PR, qué está implementado, pruebas ejecutadas con resultado, contrato que ofrece, bloqueos y siguiente paso. Puntos de revisión breves a mitad de semana y al cierre, sin confundir cantidad de commits con avance verificado.

La líder debe aprobar contratos antes del backend; y revisar PR antes de merge. **No cerrar una HU porque solo está lista su interfaz o solo está listo su repositorio.**

## Próxima transición recomendada

1. Líder: comenzar [#22](https://github.com/paolacrispin/campusflow/issues/22) desde `main`; usar `TaskItem` y un repositorio simulado con un contrato acordado.
2. Compañera: completar su prioridad activa [#18](https://github.com/paolacrispin/campusflow/issues/18) o reportar bloqueo; programar [#23](https://github.com/paolacrispin/campusflow/issues/23) como siguiente entregable de datos para no retrasar #6.
3. Integrar #22 y #23 con PRs independientes y entonces cerrar HU-05 #6 tras pruebas E2E/RLS.
