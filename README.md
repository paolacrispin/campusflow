# CampusFlow — MVP universitario

CampusFlow ayuda a estudiantes de la UPSA a organizar su horario y sus tareas, encontrar un espacio de estudio y decidir qué avanzar. La aplicación usa Flutter Web y Supabase Auth con PostgreSQL y políticas RLS para aislar los datos por usuario. El motor de recomendaciones se ejecuta en Dart en el navegador.

## Estado del MVP

- Registro e inicio de sesión con Supabase Auth y recuperación de la sesión al recargar.
- Importación de horarios PDF digitales de la plantilla UPSA probada, con revisión y confirmación antes de guardar. La agenda incluye clases manuales, bloqueos personales y preferencias de estudio.
- Gestión de materias y tareas. Las ediciones de tareas usan RPC con revisión de servidor y la eliminación conserva el historial.
- La vista Hoy calcula franjas libres y presenta recomendaciones explicadas. El usuario puede aceptar o rechazar, registrar minutos de estudio y valorar la recomendación. Registrar minutos actualiza el saldo y la finalización de la tarea sigue siendo manual.

El flujo está integrado en desarrollo. Hay un [Preview HTTPS protegido de Vercel Hobby](https://campusflow-aiaqpr6ip-paolacrispins-projects.vercel.app) conectado a `campusflow-dev` para validar con cuentas sintéticas. Quedan pendientes las pruebas físicas en Android Chrome e iOS Safari del [#17](https://github.com/paolacrispin/campusflow/issues/17). El piloto con estudiantes sigue deshabilitado.

## Ejecutar en desarrollo

Usa Git, Flutter **3.47.0 stable** según [`.flutter-version`](.flutter-version) y un navegador compatible. Instala el SDK desde el [archivo oficial de Flutter](https://docs.flutter.dev/install/archive) o usa su etiqueta oficial, el mismo método que emplea CI.

```bash
git clone --depth 1 --branch 3.47.0 https://github.com/flutter/flutter.git ../flutter-sdk
export PATH="$(cd ../flutter-sdk/bin && pwd):$PATH"
flutter --version
```

Con acceso al repositorio privado, clona el proyecto e instala las dependencias.

```bash
git clone git@github.com:paolacrispin/campusflow.git
cd campusflow
flutter pub get --enforce-lockfile
cp config.example.json config.local.json
```

Completa `config.local.json` con `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY` del entorno de desarrollo autorizado. El archivo está ignorado por Git. Usa únicamente valores públicos que puedan incorporarse al navegador. Para levantar una instancia local desechable, sigue el [procedimiento de pruebas](docs/08_TEST_PLAN.md#reproducción), que aplica las siete migraciones versionadas.

```bash
flutter run -d chrome --dart-define-from-file=config.local.json
```

En WSL, puedes abrir la aplicación en el navegador de Windows.

```bash
flutter run -d web-server --web-hostname localhost --web-port 8080 --dart-define-from-file=config.local.json
# Abrir http://localhost:8080 en Windows.
```

Para probar la confirmación por correo, incluye el origen exacto de la app en las URLs de redirección del entorno de Auth autorizado. El nombre del paquete Dart es `dabe_student_planner`. El repositorio ya incluye `web/`, `.metadata` y `pubspec.lock`.

## Calidad y publicación

```bash
flutter analyze
flutter test
flutter build web
git diff --check
```

Los scripts `bash scripts/bootstrap.sh` en Linux o WSL y `./scripts/bootstrap.ps1` en PowerShell verifican la versión del SDK y ejecutan los checks reproducibles. [GitHub Actions](.github/workflows/ci.yml) valida PR hacia `main` y pushes a `main`. Conserva el build sin configuración de Supabase como artefacto `campusflow-web` durante siete días. Consulta los resultados, las omisiones justificadas y las pruebas de integración en el [plan de calidad](docs/08_TEST_PLAN.md).

La publicación en Vercel es manual mediante CLI. [`vercel.json`](vercel.json) desactiva los despliegues automáticos de Git para todas las ramas, incluida `main`. La [guía de despliegue y recuperación](docs/17_VERCEL_DEPLOYMENT.md) describe cómo compilar con la configuración pública de desarrollo, subir el artefacto como Preview protegido y registrar las pruebas móviles.

## Documentación y colaboración

- [Alcance del MVP](docs/00_MVP_SCOPE.md), [arquitectura](docs/01_ARCHITECTURE.md) y [contratos de datos](docs/02_DATA_CONTRACTS.md).
- [Importación PDF de UPSA](docs/03_PDF_UPSA_IMPORT.md), [decisiones y riesgos](docs/06_RISKS_ADRS.md) y [validación de autenticación](docs/10_AUTH_VALIDATION.md).
- [Interacciones de estudio y corte de permisos de Tareas](docs/11_STUDY_INTERACTIONS.md) y [auditoría de experiencia de uso](docs/16_UI_UX_AUDIT.md).

Cada historia se desarrolla en su rama y se revisa en un PR hacia `main`. Los cambios de arquitectura, esquema y contratos requieren revisión de la líder. Usa fixtures sintéticas y conserva fuera de Git los PDF reales, credenciales, datos personales y registros privados. Las reglas del repositorio figuran en [`AGENTS.md`](AGENTS.md).
