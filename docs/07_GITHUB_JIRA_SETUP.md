# 07 — Colaboración en GitHub y organización en Jira

Repositorio oficial **privado**: `paolacrispin/campusflow`. La rama predeterminada actual es `MASTER`. **No crear otro repositorio.**

## Flujo GitHub
1. Revisar y fusionar el PR inicial de arranque a `MASTER` después de verificar los archivos y checks.
2. Clonar `https://github.com/paolacrispin/campusflow.git`.
3. Ejecutar `flutter create --platforms=web --project-name dabe_student_planner .` una sola vez en una rama de bootstrap, dado que el starter no contiene el runner `web/` generado por Flutter.
4. Ejecutar `flutter pub get`, `flutter analyze`, `flutter test` y `flutter build web`; subir los archivos generados requeridos y `pubspec.lock` mediante un PR.
5. Crear ramas cortas por historia (`feat/hu-02-pdf-import`), abrir pull request contra `MASTER`, solicitar revisión humana y aprobar cambios arquitectónicos únicamente por la líder.
6. Invitar a la compañera como colaboradora desde Settings → Collaborators → Add people.
7. Considerar configurar protección de rama para `MASTER` con PR y checks, según los controles disponibles en el plan.

No hacer force push, no subir datos de estudiantes ni PDF real (un tachado visual no elimina necesariamente la capa de texto), ni almacenar credenciales.

## Jira
`backlog/jira_stories.csv` es un insumo orientativo (Summary, Issue Type, Description, Priority, Labels), no una importación ejecutada. Crear proyecto Kanban, épicas E01–E06 y mapear campos; los labels `e01`...`e06` permiten clasificar.

Épicas: E01 plataforma/autenticación; E02 importación UPSA; E03 materias/tareas; E04 agenda/disponibilidad; E05 recomendaciones/avance; E06 calidad/piloto.

Tablero: `Por hacer → En progreso → En revisión → Terminado`. Cada PR referencia la historia, pero Jira asigna los IDs reales: no inventarlos.
