# HU-09 · Interfaz de recomendaciones (#25)

«Hoy» consulta `RecommendationService.nextForDay(day, now)` al entrar, al volver de otra pestaña o de preferencias y al pulsar «Actualizar recomendación». `day` y `now` provienen del reloj inyectado convertido a hora local. Una consulta nueva borra el resultado anterior; las respuestas tardías y las de otra sesión se descartan. La pantalla presenta el intervalo disponible completo por separado de la sesión sugerida. Un temporizador de un solo uso recalcula al terminar la sesión sugerida o cruzar medianoche; al recuperar el foco solo recalcula si la recomendación o el día ya no están vigentes. No hay polling periódico. Si una respuesta llega con una sesión ya vencida, se oculta y se ofrece actualizar sin entrar en un bucle de consultas.

## Reglas vigentes del motor (sin cambios en #25)

- Sesión sugerida de hasta **90 minutos**. Una tarea divisible puede recibir una sesión parcial; una indivisible debe caber completa y tener como máximo 90 minutos pendientes.
- Se selecciona el **primer hueco cronológico que admita una tarea viable**, que puede no ser el primer espacio libre absoluto del día.
- No se consideran tareas completadas, vencidas o sin minutos pendientes. El motor respeta la fecha límite, la duración mínima de las preferencias, las clases, los bloqueos y el buffer de disponibilidad.
- La puntuación y la elección entre tareas dentro de un hueco pertenecen al motor existente. La UI solo presenta `Recommendation.reason` y los datos devueltos; no reconstruye el motivo ni inventa una materia.
- El servicio distingue tareas ausentes, falta de huecos, falta de tarea viable, preferencias pendientes y fallos de carga. La UI conserva esa precedencia y no presenta errores internos.

## Pendientes de aprobación y límites

- La líder aprobó para el MVP el tope de 90 minutos y la exclusión de tareas indivisibles que lo superen. También ratificó el primer hueco cronológico viable. No se cambian los pesos ni el ranking; la utilidad de la política se evaluará con estudiantes durante el piloto.
- La exclusión de tareas atrasadas y las reglas de fines de semana y buffers siguen bajo validación en `docs/02_DATA_CONTRACTS.md` y `docs/06_RISKS_ADRS.md`.
- ADR-006 propone una optimización de las lecturas semanales de disponibilidad; #25 no cambia el servicio ni realiza consultas periódicas.
- Aceptar, rechazar, registrar minutos y valorar utilidad pertenecen a HU-10, HU-11 y HU-12. Consultar Hoy no persiste decisiones ni modifica tareas.
- La validación manual autenticada de HU-09 con Supabase de desarrollo fue satisfactoria según la líder durante la revisión del PR #57.
