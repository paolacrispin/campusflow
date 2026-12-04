# HU-11 · Registrar minutos estudiados (#27)

Desde **Hoy**, acepta una recomendación y pulsa **Registrar avance**. El formulario conserva el ID de la decisión confirmada. En **Tareas**, el menú de una tarea pendiente con saldo permite registrar un avance independiente. Aceptar una recomendación sigue sin descontar minutos.

El formulario consulta la tarea y muestra su estimación y saldo. Escribe los minutos efectivamente estudiados. El fin inicial es la hora local al abrir el formulario. El inicio se calcula inicialmente restando esa duración al fin. Puedes corregir ambos instantes con los selectores de fecha y hora para representar un intervalo real anterior, que cruce medianoche o que incluya pausas. El intervalo debe terminar después de comenzar y los minutos trabajados pueden diferir de la duración sugerida. El contrato normaliza ambos instantes a UTC al enviar.

El guardado usa una solicitud inmutable con UUID, tarea, intervalo, minutos y vínculo opcional. Si se pierde la respuesta, **Reintentar guardado** reenvía esa solicitud. Si se confirma el registro pero falla la lectura de Tareas, **Reintentar consulta** solo vuelve a leer el saldo. La pantalla usa esa lectura para mostrar el saldo actual, ya que el recibo puede ser histórico. Con saldo cero, la tarea sigue pendiente hasta que el estudiante la complete manualmente. El registro no cambia la estimación.

Si cambias de pestaña durante el guardado, **Ver registro de estudio** vuelve al envío de la misma sesión autenticada. Un cambio de usuario retira el formulario y descarta sus respuestas tardías. La recuperación se mantiene en memoria durante la sesión abierta de la aplicación.

## Demostración con datos sintéticos

Desde `/home/paolacrispinm/DABE/campusflow-prs/study-progress-ui`:

```bash
flutter pub get
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8172 \
  --target tool/study_progress_demo.dart
```

Abre `http://127.0.0.1:8172`. Registra 15 minutos desde una recomendación aceptada y comprueba que la misma tarea muestra 45 minutos pendientes en Tareas. Abre el menú de **Ejemplo: repasar lecturas**, registra sus 25 minutos y verifica que llega a cero sin completarse. La demo se reinicia al recargar, usa datos en memoria y presenta el CRUD de Tareas solo como contexto para el registro.

## Integración pendiente

La aplicación normal deja vacía la fábrica `studySessionRepositoryFactory`. La conexión real requiere #26, #59, el cliente compatible de Tareas y la persistencia transaccional de #12. La demo y las pruebas leen el saldo de la misma fixture que guarda sesiones. Eso permite verificar la interfaz sin activar escrituras reales.
