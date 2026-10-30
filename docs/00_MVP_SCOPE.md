# 00 — Definición de MVP · v0.1 (pendiente de aprobación de la líder)

## Propósito
Comprobar con estudiantes reales si una aplicación que conoce su horario académico y sus tareas puede sugerir **qué avanzar en un tiempo disponible**, de modo relevante, comprensible y fácil de aceptar o rechazar.

## Público piloto
Estudiantes universitarios de UPSA que disponen de un PDF de horario en formato digital. Una sola institución y una sola familia de plantilla en la primera iteración.

## Flujo de valor (sin atajos)
1. Ingresar al sistema con una cuenta propia.
2. Importar PDF UPSA → extraer datos → corregir → confirmar.
3. Visualizar horario semanal y agregar bloqueos personales básicos.
4. Crear tarea con fecha límite, prioridad, duración restante y divisibilidad.
5. Abrir pantalla «Hoy» → visualizar próxima franja libre y una recomendación explicada.
6. Aceptar o descartar → registrar minutos de avance → guardar retroalimentación.

## Dentro del alcance P0
- Email + contraseña (Supabase Auth), aislamiento por usuario mediante RLS.
- Lectura de **un PDF UPSA digital** con reconocimiento de tabla; revisión y edición; alternativa de ingreso asistido.
- Materias y bloques semanales, con fecha de vigencia de periodo académico solicitada al estudiante.
- CRUD de tareas; hora de entrega, duración restante, prioridad y divisibilidad.
- Agenda semanal simple, bloqueos de indisponibilidad, reglas configurables básicas.
- Motor determinístico, a demanda, sin invocar un LLM; recomendaciones factibles y justificadas.
- Aceptar/rechazar y registro de tiempo trabajado; feedback de utilidad.
- Sitio HTTPS, adaptable a móvil, con pruebas de seguridad, integración y un piloto pequeño.

## Fuera del alcance
OCR; imágenes de horario; formatos universitarios arbitrarios; integración oficial de sistemas; horarios automáticos sin revisión; aprendizaje automático; IA generativa; notificaciones push; pomodoro; gamificación; colaboración; offline-first; múltiples universidades; calendario Google bidireccional.

## Definition of Done del MVP
- Un estudiante real completa el ciclo PDF → agenda → tarea → recomendación → avance.
- Los datos se mantienen entre sesiones y están aislados mediante políticas RLS probadas.
- El parser muestra incompatibilidades sin fabricar clases; el estudiante confirma antes del guardado.
- Al modificar horarios o tareas, la próxima recomendación se recalcula.
- Cobertura de pruebas de los escenarios críticos del motor y del parser; CI verde.
- Aplicación accesible desde un enlace HTTPS en navegador móvil definido.
- Hay un mecanismo de consentimiento y eliminación de datos del piloto, y métricas mínimas de uso.

## Métricas de prueba exploratoria (no son resultados)
- % de estudiantes que terminan onboarding e importación sin ayuda.
- Tiempo desde registro hasta ver su horario correctamente.
- Exactitud de bloques (precision/recall) frente a referencia manual.
- % de recomendaciones entendidas, aceptadas y útiles.
- % de recomendaciones que generan una sesión con avance registrado.
- Motivos de rechazo y principales fricciones reportadas.

## Criterios y supuestos por confirmar
- ¿Los PDF de compañeros conservan la misma estructura UPSA? **No confirmado**.
- ¿Todos usarán Chrome Android, también Safari iOS? **Por decidir**.
- ¿Se consideran fines de semana y transporte? Estudiante puede bloquear periodos manualmente.
- ¿Cómo se autoriza acceso del piloto? Consentimiento explícito, datos mínimos, política de retención.
- ¿Cuántas horas semanales por desarrolladora? **Por confirmar**.

## Control de cambios
La líder aprueba cambios de alcance; registrarlos como ADR en `docs/06_RISKS_ADRS.md`. No introducir características P1 sin tener el flujo P0 integrado.
