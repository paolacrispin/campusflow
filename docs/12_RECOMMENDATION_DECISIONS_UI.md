# HU-10 · Decisiones sobre recomendaciones en Hoy (#11)

La tarjeta existente consulta la decisión por `RecommendationIdentity.fromRecommendation`. Muestra el estado confirmado y ofrece aceptar o rechazar cuando la sesión sugerida está vigente. La acción opuesta permite cambiar una decisión ya guardada. Decidir no recalcula la recomendación ni cambia tareas, saldos o sesiones.

## Consultas, guardado y recuperación

La consulta y el guardado muestran estados independientes del servicio de recomendaciones. Cada nueva intención usa un UUID v4. Mientras se guarda o hay un resultado incierto, las decisiones nuevas esperan a que se resuelva la operación. Un fallo de persistencia permite reenviar exactamente la misma solicitud. Si se recupera un recibo, la interfaz consulta la decisión actual antes de presentarla y, si falla esa consulta, reintenta solo la lectura. Un rechazo definitivo permite volver a consultar antes de intentar un cambio nuevo.

El controlador de decisiones pertenece a la sesión autenticada. Al actualizar Hoy o cambiar de pestaña, conserva la solicitud enviada y descarta lecturas obsoletas. Si la recomendación cambia o vence, la operación en curso se muestra por separado para poder recuperarla. El vencimiento impide iniciar una decisión nueva. Al cambiar de usuario se descarta el estado de la sesión anterior. La recuperación en esta entrega dura mientras permanezca abierta la sesión de la aplicación.

## Demostración con datos sintéticos

Desde el worktree de HU-10:

```bash
flutter pub get
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8171 \
  --target tool/recommendation_decisions_demo.dart
```

Abre `http://127.0.0.1:8171` en el navegador. En la tarjeta de Hoy, pulsa **Aceptar** y comprueba el estado confirmado. Pulsa **Rechazar** para cambiarlo y **Actualizar recomendación** para comprobar que se recupera la decisión y que la tarea conserva 60 minutos pendientes. Usa la vista responsive del navegador para repetirlo en móvil. Recargar la página reinicia los datos sintéticos. La demostración no requiere configurar Supabase.

## Integración pendiente

`StudentPlannerApp.recommendationDecisionRepositoryFactory` permite inyectar un repositorio vinculado al usuario autenticado. La aplicación normal deja sin configurar esa dependencia hasta integrar el adaptador de [#26](https://github.com/paolacrispin/campusflow/issues/26). Las pruebas de widgets y la demostración usan `InMemoryStudyInteractions`. El cierre funcional de #11 requiere comprobar persistencia, recuperación de respuesta e aislamiento entre usuarios con el adaptador real.
