# DABE Student Planner — MVP universitario

**Estado:** repositorio de arranque, **NO es un MVP implementado**. Aplicación Flutter Web esquelética, motor de dominio inicial, pruebas de ejemplo y base SQL propuesta. Faltan importador PDF, integración Supabase, CRUD, UI final, piloto y despliegue.

## Objetivo del producto
Estudiantes universitarios importan horarios PDF de UPSA, registran pendientes y reciben una recomendación explicable para avanzar una tarea dentro de un espacio realista disponible. MVP para validar con personas reales en 2–4 semanas, equipo de dos desarrolladoras.

## Decisiones aprobadas para el arranque
- Líder: responsable final de **producto, alcance, arquitectura y priorización**.
- Flutter Web (mobile-first), Dart; Supabase Auth + PostgreSQL con RLS.
- Arquitectura modular, sin microservicios; motor determinístico local, probado con Dart.
- Importación **PDF digital UPSA**, un formato validado, con confirmación y edición. Sin OCR.
- Pruebas con archivos locales; **no subir PDFs reales ni datos personales** al repositorio.
- Recomendaciones bajo demanda; sin notificaciones, IA generativa ni integración universitaria en el MVP.

## Primer arranque (Flutter SDK instalado)

```bash
# Descarga/descomprime el ZIP y entra en esta carpeta
flutter --version
flutter create --platforms=web --project-name dabe_student_planner .
flutter pub get
flutter test
flutter analyze
flutter run -d chrome
```

En Windows PowerShell, los mismos comandos funcionan (Chrome/Edge instalados). `flutter create` genera la carpeta `web/` que aquí no se incluye porque no hay SDK Flutter en el entorno donde se preparó este paquete. Revisa los archivos generados antes del primer commit.

Alternativa: `scripts/bootstrap.sh` en Linux/WSL o `scripts/bootstrap.ps1` en PowerShell.

**Este paquete no fue compilado ni ejecutado con Flutter**, porque el SDK no estaba instalado en el entorno de preparación. Los tests y CI se ejecutan al instalar el SDK o publicar el repositorio.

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

## Configuración Supabase (cuando se implemente HU-01)
1. Crear proyecto de **desarrollo** en https://supabase.com/dashboard.
2. Revisar `supabase/migrations/202610300001_initial.sql` y ejecutar en SQL Editor de desarrollo, o integrar con migraciones CLI.
3. Agregar `supabase_flutter` mediante `flutter pub add supabase_flutter` cuando se vaya a implementar el módulo auth/repositorio.
4. Copiar `config.example.json` a `config.local.json` (ignorado por Git), sustituir la URL y la **clave publicable**, y ejecutar `flutter run -d chrome --dart-define-from-file=config.local.json` cuando se conecte Supabase. **Esto no es un mecanismo para ocultar secretos en Web:** dichos valores se incorporan al cliente; jamás usar `service_role` ni secretos.
5. Tras `flutter pub get` en la máquina de desarrollo, incluir `pubspec.lock` en el primer commit para reproducibilidad.
6. Verificar RLS con dos cuentas distintas y revisar políticas antes de abrir el piloto.

## Reglas de colaboración
- Ramas cortas `feat/hu-xx-descripcion`, `fix/...` y pull requests a `MASTER`.
- 1 historia → 1 contrato + criterios de aceptación + tests + PR.
- Nunca permitir a los agentes cambiar stack, esquema o contratos sin ADR aprobado por la líder.
- Integrar al menos dos veces por semana; ambas revisan los PR, líder resuelve cambios arquitectónicos.

## Primeras acciones
- **Líder:** aprobar docs 00–02; verificar acceso al GitHub privado, crear Supabase dev y Jira; implementar HU-01/HU-05/HU-08/09 en fases.
- **Compañera:** probar PDFium/pdfrx Flutter Web con PDF UPSA local anonimizando evidencias; implementar HU-02/03/04 después del spike.
- **Ambas:** evaluar resultados del spike PDF a las 48 h; decidir fallback a carga manual si falla.

> No se incluye el PDF real del estudiante, identificadores personales, tokens ni registros privados. No subirlos sin anonimizar.
