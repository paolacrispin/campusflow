# HU-01 (#2): autenticación y evidencia

## Implementación

- Registro e ingreso por correo/contraseña, validación de formulario y bloqueo de envíos mientras hay una solicitud.
- Mensaje de confirmación cuando el registro no devuelve sesión; ingreso inmediato si el proyecto devuelve sesión.
- SDK `supabase_flutter` 2.18.3, persistencia y renovación de sesión predeterminadas. No se guardan contraseñas ni tokens en código propio.
- Agenda accesible solo con sesión vigente; cierre de sesión local, renovación fallida sin sesión vigente y cambio de usuario retiran/recrean la vista privada.
- Configuración por `--dart-define-from-file`, sin credenciales versionadas. Ausencia de configuración o error inicial muestra un aviso sin detalles internos.
- Contrato de autenticación puro y adaptador en data; UI no accede a SQL. No cambia el esquema ni los modelos académicos.

## Verificación local real

Entorno: Ubuntu WSL, Flutter 3.47.0, Dart 3.13.0.

- `flutter analyze`: sin problemas.
- `flutter test`: 13 pruebas aprobadas (5 dominio, 7 widgets auth, 1 integración del SDK con HTTP simulado y almacenamiento SharedPreferences de prueba).
- La prueba del SDK registra sin sesión, ingresa, persiste, reinicializa el SDK, restaura el usuario, cierra sesión, verifica borrado y comprueba errores seguros. No contacta un servidor Supabase.
- `python3 scripts/test_rls.py`: aprobado en PostgreSQL 17 aislado. Dos usuarios prueban las ocho tablas: CRUD propio permitido; lectura, modificación, borrado e inserción con dueño ajeno rechazados; cambio de propietario y lectura anónima rechazados. Usa el SQL de la migración real y un auth.uid() de prueba basado en el claim de sesión. No prueba firma JWT ni el servicio Auth.
- `flutter build web`: correcto; mantiene el aviso previo de fuente CupertinoIcons opcional. CI se verifica en el PR.

## Corrección de recarga de sesión

Se reprodujo con una sesión válida en localStorage y `?code=synthetic-consumed-code` en la URL. El SDK emite un error al procesar el enlace de confirmación inválido; conserva la sesión válida. Antes, `AuthGate` reaccionaba a cualquier error mostrando el formulario, aunque el usuario continuara autenticado en el SDK. Ahora vuelve a consultar `repository.currentUser`, que solo expone sesiones no expiradas. No se elimina ni se copia almacenamiento de credenciales, ni se omite la comprobación de vigencia.

- Prueba de widget nueva: el error de confirmación conserva una sesión vigente; el cierre posterior devuelve al formulario.
- Se mantiene la prueba que retira la vista privada si el repositorio ya no tiene una sesión vigente.
- `scripts/test_auth_reload.cjs`: 5 escenarios aprobados en Edge headless, en un contexto aislado con sesiones sintéticas y todas las peticiones Supabase interceptadas: recarga normal; enlace de confirmación inválido; cierre y recarga; renovación de token vencido; rechazo de refresh sin acceso privado. El escenario del enlace fallaba antes del cambio (`private=0`, sesión almacenada presente) y pasa después.
- La usuaria confirmó ingreso real y, tras la corrección, persistencia al recargar en su navegador. No se accedió a su contraseña ni al contenido de su sesión.

Para repetir la prueba de navegador se necesita Node y Playwright instalados en el entorno de pruebas (no son dependencias de la app). Iniciar la app con la configuración local, configurar `AUTH_TEST_PROJECT_REF` con la referencia del proyecto y ejecutar `node scripts/test_auth_reload.cjs`. `AUTH_TEST_BASE_URL` permite otro origen (default `http://localhost:8080`), `AUTH_TEST_BROWSER` una ruta a Chrome/Edge; sin ruta, Playwright usa su Chromium instalado. La referencia solo sirve para sembrar el nombre de almacenamiento en el navegador aislado. No se envían cuentas o tokens de prueba a Supabase.

## Proyecto de desarrollo y límites

La configuración se guarda exclusivamente en `config.local.json` (ignorado por Git). Auth real respondió HTTP 200: email habilitado y confirmación requerida. Inicialmente `profiles` no estaba disponible; tras la configuración realizada por la usuaria, las ocho tablas respondieron HTTP 401 / SQLSTATE 42501 a consultas sin JWT, confirmando denegación anónima. No se aplicaron migraciones remotas desde el agente.

La prueba cruzada completa de RLS se ejecutó en PostgreSQL local con el SQL real del repositorio, no con JWT de dos cuentas del proyecto remoto. El cierre de sesión y su persistencia se verificaron automáticamente con SDK y navegador aislado. La agenda sigue siendo el esqueleto; CRUD y persistencia académica corresponden a historias posteriores. El contrato de autenticación y la dependencia nueva quedan sujetos a revisión de la líder en el PR.
