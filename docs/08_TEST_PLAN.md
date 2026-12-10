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

## Cierre de calidad HU-13 (#14)

Validación del 10 de diciembre de 2026 sobre `866633fb0d87a60cca527c22d36cfbd322a15d56`. El [workflow de GitHub Actions](../.github/workflows/ci.yml) se activa en PR hacia `main`, push a `main` y ejecución manual. Usa la versión de `.flutter-version` (3.47.0), comprueba el lockfile, ejecuta `flutter analyze`, `flutter test` y `flutter build web`, y verifica los tres archivos de arranque antes de publicar el artefacto de compilación. [Bootstrap reproducible #20](https://github.com/paolacrispin/campusflow/pull/20) · [Ejecución verde de #79](https://github.com/paolacrispin/campusflow/actions/runs/48476141711).

La suite general registró **502 aprobadas, 22 omitidas y 0 fallidas**. Por separado se aprobaron las **15 integraciones** en Supabase local y **5 casos** con el PDF privado de referencia. Quedaron pendientes **2 casos** dependientes del PDF privado de 14 bloques. `flutter analyze`, `flutter build web` y `git diff --check` pasaron. El build conservó el aviso de fuente CupertinoIcons.

### Matriz de calidad

| Historia o área | Pruebas asociadas | Resultado en esta validación | Evidencia en GitHub y alcance |
|---|---|---|---|
| HU-01 · Autenticación | `supabase_auth_test.dart`, `adaptive_navigation_auth_test.dart`, logins de las integraciones locales | Pasaron SDK, navegación, cambios de sesión y acceso de dos usuarios con Auth local. | [#21](https://github.com/paolacrispin/campusflow/pull/21) documenta recarga, renovación y callback inválido. [#64](https://github.com/paolacrispin/campusflow/pull/64) cubre navegación y aislamiento de sesión. |
| HU-02 y HU-03 · PDF y revisión | `upsa_pdf_parser_test.dart`, `pdf_extract_test.dart`, `schedule_pdf_upload_test.dart`, `import_review_page_test.dart`, primera prueba de `campusflow_full_demo_test.dart` | Pasaron parser, PDF sintético y revisión. Los PDF privados se contabilizan aparte. | [#39](https://github.com/paolacrispin/campusflow/pull/39) registra la corrección de siglas con sufijo y de los avisos del parser. [#71](https://github.com/paolacrispin/campusflow/pull/71) registra el recorrido PDF sintético. |
| HU-04 · Guardar horario | `schedule_import_test.dart`, `schedule_import_supabase_test.dart`, `supabase/tests/hu04_apply_confirmed_import.sql` | 5 casos por API y 6 comprobaciones SQL. La misma importación no duplica el horario, conserva bloques manuales y revierte por completo un fallo durante la inserción final. | [#39](https://github.com/paolacrispin/campusflow/pull/39) y [seguimiento #14](https://github.com/paolacrispin/campusflow/issues/14#issuecomment-7071988608). La verificación SQL restaura filas completas, incluidas materias, IDs y lote anterior, y termina con `ROLLBACK`. |
| HU-05 · Materias y Tareas | `subjects_widget_test.dart`, `tasks_widget_test.dart`, `subject_repository_local_test.dart`, `task_repository_rls_test.dart`, `task_revision_repository_rls_test.dart`, `hu05_ui_local_test.dart` | Pasaron UI, CRUD, revisión, corte y aislamiento con Auth local. | [#46](https://github.com/paolacrispin/campusflow/pull/46) documenta 54 controles de RLS históricos. [#77](https://github.com/paolacrispin/campusflow/pull/77) y [#78](https://github.com/paolacrispin/campusflow/pull/78) documentan verificación API y corte. |
| HU-06 · Horario y agenda | `weekly_agenda_widget_test.dart`, `unified_agenda_widget_test.dart`, `weekly_schedule_refresh_test.dart` | Pasaron horarios, recarga, respuestas tardías y conservación del borrador. | [#45](https://github.com/paolacrispin/campusflow/pull/45) y [#68](https://github.com/paolacrispin/campusflow/pull/68). [#65](https://github.com/paolacrispin/campusflow/pull/65) reproduce y corrige clases y materias desactualizadas al volver. |
| HU-07 · Bloqueos personales | `personal_block_test.dart`, `personal_block_availability_test.dart`, `personal_block_repository_rls_test.dart` | Pasaron reglas, CRUD, persistencia y aislamiento por API local. | [#47](https://github.com/paolacrispin/campusflow/pull/47) y [#51](https://github.com/paolacrispin/campusflow/pull/51). |
| HU-08 · Disponibilidad | `availability_engine_edge_cases_test.dart`, `availability_service_test.dart`, `availability_service_dev_test.dart` | Pasaron bordes, preferencias persistidas, vigencias y aislamiento. | [#48](https://github.com/paolacrispin/campusflow/pull/48), [#52](https://github.com/paolacrispin/campusflow/pull/52) y [#56](https://github.com/paolacrispin/campusflow/pull/56). |
| HU-09 · Recomendaciones | `recommendation_engine_edge_cases_test.dart`, `recommendation_service_test.dart`, `recommendations_widget_test.dart` | Pasaron casos del motor y estados de carga, resultados y errores. | [#49](https://github.com/paolacrispin/campusflow/pull/49) y [#57](https://github.com/paolacrispin/campusflow/pull/57). |
| HU-10 · Decisiones | `recommendation_decisions_controller_test.dart`, `recommendation_decision_repository_rls_test.dart` | Pasaron decisiones, reintentos, concurrencia y aislamiento por API local. | [#72](https://github.com/paolacrispin/campusflow/pull/72) y [#79](https://github.com/paolacrispin/campusflow/pull/79) con flujo real en Chromium de desarrollo. |
| HU-11 · Sesiones | `study_progress_widget_test.dart`, `study_progress_controller_test.dart`, `study_session_repository_rls_test.dart` | Pasaron saldo atómico, carreras, recibos, finalización manual e idempotencia. | [#75](https://github.com/paolacrispin/campusflow/pull/75) y [#79](https://github.com/paolacrispin/campusflow/pull/79). |
| HU-12 · Valoraciones | `recommendation_feedback_widget_test.dart`, `recommendation_feedback_controller_test.dart`, `recommendation_feedback_repository_rls_test.dart` | Pasaron recuperación, cambios de valoración y conservación de la decisión. | [#73](https://github.com/paolacrispin/campusflow/pull/73) y [#79](https://github.com/paolacrispin/campusflow/pull/79). |
| HU-15 · Clases manuales | `manual_classes_widget_test.dart`, `manual_class_repository_rls_test.dart` | Pasaron CRUD, reimportación e intentos directos SELECT, INSERT, UPDATE y DELETE de A contra B y de B contra A. Verificación de la fila propia intacta. | [#43](https://github.com/paolacrispin/campusflow/pull/43) y [alcance histórico de #46](https://github.com/paolacrispin/campusflow/issues/14#issuecomment-7072178057). |
| Flujo integrado y base de seguridad | `campusflow_full_demo_test.dart`, `python3 scripts/test_rls.py` | Pasaron el recorrido sintético por widgets y el ensayo de ocho tablas con dos usuarios y acceso anónimo denegado. | [#71](https://github.com/paolacrispin/campusflow/pull/71) documenta el flujo integrado. [#79](https://github.com/paolacrispin/campusflow/pull/79) cubre la integración real de interacciones. El script usa PostgreSQL desechable y el stack Supabase local aporta evidencia independiente con Auth nativa. |
| HU-13 · CI e historial | Workflow PR y registro `supabase_migrations.schema_migrations` local | Las siete versiones y nombres instalados desde un Supabase limpio coinciden con los archivos de Git. | [#78](https://github.com/paolacrispin/campusflow/pull/78) documenta reconciliación en desarrollo y registro transaccional del corte. La comprobación de esta rama se limitó al stack local. |

### Las 22 omisiones en CI

| Casos | Suite o fixture | Resolución |
|---:|---|---|
| 5 | `schedule_import_supabase_test.dart` | Aprobados por API local con dos cuentas sintéticas dedicadas y las siete migraciones. |
| 4 | `task_repository_rls_test.dart`, `subject_repository_local_test.dart`, `manual_class_repository_rls_test.dart`, `hu05_ui_local_test.dart` | Aprobados por API local. Sus protecciones exigen una URL de bucle local. |
| 6 | `availability_service_dev_test.dart`, `personal_block_repository_rls_test.dart`, `recommendation_decision_repository_rls_test.dart`, `recommendation_feedback_repository_rls_test.dart`, `task_revision_repository_rls_test.dart`, `study_session_repository_rls_test.dart` | Aprobados por API local con el corte activo y cuentas sintéticas fijas donde se requieren. |
| 1 | `test/fixtures/HORARIO.pdf` en `pdf_extract_test.dart` | Aprobado localmente. La primera ejecución encontró 8 materias frente a las 7 esperadas por una aserción antigua. Se alineó con el [contrato de referencia](https://github.com/paolacrispin/campusflow/commit/43ae5a2) de 8 materias y 13 bloques. |
| 4 | `fixtures/horario_referencia.pdf` en `upsa_reference_pdf_test.dart` | Aprobados localmente con la misma copia privada que `HORARIO.pdf`, habilitada temporalmente en esta ruta. Verificaron 8 materias, 13 bloques, el grupo de sigla con sufijo, ausencia de avisos y exclusión de recordatorios. |
| 2 | `fixtures/horario_test.pdf` en extracción y revisión | PDF privado de pruebas ausente. Quedan omitidos sus dos casos de extracción y revisión. |

La fixture PDF sintética se genera en memoria con código versionado en `tool/support/agenda_fixture.dart`. Permite reproducir la selección, el parseo, la corrección y la aparición del horario en Materias y Agenda. Las aserciones sobre los documentos privados siguen asociadas a su archivo original.

### Reproducción

1. Usar Flutter 3.47.0 y ejecutar `flutter pub get --enforce-lockfile`, `flutter analyze`, `flutter test`, `flutter build web` y `git diff --check`. Sin secretos, CI usa el mismo conjunto general. La prueba PostgreSQL base se ejecuta con `python3 scripts/test_rls.py` y Docker.
2. Para integraciones, iniciar un proyecto aislado con Supabase CLI 3.1.0. En un directorio temporal, ejecutar `supabase init`, asignar nombre de proyecto y puertos libres en `supabase/config.toml`, copiar `supabase/migrations/` a ese directorio y ejecutar `supabase start`. El ensayo usó PostgreSQL 17.11.0.018, GoTrue 2.197.0 y PostgREST 16.5. Verificar en ese stack que `SELECT version, name FROM supabase_migrations.schema_migrations ORDER BY version` devuelva las siete entradas de los archivos SQL.
3. Cargar la URL de bucle local y la clave anónima del stack en `CAMPUSFLOW_TEST_SUPABASE_URL` y `CAMPUSFLOW_TEST_SUPABASE_ANON_KEY`. Fijar `CAMPUSFLOW_TEST_TASKS_CUTOVER=1` y dejar `CAMPUSFLOW_TEST_ALLOW_REMOTE` sin definir. Para disponibilidad, crear dos usuarios sintéticos confirmados y vacíos y configurar `CAMPUSFLOW_TEST_USER_A_EMAIL`, `CAMPUSFLOW_TEST_USER_A_PASSWORD` y sus equivalentes para B. Para HU-04 usar un segundo par dedicado con `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `TEST_USER_A_EMAIL`, `TEST_USER_A_PASSWORD` y equivalentes para B. La suite HU-04 histórica limpia datos sintéticos por vigencia y prefijo. Usar estos usuarios únicamente en el stack desechable para esa ejecución. Cargar los valores en el entorno sin imprimirlos.
4. Desde el repositorio ejecutar las once suites de la tabla con `flutter test --concurrency=1 test/<suite>_test.dart` o en una sola invocación con las once rutas. Ejecutar `supabase/tests/hu04_apply_confirmed_import.sql` en el contenedor local con `psql -X -v ON_ERROR_STOP=1 -f -`, pasando el archivo por stdin. Su transacción se revierte completa. Detener el stack desechable al concluir.
5. Para los PDF privados, disponer el archivo autorizado y exacto en su ruta ignorada por Git y ejecutar solo su suite local. La fixture sintética se puede verificar con `flutter test test/campusflow_full_demo_test.dart` sin configurar Supabase ni habilitar un despliegue.

El alcance de esta evidencia es el cierre de calidad y CI. El despliegue y el piloto son etapas posteriores.
