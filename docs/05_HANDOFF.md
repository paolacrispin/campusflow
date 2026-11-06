# 05 — Handoff del equipo CampusFlow (2 desarrolladoras)

> **Plan vigente de implementación:** [10_BACKLOG_DEPENDENCIES.md](10_BACKLOG_DEPENDENCIES.md). Allí están las tareas técnicas vinculadas a las historias y sus dependencias; úsalo antes de elegir el siguiente Issue. Los Issues #19 y #2 ya están completados.

## Decisiones de liderazgo
La líder técnica decide el alcance, arquitectura y criterios de aceptación. Ambas programan con agentes de IA; cada una revisa y es responsable del código que integra. La compañera **no hace frontend**.

## Responsabilidades
- **Líder:** alcance y arquitectura, bootstrap Flutter Web, pantallas de login, tareas, importación/revisión, agenda, recomendación y feedback; navegación, integración, validación móvil y piloto con usuarios.
- **Compañera:** parser de PDF UPSA, modelos y validaciones de dominio, persistencia de horarios y tareas en Supabase, RLS, cálculo de intervalos disponibles, motor determinístico de recomendaciones, registro de avances y pruebas unitarias de estos servicios.
- **Ambas:** contratos, integración, pruebas E2E y code review. Ninguna cambia el contrato ni el esquema sin revisión de la líder.

## Primeros tickets y orden
- **Líder:** [TECH-BOOTSTRAP #19](https://github.com/paolacrispin/campusflow/issues/19), luego interfaz inicial con datos ficticios según `docs/02_DATA_CONTRACTS.md`.
- **Compañera:** [SPIKE-PDF #18](https://github.com/paolacrispin/campusflow/issues/18), luego extracción/parser [HU-02 #3](https://github.com/paolacrispin/campusflow/issues/3), guardado backend [HU-04 #5](https://github.com/paolacrispin/campusflow/issues/5), motor de disponibilidad [HU-08 #9](https://github.com/paolacrispin/campusflow/issues/9) y recomendaciones [HU-09 #10](https://github.com/paolacrispin/campusflow/issues/10).
- **Líder (UI):** revisión [HU-03 #4](https://github.com/paolacrispin/campusflow/issues/4), agenda [HU-06 #7](https://github.com/paolacrispin/campusflow/issues/7), aceptar/rechazar [HU-10 #11](https://github.com/paolacrispin/campusflow/issues/11) y feedback [HU-12 #13](https://github.com/paolacrispin/campusflow/issues/13).

## Contrato de integración
Los módulos de dominio reciben datos tipados y devuelven resultados tipados sin widgets. El parser PDF no consulta Supabase: interpreta archivo y devuelve bloques + errores de validación. Los repositorios persisten los bloques confirmados. El motor de disponibilidad recibe compromisos y preferencias. El recomendador recibe intervalos y tareas y devuelve sugerencias explicadas. La líder desarrolla widgets con mocks que respeten esos contratos.

## Primer entregable de la compañera — Spike PDF
**Objetivo:** demostrar extracción de día, código, grupo, aula y horas del formato UPSA en Flutter Web, sin construir las pantallas de usuario finales.
**Aceptación:** detección de los 13 bloques del PDF de referencia local, cero clases creadas desde la página de recordatorios; documentar compatibilidad y límites. No subir PDF original, nombres, identificadores ni secretos a Git, logs, PR o agentes sin anonimizar.
**Archivos preferidos:** `lib/features/import_schedule/**`, `test/import_schedule/**`, documentación del spike. Ver `prompts/pdf_import.md`.

## Primera entrega de la líder — Bootstrap y contratos
**Objetivo:** proyecto Flutter Web reproducible, UI navegable con mocks y contratos claros.
**Aceptación:** `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build web`, con resultados reales; documentar cualquier limitación.

## Reglas de desarrollo
Trabajar desde `main` con una rama por ticket. PR pequeño a `main`, resumen de cambios, pruebas ejecutadas, limitaciones y revisión humana antes de integrar. Si se requiere cambiar base de datos, arquitectura, paquetes núcleo o modelo de recomendación, la líder aprueba primero.

## Repositorio y accesos
Repositorio: https://github.com/paolacrispin/campusflow. La colaboradora debe usar sus propios permisos. Supabase se configura con credenciales de desarrollo apropiadas; nunca poner `service_role` en Flutter Web. Documentar el procedimiento de configuración sin compartir claves.
