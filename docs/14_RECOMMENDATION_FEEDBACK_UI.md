# HU-12 · Calificar la utilidad de las recomendaciones (#13)

La tarjeta de **Hoy** habilita la pregunta **¿Te pareció útil esta recomendación?** al confirmar una decisión, tanto si fue aceptada como si fue rechazada. **Sí, útil** y **No fue útil** guardan una respuesta que puede cambiarse. **Sin valoración** representa un valor nulo. La valoración conserva el ID de la decisión cuando cambia la aceptación o el rechazo. Registrar avance sigue disponible desde una recomendación aceptada.

Cada voto nuevo usa un UUID y conserva el ID confirmado de la decisión. Guardar bloquea ambos botones. Ante una respuesta incierta, el reintento reenvía la misma solicitud y consulta el valor vigente, ya que el recibo puede ser histórico. Si falla esa consulta después de confirmar el envío, los reintentos siguientes solo vuelven a leer. Una valoración pendiente queda accesible al volver a **Hoy** y aparece en una tarjeta separada si ya se muestra otra recomendación. El cambio de cuenta descarta el estado de la cuenta anterior. El registro de utilidad no toca tareas, minutos ni sesiones.

## Demostración con datos sintéticos

Desde `/home/paolacrispinm/DABE/campusflow-prs/recommendation-feedback-ui`:

```bash
flutter pub get
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8173 \
  --target tool/recommendation_feedback_demo.dart
```

Abre `http://127.0.0.1:8173`.

1. En **Hoy**, acepta la recomendación y marca **Sí, útil**. Comprueba que **Registrar avance** sigue disponible.
2. Cambia la decisión a **Rechazar** y verifica que se conserva la utilidad. Marca **No fue útil** y verifica que la decisión sigue rechazada.
3. Vuelve a aceptar y registra 15 minutos. Al volver a **Hoy**, comprueba el saldo de 105 minutos y el voto negativo en la misma recomendación.
4. Repite el flujo en la vista móvil del navegador. Al recargar se reinician los datos sintéticos.

La demo reutiliza la aplicación de HU-11 y su única fixture para las decisiones, el registro de sesiones y sus saldos, y las valoraciones.

## Integración pendiente

La aplicación normal deja sin configurar `recommendationFeedbackRepositoryFactory`. La valoración integrada requiere la persistencia de decisiones y valoraciones, el aislamiento por usuario y la recuperación de respuestas. [#26](https://github.com/paolacrispin/campusflow/issues/26) · [#28](https://github.com/paolacrispin/campusflow/issues/28)

El registro real de avance también depende de la protección de saldo, del cliente de Tareas compatible y de la persistencia transaccional de las sesiones. [#59](https://github.com/paolacrispin/campusflow/issues/59) · [#12](https://github.com/paolacrispin/campusflow/issues/12)
