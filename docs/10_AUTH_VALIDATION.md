# HU-01 (#2): autenticación y evidencia

## Implementación

- Registro e ingreso por correo/contraseña, validación de formulario y bloqueo de envíos mientras hay una solicitud.
- Mensaje de confirmación cuando el registro no devuelve sesión; ingreso inmediato si el proyecto devuelve sesión.
- SDK `supabase_flutter` 2.18.3, persistencia y renovación de sesión predeterminadas. No se guardan contraseñas ni tokens en código propio.
- Agenda accesible solo con sesión vigente; cierre de sesión local, renovación fallida y cambio de usuario retiran/recrean la vista privada.
- Configuración por `--dart-define-from-file`, sin credenciales versionadas. Ausencia de configuración o error inicial muestra un aviso sin detalles internos.
- Contrato de autenticación puro y adaptador en data; UI no accede a SQL. No cambia el esquema ni los modelos académicos.

## Verificación local real

Entorno: Ubuntu WSL, Flutter 3.47.0, Dart 3.13.0.

- `flutter analyze`: sin problemas.
- `flutter test`: 12 pruebas aprobadas (5 dominio, 6 widgets auth, 1 integración del SDK con HTTP simulado y almacenamiento SharedPreferences de prueba).
- La prueba del SDK registra sin sesión, ingresa, persiste, reinicializa el SDK, restaura el usuario, cierra sesión, verifica borrado y comprueba errores seguros. No contacta un servidor Supabase.
- `python3 scripts/test_rls.py`: aprobado en PostgreSQL 17 aislado. Dos usuarios prueban las ocho tablas: CRUD propio permitido; lectura, modificación, borrado e inserción con dueño ajeno rechazados; cambio de propietario y lectura anónima rechazados. Usa el SQL de la migración real y un auth.uid() de prueba basado en el claim de sesión. No prueba firma JWT ni el servicio Auth.
- `flutter build web`: correcto; mantiene el aviso previo de fuente CupertinoIcons opcional. CI se verifica en el PR.

## Pendiente antes de aceptar la historia en desarrollo

Se recibió la configuración de desarrollo y se guardó exclusivamente en `config.local.json` (ignorado por Git). El endpoint real de Auth respondió HTTP 200: email habilitado y confirmación requerida. La consulta anónima de `profiles` respondió HTTP 404 / PGRST205: la tabla no está disponible en la Data API. No se aplicaron migraciones remotas. No se afirma haber probado envío de correos, recarga del navegador contra Auth real ni RLS remota.

1. Configurar el proyecto y aplicar el esquema revisado según README.
2. Crear dos cuentas de prueba, confirmar sus correos e ingresar.
3. Recargar y cerrar/reabrir la app en el mismo origen: debe mantenerse el usuario.
4. Salir, recargar y entrar como la segunda cuenta: no debe quedar la vista de la primera.
5. Con cada JWT de usuario y la clave publicable, repetir acceso a filas propias/ajenas en la Data API; sin JWT no debe permitir acceso.
6. Revisar el contrato y la dependencia nueva como líder antes de integrar.

La agenda sigue siendo el esqueleto: CRUD y persistencia académica corresponden a historias posteriores. Estas pruebas no sustituyen la revisión de RLS del proyecto remoto.
