# Auditoría dinámica RLS — CampusFlow Supabase dev

Fecha: 2026-11-21. Alcance: controles técnicos de aislamiento para los Issues #6 (materias y tareas), #16 (clases manuales) y #7 (agenda). Entorno: proyecto Supabase de desarrollo, API REST/Auth, publishable key y dos sesiones Auth de cuentas sintéticas independientes. Las cuentas fueron declaradas exclusivamente de prueba por la líder; el preflight confirmó identidades Auth distintas y correspondencia con las credenciales locales. No se usó `service_role` ni una clave administrativa.

## Fuentes y método

- Evidencia primaria local: `rls_audit_manifest.local.json` (original, conservado fuera de Git y protegido con permisos `0600`). Contiene los identificadores sintéticos necesarios para rastrear la ejecución; no se reproducen aquí.
- Procedimiento de la ejecución: `rls_audit.local.py`, conservado fuera de Git junto al manifiesto. El código de ejecución fue único. Antes de escribir se comprobó que no hubiera una materia con ese código ni bloques PDF preexistentes que la RPC pudiera reemplazar en el periodo elegido, para ambos usuarios.
- La líder comunicó por separado una auditoría de SQL Editor: ocho tablas con RLS activa, políticas `auth.uid() = user_id`, `anon` sin CRUD, `authenticated` con CRUD sin bypass RLS, claves foráneas compuestas y RPC `apply_confirmed_import` instalada como `SECURITY INVOKER` con `EXECUTE` solo para `authenticated`. Es evidencia **aportada por la líder**, no una inspección administrativa ejecutada por este procedimiento.
- No se repitieron pruebas manuales de Flutter. No se aplicaron migraciones ni se modificaron políticas o código de producción.

## Ejecución y resultados remotos

El manifiesto registra **54 controles PASS, 0 FAIL**, sin incidencia. Se crearon exactamente **8 filas sintéticas**: 2 `subjects`, 2 `tasks` y 4 `schedule_blocks` (un bloque PDF y uno manual por cuenta). Se registraron además 5 IDs de inserciones cruzadas intentadas para comprobar su ausencia y cubrir una eventual limpieza. Las peticiones de actualización y borrado cruzadas apuntaron solo a IDs creados durante esta ejecución.

| Control | Resultado | Evidencia observada |
| --- | --- | --- |
| Preflight de cuentas y datos | PASS | Dos sesiones Auth distintas; código de ejecución sin colisión; ningún bloque PDF preexistente en el periodo probado para A o B. |
| Lectura propia y lectura cruzada | PASS | Las cuentas leyeron sus filas. B obtuvo cero filas por ID al consultar materia, tarea y bloque PDF de A. |
| Inserción con `user_id` ajeno | PASS | B recibió rechazo al intentar insertar materia, tarea y bloque a nombre de A. |
| Referencias cruzadas de materia | PASS | Las inserciones de tarea y bloque de B vinculadas a la materia de A se rechazaron. Actualizar esas referencias en una tarea y un bloque propios de B devolvió `23503`; ambas filas quedaron intactas. |
| Actualización y borrado ajenos | PASS | Los intentos de B sobre materia, tarea y bloque PDF de A devolvieron cero filas; A comprobó el contenido intacto después de cada intento. |
| Aislamiento de la RPC | PASS | La importación de B con el mismo código y periodo no cambió la materia, tarea ni bloque PDF de A. La llamada sin sesión fue rechazada. |
| Acceso sin sesión | PASS | Tras cerrar sesión, lecturas de las tres tablas fueron rechazadas. |
| Limpieza delimitada | PASS | Las 8 filas creadas se eliminaron por ID y propietario, en orden bloques → tareas → materias. El manifiesto registra 0 errores de limpieza. Una lectura autenticada independiente posterior confirmó ausentes los 8 IDs creados y los 5 IDs de inserción intentada. |

## Límites y riesgo residual

- Los intentos cruzados directos sobre `schedule_blocks` se hicieron contra el bloque PDF de A. El bloque manual fue creado y limpiado, pero no tuvo una consulta, actualización y eliminación cruzadas independientes. La auditoría SQL aportada indica que ambos orígenes usan la misma política de tabla; no se presenta esto como una prueba dinámica específica del bloque manual.
- La prueba cruzada fue de B contra A. No se ejecutó la dirección inversa A contra B. Las políticas SQL son simétricas según la revisión de la líder, pero esa dirección no tiene evidencia dinámica en esta ejecución.
- No se probó concurrencia, atomicidad ante fallo de la RPC ni persistencia entre reinicios de sesión en este procedimiento. Las pruebas manuales funcionales fueron realizadas por la líder y no se repitieron.
- No existe `supabase_migrations.schema_migrations` en dev según la revisión de SQL Editor de la líder. Los objetos instalados fueron comprobados por ella, pero no hay historial de versiones que permita atribuirlos formalmente a una migración aplicada.

## Estado final y protección de evidencia

La verificación posterior halló **cero filas de la ejecución** entre los 8 IDs creados y los 5 IDs intentados. No se modificaron ni borraron registros preexistentes. El manifiesto original se conserva localmente con permisos `0600`; este informe omite correos, contraseñas, tokens, claves, IDs Auth y UUID de filas. El archivo local de credenciales fue eliminado tras verificar que el informe quedó guardado.
