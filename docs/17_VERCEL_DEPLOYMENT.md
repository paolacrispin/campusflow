# 17 — Publicación de CampusFlow en Vercel Hobby

El despliegue recomendado para validar [#17 · Navegador móvil](https://github.com/paolacrispin/campusflow/issues/17) es un **Preview protegido**, publicado por la líder desde un artefacto local. El repositorio GitHub es privado y pertenece a una cuenta personal. El plan Hobby admite el uso personal no comercial, pero limita la colaboración en repositorios privados. Con importación Git, el autor del commit debe corresponder a quien posee el proyecto Hobby. Publicar el artefacto desde la CLI evita depender de ese vínculo para desplegar commits de la compañera. [Plan Hobby](https://vercel.com/docs/plans/hobby) · [Restricciones de colaboración](https://vercel.com/docs/deployments/troubleshoot-project-collaboration).

## Acceso a Vercel y preparación del proyecto

1. En WSL, con Node.js 24 instalado para Linux, comprobar `node -p process.platform` y `command -v npx`. Si aparece una advertencia de CMD.EXE sobre rutas UNC, `npx` está usando la instalación de Windows. Las sesiones de la CLI y las rutas del artefacto dependen del sistema donde se ejecuta. Para los comandos de esta guía, usar Node y npm de Linux. Ejecutar `npx --yes vercel@59.16.0 login` y completar el inicio de sesión en el navegador. Confirmar con `npx --yes vercel@59.16.0 whoami`. La sesión queda en el equipo. Introducir códigos de autorización únicamente en el flujo oficial. [Inicio de sesión en la CLI](https://vercel.com/docs/cli/login).
2. En el espacio personal Hobby, crear un proyecto vacío mediante `npx --yes vercel@59.16.0 project add campusflow` o seleccionar el proyecto Hobby ya acordado. Para un proyecto nuevo que solo reciba artefactos, dejar Git desconectado. Si el proyecto ya está vinculado, revisar el vínculo y los despliegues existentes antes de cambiarlo. La publicación del artefacto usa la CLI sin depender de que Git construya otro despliegue.
3. En **Security → Deployment Protection**, activar **Vercel Authentication → All Deployments** antes de subir el artefacto. Vercel ofrece esta opción gratuita también en Hobby. Si se usa **Standard Protection**, la protección cubre el Preview, mientras que el dominio de producción queda público. Para esta validación, usar únicamente la URL generada de Preview, sin excepciones públicas. Confirmar en una ventana privada que un visitante sin sesión llega al acceso de Vercel y que la app abre solo tras autenticarse. Mantener el acceso restringido a la líder y usar solo cuentas sintéticas dentro de la aplicación. [Disponibilidad en Hobby](https://vercel.com/changelog/protect-production-deployments-for-free-on-every-plan).

## Configuración pública de Supabase

El script requiere `SUPABASE_URL` con el origen HTTPS base del proyecto aprobado y `SUPABASE_PUBLISHABLE_KEY` con su clave publicable. Los dos valores se incrustan mediante `--dart-define-from-file` durante la compilación. Cualquier cambio de entorno requiere reconstruir el artefacto. El script rechaza las claves secretas y JWT con rol distinto de `anon`. Con una clave legada, también contrasta la referencia del JWT con la URL. Las contraseñas de cuentas de prueba quedan fuera del build.

Para el Preview interno usar el Supabase de pruebas aprobado. En Supabase Dashboard, revisar **Authentication → URL Configuration**. Para confirmación de correo, añadir la URL exacta de la raíz del Preview a **Redirect URLs**. El cliente deriva esa URL del navegador, sin query ni fragmento. Mantener el **Site URL** del entorno compartido hasta acordar un cambio. Evitar comodines amplios para `vercel.app`. [URLs de redirección de Supabase Auth](https://supabase.com/docs/guides/auth/redirect-urls).

Para Git integrado, cargar las dos variables únicamente en el entorno **Preview** mientras dure la validación interna. Esa opción requiere revisar el autor y la protección antes de conectar Git. Usar Node.js 24 y el preset **Other**, con la configuración versionada de [Vercel](../vercel.json). La rama de preparación excluye el despliegue automático por Git en `vercel.json` para que abrir el PR conserve el Preview publicado por CLI. La publicación de producción y la configuración de sus variables corresponden al entorno acordado para el piloto.

## Publicar el artefacto compilado

1. Elegir un SHA con `flutter-ci` aprobado y comprobar que el checkout esté limpio. El workflow existente valida análisis, pruebas y build. Su artefacto `campusflow-web` de CI se compila sin los valores del entorno, así que la entrega a Vercel se reconstruye desde el mismo SHA con [el script de empaquetado](../scripts/build_vercel_web.sh), que respeta `.flutter-version` y el lockfile.
2. En la terminal, cargar la URL y la clave publicable del proyecto aprobado. Se puede usar `read -r -s` para escribir la clave sin eco y exportar después ambas variables. Preparar un directorio externo a Git y vincularlo al proyecto con protección ya activada. Elegir el espacio personal Hobby indicado por la CLI.

```bash
stage=$(mktemp -d)
bash scripts/build_vercel_web.sh "$stage"
npx --yes vercel@59.16.0 link --cwd "$stage" --project campusflow
npx --yes vercel@59.16.0 deploy --cwd "$stage" --prebuilt --target=preview --archive=tgz
```

3. Confirmar en el Dashboard que el despliegue está en **Preview** y anotar el SHA, la referencia Supabase, la URL y el identificador. Esta ruta sube `.vercel/output/static` y la configuración de [Build Output API](https://vercel.com/docs/build-output-api/configuration), con las mismas reglas que la opción Git. El directorio externo excluye el repositorio y sus archivos locales. [Publicación precompilada](https://vercel.com/docs/cli/deploy#prebuilt).

## Caché, rutas y criterios del #17

Las vistas **Hoy**, **Tareas**, **Agenda** y **Materias** se navegan dentro de Flutter desde la raíz. La raíz con parámetros de Auth carga la misma app. Una ruta inexistente como `/tareas` o un recurso ausente devuelve un 404 real. El servidor aplica `Cache-Control: public, max-age=0, must-revalidate` a los nombres de archivos reutilizados por Flutter y `Referrer-Policy: no-referrer` para evitar propagar la URL de regreso de Auth. El empaquetado conserva el tratamiento de service worker del SDK fijado y no instala un service worker propio. [Caché y service workers en Flutter Web](https://docs.flutter.dev/platform-integration/web/faq).

En el Preview protegido, desde el navegador autenticado en Vercel:

- Inspeccionar el certificado HTTPS y los encabezados de `/`, `/flutter_bootstrap.js`, `/main.dart.js` y `/flutter_service_worker.js` si existe. Buscar la política de revalidación y comprobar que un asset inexistente responde 404. Recargar desde una pestaña abierta antes de un nuevo Preview y verificar la versión correspondiente a la URL probada.
- En Android Chrome e iOS Safari físicos, verificar inicio de sesión, navegación, teclado, campos y mensajes a escala pequeña. Registrar dispositivo, versión del navegador y resultado. Probar rutas de regreso del navegador y restauración de sesión al recargar.
- Con las cuentas sintéticas del entorno autorizado, comprobar login, CRUD de Tareas mediante RPC, importación de un PDF sintético (revisión, confirmación y agenda), recomendaciones y registro de avance. Verificar errores visibles, cierre de sesión y aislamiento de datos al cambiar de cuenta. Limpiar los registros del ensayo por ID.
- Mantener [#17](https://github.com/paolacrispin/campusflow/issues/17) abierto hasta registrar HTTPS de Vercel y pruebas en dispositivos físicos. El acceso a estudiantes queda para una decisión separada sobre entorno de piloto, registro de usuarios, consentimiento y condiciones de uso.

### Matriz de pruebas en dispositivos físicos

Usar una fila por navegador y ejecución. Anotar la fecha local, el modelo, la versión del sistema y la versión del navegador. En Safari, si la interfaz no muestra una versión separada, registrar la versión exacta de iOS. En el resultado, indicar qué casos pasaron, fallaron o quedaron sin ejecutar. Para cada incidencia, incluir el caso, los pasos y el resultado observado sin datos personales ni credenciales.

| Navegador | Dispositivo y versión del sistema | Versión del navegador | Fecha (AAAA-MM-DD) | Resultado por caso | Incidencias |
| --- | --- | --- | --- | --- | --- |
| Android Chrome | Por registrar | Por registrar | Por registrar | Pendiente | Por registrar |
| iOS Safari | Por registrar | Por registrar | Por registrar | Pendiente | Por registrar |

- **Acceso y recarga.** Abrir el Preview por HTTPS, iniciar sesión en Vercel y luego en CampusFlow con una cuenta sintética. Recargar y comprobar la restauración de la sesión de la app. Cerrar sesión y verificar el aislamiento al entrar con la segunda cuenta sintética.
- **Navegación y formularios.** Recorrer Hoy, Tareas, Agenda y Materias. Probar el botón Atrás, el teclado, los campos, el desplazamiento y los mensajes en una pantalla pequeña.
- **Flujos prioritarios.** Crear, editar, completar y eliminar una tarea de prueba. Importar un PDF sintético, revisar y confirmar el horario. Probar recomendaciones y registro de avance. Limpiar exclusivamente los registros generados en la ejecución.

## Recuperación

Para un Preview defectuoso, volver a la URL de un Preview protegido conocido o reconstruir su SHA con la configuración pública equivalente. Conservar un artefacto posterior al corte de permisos de Tareas que siga usando las RPC con revisión. Comprobar de nuevo encabezados, una recarga, login y CRUD antes de dar la recuperación por terminada.

Si hubiera publicación de producción autorizada más adelante, Hobby permite revertir solo al despliegue de producción inmediatamente anterior. En una recuperación de producción autorizada, ejecutar `npx --yes vercel@59.16.0 rollback URL_DEL_DESPLIEGUE_PRODUCTIVO_ANTERIOR` desde el proyecto vinculado y comprobar a qué despliegue apunta el dominio. Para una versión más antigua, reconstruir su SHA compatible y validarlo como Preview antes de promover. Conservar las restricciones de Supabase durante la recuperación. [Rollback en Vercel](https://vercel.com/docs/instant-rollback).

## Evidencia de preparación

- Repositorio privado y CI base aprobado sobre `60d115a5bd8aaf32627ebdeea921087fa236517e`. [GitHub Actions](https://github.com/paolacrispin/campusflow/actions/runs/48564523730).
- Build con los valores públicos de desarrollo. Se verificaron los archivos de arranque, la inclusión de la configuración en el bundle y la equivalencia de reglas para Git y Build Output API. El marcador local `.last_build_id` se excluye del artefacto.
- `flutter analyze` sin incidencias, `flutter test` con 502 aprobadas y 22 omitidas, y `git diff --check` aprobado. HTTPS en bucle local con Chromium a 390 × 844 y Auth simulado. Se comprobaron acceso, Hoy, Tareas, Agenda, Materias, recarga, encabezados, respuesta 304 condicional, raíz con query de Auth y 404. Esta prueba utiliza un servidor local con las reglas del artefacto.
- Se publicó por CLI el artefacto de `1ad07e58a32d96714dacf44ddfbd8471ab74eaa3`, compilado para `campusflow-dev` (`vwtomopwiwgfbpoufhtg`). Vercel registró el Preview como `READY` con el identificador `dpl_69pC2afUJTkUNwL496LdnY6USqmV`. [Preview protegido](https://campusflow-aiaqpr6ip-paolacrispins-projects.vercel.app).
- El proyecto Hobby ya estaba vinculado al repositorio privado. Se activó **All Deployments** sin cambiar ese vínculo ni el despliegue que recibía tráfico de producción. Por HTTPS, las solicitudes sin sesión a la raíz, a la raíz con query, a dos archivos JavaScript y a `/tareas` recibieron un 302 hacia la autenticación de Vercel. También se comprobó la redirección en los dominios del despliegue de producción preexistente.
- **CDN autenticado, 2026-12-10.** Se usó una sesión CLI autorizada con un token OIDC efímero del mismo proyecto. Los 44 archivos respondieron `200` y su SHA-256 coincidió con el artefacto local. Todos devolvieron `Cache-Control: public, max-age=0, must-revalidate` y `Referrer-Policy: no-referrer`. Las solicitudes condicionales devolvieron `304` en la raíz, el bootstrap, el bundle, CanvasKit WASM, una fuente y el archivo de service worker del SDK.
- La raíz con query de Auth devolvió el mismo HTML que `/`. `/tareas`, un JavaScript inexistente, `/.env` y `/.last_build_id` devolvieron `404` con sesión autorizada. La raíz y el bundle redirigieron a Vercel sin sesión. El bundle servido incluye exclusivamente la referencia de `campusflow-dev`. [Acceso OIDC a Previews protegidos](https://vercel.com/docs/deployment-protection/methods-to-bypass-deployment-protection/trusted-sources).
- Chromium de escritorio cargó la pantalla de acceso de Flutter y volvió a mostrarla tras recargar por HTTPS. Se verificó la entrega del bundle en ambas navegaciones. La caché se verificó por separado con las solicitudes condicionales al CDN.
- Quedan pendientes los flujos con cuentas sintéticas en Android Chrome e iOS Safari físicos. Los resultados locales con Auth simulado no acreditan esos recorridos.
