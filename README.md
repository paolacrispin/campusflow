# DABE Student Planner — MVP universitario

**Estado:** repositorio de arranque, **NO es un MVP implementado**. Aplicación Flutter Web esquelética, motor de dominio inicial, pruebas de ejemplo y base SQL propuesta. HU-01 incorpora registro e inicio de sesión con Supabase Auth. Faltan importador PDF, persistencia académica, CRUD, UI final, piloto y despliegue.

## Objetivo del producto
Estudiantes universitarios importan horarios PDF de UPSA, registran pendientes y reciben una recomendación explicable para avanzar una tarea dentro de un espacio realista disponible. MVP para validar con personas reales en 2–4 semanas, equipo de dos desarrolladoras.

## Decisiones aprobadas para el arranque
- Líder: responsable final de **producto, alcance, arquitectura y priorización**.
- Flutter Web (mobile-first), Dart; Supabase Auth + PostgreSQL con RLS.
- Arquitectura modular, sin microservicios; motor determinístico local, probado con Dart.
- Importación **PDF digital UPSA**, un formato validado, con confirmación y edición. Sin OCR.
- Pruebas con archivos locales; **no subir PDFs reales ni datos personales** al repositorio.
- Recomendaciones bajo demanda; sin notificaciones, IA generativa ni integración universitaria en el MVP.

## Primer arranque reproducible

Requisitos: Git, Flutter **3.47.0 stable** (incluye Dart; version fijada en `.flutter-version`, utilizada tambien por CI) y Chrome o Edge para abrir la app. En Linux/WSL se necesita tambien Python 3 para el script de verificacion. Instala el SDK desde el [archivo oficial de Flutter](https://docs.flutter.dev/install/archive) y agrega su carpeta `bin` al `PATH`. Si el archivo de descarga no esta disponible, instala la etiqueta oficial (este es tambien el metodo de CI):

```bash
git clone --depth 1 --branch 3.47.0 https://github.com/flutter/flutter.git ../flutter-sdk
export PATH="$(cd ../flutter-sdk/bin && pwd):$PATH"
flutter --version
```


```bash
git clone git@github.com:paolacrispin/campusflow.git
cd campusflow
flutter --version
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build web
flutter run -d chrome
```

El nombre del paquete Dart sigue siendo `dabe_student_planner` para conservar los imports existentes. **No ejecutar `flutter create` en un clon normal**: `web/`, `.metadata` y `pubspec.lock` ya estan versionados.

En WSL sin Chrome para Linux, inicia el servidor y abre la URL desde el navegador de Windows:

```bash
flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080
# Abrir http://localhost:8080 en Windows
```

Para ejecutar todas las verificaciones: `bash scripts/bootstrap.sh` en Linux/WSL o `./scripts/bootstrap.ps1` en PowerShell con Flutter para Windows. Ambos scripts se pueden invocar desde cualquier carpeta y comprueban la version del SDK.

La compilacion se genera en `build/web/` (ignorado por Git). CI ejecuta los mismos checks en PR hacia `main` y pushes a `main`, sin regenerar el proyecto; conserva el build como artefacto `campusflow-web` durante 7 dias. No despliega la aplicacion.

## Documentos para las dos desarrolladoras
1. [`docs/00_MVP_SCOPE.md`](docs/00_MVP_SCOPE.md): funcionalidades, exclusiones, criterios de éxito.
2. [`docs/01_ARCHITECTURE.md`](docs/01_ARCHITECTURE.md): componentes, límites y decisiones.
3. [`docs/02_DATA_CONTRACTS.md`](docs/02_DATA_CONTRACTS.md): estructuras para implementar en paralelo.
4. [`docs/03_PDF_UPSA_IMPORT.md`](docs/03_PDF_UPSA_IMPORT.md): estrategia de importación y caso real sin datos personales.
5. [`docs/04_PLAN_4_WEEKS.md`](docs/04_PLAN_4_WEEKS.md): dependencias y reparto.
6. [`docs/05_HANDOFF.md`](docs/05_HANDOFF.md): guía concreta para empezar y coordinarse.
7. [`docs/06_RISKS_ADRS.md`](docs/06_RISKS_ADRS.md): decisiones y riesgos abiertos.
8. [`docs/07_GITHUB_JIRA_SETUP.md`](docs/07_GITHUB_JIRA_SETUP.md): publicación en GitHub y Jira.
9. [`docs/08_TEST_PLAN.md`](docs/08_TEST_PLAN.md): calidad y aceptación.
10. [`AGENTS.md`](AGENTS.md): reglas obligatorias para agentes de programación.

## Estructura relevante

```text
lib/                        Flutter UI inicial + motor de dominio
supabase/migrations/         Esquema SQL inicial + RLS (a revisar antes de aplicar)
test/                       Pruebas unitarias de dominio y smoke UI
fixtures/                   Solo datos sintéticos
backlog/jira_stories.csv     Historias preparadas para importar/mapear en Jira
prompts/                    Tareas iniciales de agentes
.github/workflows/ci.yml    Analizar, testear y compilar Flutter Web
```

## Configuración Supabase (HU-01)

La app requiere un proyecto Supabase de **desarrollo**; sin configuración muestra un aviso y no permite entrar a la agenda.

1. Crear el proyecto de desarrollo y habilitar Email/Password en Auth. Mantener la confirmación de correo activada.
2. Configurar Site URL y Redirect URLs de Auth con el origen local, por ejemplo `http://localhost:8080/`. Para otro entorno, configurar su URL HTTPS explícita.
3. Revisar y aplicar `supabase/migrations/202610300001_initial.sql` únicamente en una base nueva de desarrollo. Esta historia no aplica migraciones remotas.
4. Copiar `config.example.json` a `config.local.json` (ignorado por Git) y sustituir `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY`. Se acepta la clave `sb_publishable_...`; no usar claves secretas ni `service_role`. Estos valores se incorporan al cliente web.
5. Ejecutar:

```bash
flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080 --dart-define-from-file=config.local.json
# Abrir http://localhost:8080
```

Crear una cuenta, confirmar el correo y luego ingresar. La sesión se conserva al recargar en el mismo navegador y origen. «Cerrar sesión» elimina la sesión local; en equipos compartidos se debe salir al terminar. Si Auth tiene desactivada la confirmación, una sesión devuelta al registrarse abre la app directamente.

Para compilar con la configuración de desarrollo: `flutter build web --dart-define-from-file=config.local.json`. El build de CI comprueba compilación sin credenciales y muestra el aviso de configuración si se sirve tal cual.

Pruebas: `flutter test` incluye validaciones de UI y persistencia del SDK con HTTP/almacenamiento simulados. `python3 scripts/test_rls.py` requiere Docker y prueba CRUD propio, denegación cruzada y denegación anónima de las ocho tablas en un contenedor PostgreSQL desechable, sin conectarse a Supabase. `scripts/test_auth_reload.cjs` agrega una regresión de navegador para recarga, enlace de confirmación inválido, cierre y renovación de sesión con datos sintéticos; requiere Node/Playwright en el entorno de pruebas. Ver [`docs/10_AUTH_VALIDATION.md`](docs/10_AUTH_VALIDATION.md) para comandos, evidencia y límites.

## Reglas de colaboración
- Ramas cortas `feat/hu-xx-descripcion`, `fix/...` y pull requests a `main`.
- 1 historia → 1 contrato + criterios de aceptación + tests + PR.
- Nunca permitir a los agentes cambiar stack, esquema o contratos sin ADR aprobado por la líder.
- Integrar al menos dos veces por semana; ambas revisan los PR, líder resuelve cambios arquitectónicos.

## Primeras acciones
- **Líder:** aprobar docs 00–02; verificar acceso al GitHub privado, crear Supabase dev y Jira; implementar HU-01/HU-05/HU-08/09 en fases.
- **Compañera:** probar PDFium/pdfrx Flutter Web con PDF UPSA local anonimizando evidencias; implementar HU-02/03/04 después del spike.
- **Ambas:** evaluar resultados del spike PDF a las 48 h; decidir fallback a carga manual si falla.

> No se incluye el PDF real del estudiante, identificadores personales, tokens ni registros privados. No subirlos sin anonimizar.
