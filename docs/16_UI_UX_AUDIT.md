# Etapa 7 · Auditoría Mobile First de CampusFlow

Auditoría del rediseño sobre `8fb6386b0bbbb562ba19deff50aa25a8cd43bdbd`, con demo independiente y datos sintéticos. El alcance se rige por el [manual de diseño](15_UI_UX_DESIGN_SYSTEM.md) y el [issue #17](https://github.com/paolacrispin/campusflow/issues/17). El cierre del issue requiere revisión de la líder y validación en dispositivos físicos sobre HTTPS.

## Demo integral

Los comandos se ejecutan desde este worktree con Flutter 3.47.0.

```bash
flutter pub get --enforce-lockfile
flutter run -d web-server -t tool/campusflow_full_demo.dart --web-hostname 127.0.0.1 --web-port 8180
```

Abre `http://127.0.0.1:8180/`. La franja **Demo · Datos en memoria** distingue el entorno. Usa `a@demo.test` para el escenario poblado o `b@demo.test` para comenzar sin datos. Ambas cuentas usan la clave sintética `campus-demo`. El formulario de registro acepta direcciones sintéticas con dominio `demo.test` y crea una cuenta vacía para esa ejecución. La fecha de referencia es el viernes **4 de diciembre de 2026**, a las 08:00 locales.

| Parámetro en la URL | Comportamiento |
|---|---|
| `?texto=200` | Escala de texto Flutter al 200 %. |
| `?fallo=lectura` | Falla la primera consulta de tareas de la cuenta poblada. Reintentar vuelve a leer. |
| `?fallo=recibo` | Se aplica el primer registro de avance en memoria y se pierde su recibo. Al reintentar se recupera el resultado de la misma operación. |

La demo monta `StudentPlannerApp` y reutiliza las pantallas y controladores de la aplicación. El PDF de ejemplo se genera en memoria y pasa por el parser UPSA real. La disponibilidad y las recomendaciones se calculan con los servicios reales sobre datos compartidos por cuenta. El registro de avance actualiza los minutos pendientes de la tarea visible en Hoy y Tareas. Gimnasio ocupa 15:00–16:00 los siete días. El domingo se incluye una actividad breve superpuesta para inspeccionar el objetivo táctil.

Las mutaciones duran hasta recargar o finalizar el proceso. Los repositorios de demo permanecen en memoria y están fuera del punto de entrada de producción.

## Hallazgos y correcciones

| Severidad | Hallazgo | Corrección y evidencia |
|---|---|---|
| Crítico | Ninguno observado en los recorridos ejecutados. | La clasificación se limita al alcance local de la auditoría. |
| Alto | La tarjeta de un evento breve de Agenda tenía un alto efectivo de 28 px. Las superposiciones también podían estrechar el objetivo. El foco en días fuera del área visible carecía de desplazamiento asociado. | El evento conserva su intervalo exacto, incluso a medianoche, dentro de un objetivo de al menos 48 × 48 px lógicos. El calendario ajusta el ancho al número de eventos superpuestos y desplaza su área interna cuando se enfoca un día fuera de vista. Los eventos reciben borde de foco, etiqueta semántica con nombre, tipo y horas, e icono para los intervalos breves. La prueba verifica dimensiones, solapes, 24:00 y apertura con Enter. |
| Alto | Al abrir Preferencias inmediatamente después de guardar una actividad, el aviso de Agenda se trasladaba a la ruta nueva y podía tapar Guardar preferencias. | Las rutas de ajustes usan su propio `ScaffoldMessenger`. El recorrido B–D conserva el aviso en el destino de origen y verifica que el botón se pueda pulsar al regresar del redimensionamiento. |
| Medio | La revisión PDF tenía etiquetas flotantes cortadas en campos estrechos. El encabezado también se truncaba. | Etiquetas externas, 16 px entre filas, formulario en una columna cuando el espacio lo requiere y título completo en el contenido cuando deja de caber en la barra. Se conservan las claves de campos, validaciones, confirmación y vigencia. |
| Medio | Al 200 %, Tareas ocultaba parte de las etiquetas de minutos. Los títulos de Preferencias y de editores podían dividir palabras. El selector compacto de fecha y hora usaba etiquetas dentro del borde. | Se reutilizó `CampusFormField` en los campos afectados. Preferencias y los editores compartidos usan el estilo de título compacto del tema cuando el espacio y la escala lo requieren. Las tarjetas de Preferencias y los avisos compartidos sitúan el icono encima del texto con ancho reducido y texto ampliado. Los títulos y las etiquetas siguen ampliándose con el texto del sistema. |
| Bajo | El ancho de los bloques breves permitía distinguir algunos eventos solo al localizar su línea temporal. | El bloque breve muestra fondo e icono de su categoría. La línea conserva inicio y fin. El nombre y el intervalo completo aparecen al abrir el detalle. |

La base para las comparaciones usa los archivos de interfaz de `8fb6386` con el mismo punto de entrada y fixture sintético de la demo. Las comparaciones corresponden a estados y tamaños equivalentes.

## Recorridos

Las cuatro pruebas integradas de `test/campusflow_full_demo_test.dart` ejercitan los recorridos A–G. Las pruebas de Agenda, Perfil, Materias, Tareas y HU-10 a HU-12 conservan sus propios escenarios de regresión.

| Caso | Resultado verificado con widgets y datos en memoria |
|---|---|
| A · Acceso, PDF, Materias y Agenda | Inicio de sesión, generación y extracción de PDF sintético, corrección del nombre, conservación del borrador al redimensionar, confirmación y vigencia explícita. La materia corregida aparece en Materias y en el evento de Agenda. |
| B · Actividad y disponibilidad | Tras añadir una actividad el viernes, Hoy y Agenda reflejan la reducción de 7 h 10 min a 5 h 40 min. |
| C · Tarea, decisión, avance y valoración | Una tarea creada en Tareas entra en la recomendación calculada por el motor. Se rechaza y acepta, se registran 10 minutos, quedan 30 pendientes y se confirma la valoración útil. |
| D · Preferencias | El borrador conserva el fin editado de 08:10 tras redimensionar. Hasta pulsar Guardar se conserva el fin anterior. Después, Hoy queda sin espacios que recomendar y Agenda informa 0 min. |
| E · Ciclo de la tarea | Se completa, reabre, edita y elimina con confirmación. |
| F · Sesiones | Tras un fallo de recibo en la cuenta A, se cierra sesión. Al entrar en B desaparecen tareas, materias, actividades y el acceso al registro pendiente de A. |
| G · Fallos y recuperación | El fallo de lectura permite reintentar. Perder el recibo después de escribir y reintentar deja una única sesión y descuenta los minutos una sola vez. |

## Matriz de tamaños en Chromium

Chromium 151.0.7922.34, vista Web de la demo, DPR 1. En cada tamaño se abrió Hoy, Tareas, Agenda y Materias. Las capturas muestran el contenido renderizado y el documento conservó `scrollX` en 0 con un ancho igual al viewport. Las 32 comprobaciones de destino terminaron sin excepciones de la aplicación.

| Viewport | Navegación | Hoy, Tareas, Agenda y Materias |
|---|---|---|
| 320 × 720 | Barra inferior | Vistos, sin desplazamiento lateral de la página |
| 360 × 800 | Barra inferior | Vistos, sin desplazamiento lateral de la página |
| 390 × 844 | Barra inferior | Vistos, incluidos acceso, registro, perfil, formularios de alta y edición, PDF y detalle semanal |
| 430 × 932 | Barra inferior | Vistos, sin desplazamiento lateral de la página |
| 768 × 1024 | Barra inferior | Vistos con distribución de tablet |
| 1024 × 768 | Navegación lateral | Vistos en el ancho de cambio a escritorio |
| 1440 × 900 | Navegación lateral | Vistos, incluidos editores, Preferencias, borrador PDF, filtros y cuadrícula de siete columnas |
| 844 × 390 | Barra inferior | Vistos en horizontal, incluida la cuadrícula |
| 320 × 720 al 200 % | Barra inferior | Comparación de Tareas, actividad personal y Preferencias. Guardado accesible tras desplazar el contenido |
| 320 × 451 y 844 × 390 al 200 % | Barra inferior | Espacio de teclado simulado y redimensionamiento del borrador de actividad |

La revisión de formularios a 390 y 1440 cubrió alta y edición de tarea, materia, clase manual y actividad personal. También se abrieron acceso, registro, revisión y confirmación PDF, registro de minutos, Perfil y Preferencias. En Chromium se reprodujeron la importación hasta la materia corregida, un fallo de lectura con recuperación, el cambio de cuenta y la pérdida de recibo tras guardar minutos.

### Capturas de referencia

| Estado | Capturas seleccionadas |
|---|---|
| Acceso y registro | [Acceso](audits/ui-ux-stage-7/acceso-movil.png) · [Registro](audits/ui-ux-stage-7/registro-movil.png) |
| Destinos | [Hoy](audits/ui-ux-stage-7/hoy-movil.png) · [Tareas](audits/ui-ux-stage-7/tareas-movil.png) · [Mi día](audits/ui-ux-stage-7/agenda-dia-movil.png) · [Materias en tablet](audits/ui-ux-stage-7/materias-tablet.png) |
| Horario semanal | [Móvil](audits/ui-ux-stage-7/agenda-semanal-movil.png) · [Escritorio](audits/ui-ux-stage-7/agenda-semanal-escritorio.png) · [Filtro Personal](audits/ui-ux-stage-7/agenda-personal-escritorio.png) · [Foco al llegar a domingo](audits/ui-ux-stage-7/foco-calendario-movil.png) |
| Evento breve superpuesto | [Antes](audits/ui-ux-stage-7/antes-evento-breve.png) · [Después](audits/ui-ux-stage-7/despues-evento-breve.png) · [Detalle](audits/ui-ux-stage-7/detalle-evento-breve.png) |
| Creación y edición | [Clase nueva](audits/ui-ux-stage-7/crear-clase-movil.png) · [Editar clase](audits/ui-ux-stage-7/editar-clase-escritorio.png) · [Actividad nueva](audits/ui-ux-stage-7/crear-actividad-movil.png) · [Editar actividad](audits/ui-ux-stage-7/editar-actividad-escritorio.png) · [Editar materia](audits/ui-ux-stage-7/editar-materia-movil.png) · [Editar tarea](audits/ui-ux-stage-7/editar-tarea-escritorio.png) |
| Importación PDF | [Inicio](audits/ui-ux-stage-7/importar-pdf-movil.png) · [Antes](audits/ui-ux-stage-7/antes-revision-pdf.png) · [Campos después](audits/ui-ux-stage-7/despues-revision-pdf.png) · [Título completo](audits/ui-ux-stage-7/titulo-revision-pdf.png) · [Borrador en escritorio](audits/ui-ux-stage-7/borrador-pdf-escritorio.png) · [Materia corregida](audits/ui-ux-stage-7/materias-tras-pdf.png) |
| Tarea al 200 % | [Antes](audits/ui-ux-stage-7/antes-tarea-200.png) · [Después](audits/ui-ux-stage-7/despues-tarea-200.png) |
| Actividad al 200 % | [Antes](audits/ui-ux-stage-7/antes-actividad-200.png) · [Después](audits/ui-ux-stage-7/despues-actividad-200.png) · [Teclado simulado](audits/ui-ux-stage-7/actividad-teclado-200.png) · [Horizontal](audits/ui-ux-stage-7/actividad-horizontal-200.png) |
| Perfil y Preferencias | [Perfil](audits/ui-ux-stage-7/perfil-movil.png) · [Preferencias en escritorio](audits/ui-ux-stage-7/preferencias-escritorio.png) · [Antes al 200 %](audits/ui-ux-stage-7/antes-preferencias-200.png) · [Después al 200 %](audits/ui-ux-stage-7/despues-preferencias-200.png) · [Tarjeta](audits/ui-ux-stage-7/tarjeta-preferencias-200.png) · [Guardado](audits/ui-ux-stage-7/guardado-preferencias-200.png) |
| Avance y valoración | [Registro](audits/ui-ux-stage-7/registro-minutos.png) · [Recibo perdido](audits/ui-ux-stage-7/recibo-perdido.png) · [Avance guardado](audits/ui-ux-stage-7/avance-guardado.png) · [Valoración útil](audits/ui-ux-stage-7/valoracion-util.png) |
| Lectura y sesión | [Error de lectura](audits/ui-ux-stage-7/error-lectura.png) · [Materias de la cuenta vacía](audits/ui-ux-stage-7/cuenta-vacia.png) |

El worktree conserva las demás capturas de la matriz y los registros locales bajo `build/ui-ux-audit-evidence/`. El commit incluye la selección vinculada en esta tabla.

## Accesibilidad

- Contraste de texto calculado con la luminancia relativa de WCAG 2.2. Blanco sobre Campus Green 7,14:1, texto secundario sobre Canvas 4,90:1 y Deep Forest sobre Canvas 11,74:1. En los eventos, info sobre azul 5,85:1, verde sobre menta 6,21:1 y advertencia sobre ámbar 5,26:1. El anillo Deep Forest sobre menta mide 10,99:1. Son muestras de texto y foco, con umbrales de 4,5:1 y 3:1 respectivamente. [WCAG 2.2](https://www.w3.org/TR/WCAG22/) · [Contraste mínimo](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)
- El objetivo táctil de 48 × 48 en el calendario es el criterio del manual. Se midieron eventos normales, superpuestos y de un minuto. La prueba presiona Enter sobre el bloque enfocado y comprueba su detalle. Las categorías de eventos combinan icono, color y nombre accesible. En Chromium, el evento de cinco minutos mantuvo 86,14 px de ancho y pasó de 28 a 48 px de alto. Con Tab, el foco recorrió el selector y filtros, después los siete días en orden. Al alcanzar domingo, la cuadrícula desplazó esa columna a la vista. En la cuadrícula móvil se midieron 48 px de alto efectivo en el selector de vistas, los tres filtros, los botones de semana y la cabecera de día. [Tamaño de objetivo en WCAG 2.2 AA](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html)
- La inspección al 200 % usa un `TextScaler.linear(2)`. El teclado se comprobó con insets en las pruebas de widgets y reducción del viewport en Chromium. Es una simulación de espacio disponible y foco.
- La cuadrícula semanal admite desplazamiento horizontal dentro del calendario en móvil. El criterio de esta auditoría exige que la página no se desplace lateralmente y que la información y las acciones del calendario sigan accesibles.

## Verificaciones de código

| Comando | Resultado |
|---|---|
| `flutter analyze --no-pub` | Sin hallazgos. |
| `flutter test --no-pub --reporter expanded` | 430 aprobadas, 18 omitidas, 0 fallos. |
| `flutter build web --no-pub` | Compilación de producción correcta. |
| `flutter build web --no-pub --target tool/campusflow_full_demo.dart --output build/ui-ux-audit-demo --no-web-resources-cdn` | Compilación separada de la demo correcta. |
| `git diff --check` | Sin errores de espacios. |

Flutter completó la comprobación preliminar de Wasm y mostró el aviso de fuente Cupertino durante las compilaciones. La inspección de la demo se hizo con la compilación Web por defecto.

### Motivos de las 18 omisiones

| Cantidad | Casos | Motivo |
|---:|---|---|
| 3 | CRUD/RLS de materias, clases manuales y tareas | Requieren URL y clave anónima de una instancia local descartable de Supabase. |
| 2 | Disponibilidad y CRUD/RLS de actividades personales | Requieren instancia local y dos usuarios fijos de prueba. El entorno de desarrollo alternativo exige `CAMPUSFLOW_TEST_ALLOW_REMOTE=1` y esos usuarios. |
| 5 | HU-04 · idempotencia, reimportación, atomicidad y dos comprobaciones RLS | Faltaban `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `TEST_USER_A_EMAIL`, `TEST_USER_A_PASSWORD`, `TEST_USER_B_EMAIL` y `TEST_USER_B_PASSWORD`. |
| 1 | HU-05 · importación y visualización con persistencia | La guarda del widget test exige Supabase local y clave anónima. |
| 4 | Parser UPSA de referencia · materias, bloques, avisos y recordatorios | Falta el fixture local `fixtures/horario_referencia.pdf`. |
| 1 | Extracción completa | Falta el fixture local `test/fixtures/HORARIO.pdf`. |
| 2 | Extracción y revisión integradas del PDF de pruebas | Falta el fixture local `fixtures/horario_test.pdf`. |

## Archivos modificados

- Demo y datos compartidos en `tool/campusflow_full_demo.dart`, `tool/support/full_demo_fixture.dart`, `tool/support/agenda_fixture.dart` y `lib/data/in_memory_study_interactions.dart`.
- Ajustes de UI en `lib/app_shell.dart`, componentes y editores de `lib/design_system/`, cuadrícula semanal, revisión PDF y formularios de Tareas y Preferencias.
- Regresiones en `test/campusflow_full_demo_test.dart`, `test/unified_agenda_widget_test.dart` y `test/profile_preferences_widget_test.dart`.
- Informe y capturas sintéticas en `docs/`.

## Límites y validaciones pendientes

- Validar en Android Chrome e iOS Safari físicos sobre HTTPS. Revisar teclado del sistema, zoom del navegador, gestos táctiles y VoiceOver/TalkBack. Falta la revisión completa de orden de foco y contraste de todos los estados interactivos para declarar conformidad AA.
- Validar autenticación, selector nativo de archivos, PDFs reales autorizados, RLS, escrituras y concurrencia en una instancia de pruebas de Supabase. El PDF de la demo llega mediante el selector inyectado y se extrae con el parser real. La reimportación en memoria reemplaza el conjunto sintético de clases importadas, preservando las manuales y personales. La atomicidad e idempotencia de HU-04 se verifican con su integración local.
- Validar contra backend las operaciones pendientes de HU-10 a HU-12 al integrar los adaptadores aprobados. El registro y la recuperación de recibos aquí corresponden a las implementaciones en memoria.
- Completar piloto con estudiantes y revisión visual por la líder. Como mejora para evaluación posterior, comparar el calendario móvil actual con una vista ampliada del día o un acceso más visible al cambio de columna. Cualquier ajuste mayor requiere evidencia de uso.
