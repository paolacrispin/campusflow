# TECH-BOOTSTRAP (#19): evidencia y limites

## Estado local verificado

- Entorno: Ubuntu WSL, Flutter 3.47.0 (tag oficial, revision 4cf24164269a5ebf0c16a028a00727d0e77bbb05), Dart 3.13.0.
- Generacion inicial: `flutter create --platforms=web --project-name dabe_student_planner .`. Se conserva el nombre del paquete y el codigo existente.
- `flutter pub get --enforce-lockfile`: correcto.
- `flutter analyze`: sin problemas.
- `flutter test`: 6 pruebas aprobadas (disponibilidad, recomendaciones y smoke de widget).
- `flutter build web`: correcto; dry run de Wasm correcto, salida JavaScript.
- `bash scripts/bootstrap.sh`, invocado desde `/tmp`: correcto, incluidos los checks anteriores y la presencia de `index.html`, `main.dart.js` y `flutter_bootstrap.js` no vacios.
- Script PowerShell: sintaxis validada con el parser de PowerShell; ejecucion completa en Windows pendiente (no hay SDK Flutter Windows instalado).
- `git diff --check` y `bash -n scripts/bootstrap.sh`: correctos.

## Archivos y decisiones

Se versionan `web/`, `.metadata`, `pubspec.lock` y `.flutter-version`. Se actualizan CI, scripts de arranque, exclusiones generadas del analizador, README y la referencia de rama principal en AGENTS. No hay cambios a contratos, dominio, SQL ni dependencias declaradas.

CI lee la version desde `.flutter-version`, instala la etiqueta oficial de Git (el archivo de descarga devolvio HTTP 404 en este entorno), analiza, prueba, compila y sube `campusflow-web`. Se ejecuta en PR a `main`, push a `main` o manualmente. Nunca regenera el scaffold ni despliega.

## Limites

- La app sigue siendo un esqueleto: no se implementan auth, Supabase, importador PDF ni otras historias.
- El build emite un aviso sobre la fuente opcional CupertinoIcons; no se agrega una dependencia sin uso para ocultarlo. MaterialIcons esta presente y las pruebas pasan.
- No se verifico interaccion manual en navegador ni dispositivos moviles; corresponde a las historias funcionales.
- La ejecucion de CI en el PR se verifica aparte. El evento push a `main` solo podra verificarse despues de integrar; no se afirma que haya ocurrido.
