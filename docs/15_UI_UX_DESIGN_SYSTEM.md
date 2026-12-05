# CampusFlow — Manual de identidad visual y especificaciones UI/UX

**Versión 1.0 · Dirección conceptual aprobada · Mobile First**\
Producto: organizador académico y personal para estudiantes de la Universidad Privada de Santa Cruz de la Sierra (UPSA).\
Base técnica de referencia: Flutter Web, Material 3, Dart y Supabase. Main verificado al iniciar el rediseño: `2c7e5566bcccb6a6b20e65fadbdf49b8dfe7c62d`.

## 1. Propósito y alcance

CampusFlow ayuda al estudiante a organizar clases, tareas y actividades personales, identificar tiempo disponible y avanzar en sus estudios. Su experiencia debe ser cercana, clara, tranquila, juvenil y profesional. Priorizar la experiencia en navegador móvil; adaptar después a tablet y escritorio.

Este manual fija las decisiones de presentación aprobadas y propone criterios técnicos verificables. No sustituye `AGENTS.md`, `docs/00_MVP_SCOPE.md`, `docs/01_ARCHITECTURE.md`, `docs/02_DATA_CONTRACTS.md` ni los contratos de interacciones. Si hay conflicto, detener el cambio y proponer una decisión a la líder. No presentar una propuesta visual como una funcionalidad ya implementada.

### Principios

- Mostrar primero lo que el estudiante necesita para actuar; revelar detalles de forma progresiva.
- Mantener una acción principal por contexto, sin esconder acciones frecuentes en menús ambiguos.
- Utilizar lenguaje cotidiano, estados explícitos, iconos con etiquetas y colores con significado.
- Mantener los flujos, validaciones, aislamiento de usuarios e idempotencia existentes.
- No añadir PWA/offline, notificaciones, IA, gamificación ni nuevas reglas de negocio sin aprobación.

## 2. Identidad de marca

**Nombre:** CampusFlow. **Eslogan:** Tu vida universitaria, a tu ritmo.

Identidad independiente inspirada en la UPSA; no utilizar el escudo, logotipo oficial ni afirmar afiliación institucional sin autorización. La frase «Diseñado para estudiantes de la UPSA» expresa el público objetivo.

**Concepto de símbolo:** birrete blanco sobre una superficie verde esmeralda redondeada, con una línea fluida lima que evoca progreso. El nombre CampusFlow se presenta en tipografía sans serif, con Campus en Deep Forest y Flow en verde. Preparar versión horizontal, icono cuadrado, monocromática y versión invertida. El dibujo conceptual necesita recursos vectoriales definitivos y aprobación de legibilidad a tamaños pequeños; no sustituirlo por un icono genérico como versión definitiva. No alterar las proporciones del símbolo ni usarlo como texto funcional.

### Paleta

| Token | HEX | Uso |
|---|---|---|
| Campus Green | #126448 | Acción primaria, marca, navegación activa, tarjeta de recomendación |
| Flow Emerald | #19805A | Progreso, acentos y acciones secundarias |
| Academic Lime | #C8EE91 | Acento y botón sobre fondo verde oscuro |
| Deep Forest | #18392D | Texto principal e iconos de alto contraste |
| Soft Mint | #E3F3E9 | Selección, fondos suaves, disponibilidad |
| Campus Canvas | #F5F7F5 | Fondo general |
| Surface | #FFFFFF | Tarjetas y formularios |
| Secondary text | #5E7064 | Texto secundario (ajuste de contraste) |
| Border | #DCE6DE | Divisiones decorativas; no único indicador de un control |
| Success | #126448 | Confirmación, acompañada de texto/icono |
| Warning | #895617 | Advertencia y actividad personal sobre fondo claro |
| Danger | #A83244 | Error, vencimiento o prioridad alta |
| Info | #40548E | Información y clases, cuando corresponda |

Fondos complementarios: lima suave `#E9F4D3`, azul `#DFE6FA`, lavanda `#EEE2F5`, ámbar `#FCEBCF`, rosa `#FBE8EB`, celeste `#DCEEF5`. No usar el color como única distinción. Los colores de materias son ejemplos, no preferencias persistidas ni una exigencia de agregar columnas a la base de datos.

Contrastes calculados para combinaciones propuestas: blanco sobre Campus Green 7.14:1; blanco sobre Flow Emerald 4.91:1; Deep Forest sobre Academic Lime 9.68:1; Deep Forest sobre Canvas 11.74:1; lima sobre Campus Green 5.47:1. El gris original #64776B sobre Canvas daba 4.44:1; usar el gris ajustado. Verificar todas las combinaciones finales, estados interactivos, foco y controles con el objetivo WCAG AA. Estas comprobaciones parciales no constituyen una auditoría de accesibilidad.

### Tipografía y geometría

- Títulos: Plus Jakarta Sans, semibold/bold. Interfaz: Inter, regular/medium/semibold. Fuentes locales con licencia verificada e incluida; no cargar fuentes por red. Si hay impedimento, mantener fallback legible y reportarlo.
- Escala sugerida en píxeles lógicos: título de pantalla 28/36, sección 20/28, título de tarjeta 18/26, cuerpo 16/24, texto secundario 14/20, etiqueta 12/16. No reducir texto para acomodar calendarios ni botones. Permitir escalado de texto.
- Espaciado: 4, 8, 12, 16, 20, 24, 32, 40. Margen móvil habitual 16. Radio 12 para controles, 16 para tarjetas, 20–24 para destacados; sombras suaves, no exceso de bordes.
- Áreas táctiles de al menos 48×48 píxeles lógicos; foco de teclado visible; formularios con etiquetas permanentes, mensajes junto al campo y teclado apropiado.

## 3. Arquitectura de navegación

Cuatro destinos principales en este orden: **Hoy · Tareas · Agenda · Materias**. Perfil en la cabecera; no inventar edición de perfil que el backend no soporte. Cierre de sesión y preferencias existentes accesibles desde perfil; acceso contextual a preferencias desde Agenda y Hoy.

Móvil: barra inferior de cuatro destinos, iconos con texto, SafeArea, contenido desplazable sin perder acceso a navegación. Escritorio: barra lateral o rail con las mismas cuatro secciones, espacio de contenido aprovechado. Mantener accesibilidad del botón atrás del navegador y conservar destino/estado cuando corresponda. No mostrar botones falsos o inactivos sin explicación.

Propuesta de breakpoints (ajustar por restricciones del contenido): <600 móvil; 600–1023 tablet; ≥1024 escritorio. Verificar explícitamente 320, 360, 390, 430, 768, 1024 y 1440 px lógicos. No depender de hover ni del bloqueo de orientación. Probar teclado virtual, escalado 200%, pantallas estrechas y orientación horizontal.

### Mapa funcional

```text
CampusFlow
├─ Hoy: recomendación, resumen, próximas tareas
├─ Tareas: pendientes/completadas, CRUD, registrar avance
├─ Agenda
│  ├─ Mi día: clases, actividades personales, disponibilidad
│  ├─ Horario semanal: clases y actividades personales
│  ├─ + Añadir: clase / actividad personal / importar PDF UPSA
│  └─ Preferencias de estudio y gestión de registros existentes
├─ Materias: asignaturas y gestión existente
└─ Perfil: cuenta, preferencias, cerrar sesión
```

Horario y Agenda son un solo destino visible, pero conservan sus servicios, repositorios y reglas internas. No fusionar los modelos de clase y bloqueo personal. Migrar índices de navegación a destinos inequívocos si es necesario, preservando callbacks y estado de sesión. Mantener acceso al flujo de revisión y confirmación de PDF.

## 4. Especificaciones de pantallas

Los esquemas siguientes son wireframes textuales del prototipo aprobado. Los datos son ejemplos sintéticos, no datos de un estudiante real. La composición es una referencia; la legibilidad y el comportamiento tienen prioridad sobre una copia literal.

### 4.1 Hoy

```text
[marca CampusFlow]                         [perfil]
VIERNES, 4 DE DICIEMBRE
¡Hola!  Cada pequeño avance cuenta.
[3 tareas pendientes]       [3 h disponibles]
┌────────────────────────────────────────────┐
│ TU PRÓXIMO PASO                            │
│ Avanza en Ingeniería de Software           │
│ Razón real devuelta por el motor           │
│ 09:30–10:30 · 60 min                       │
│ [Aceptar sugerencia]                      │
│ [Rechazar sugerencia]                      │
│ (si aceptada) [Registrar avance]           │
│ (si hay decisión) ¿Te pareció útil?        │
│ [Sí] [No]                                 │
└────────────────────────────────────────────┘
Próximas tareas                     Ver todas
[Tarjeta de tarea] [Tarjeta de tarea]
Hoy       Tareas       Agenda       Materias
```

La tarjeta verde es el foco visual. Mostrar título, duración, intervalo, razón, saldo y datos relevantes que ya devuelve el motor. Mantener los seis resultados de HU-09 (incluyendo faltan preferencias, no hay tareas, no hay huecos, no hay tarea factible y fallo de carga, conforme a tipos reales). Mantener actualización manual y expiración sin polling, rechazo sin recalcular automáticamente ni excluir una tarea. No inventar recomendaciones ni métricas ante un fallo. Si una sugerencia vence, bloquear nuevas decisiones según comportamiento existente y permitir recuperar una escritura pendiente.

Decisión: mostrar ausencia, consulta, guardado, aceptada/rechazada, cambio y recuperación. Valorar solo con ID confirmado de decisión, sea aceptada o rechazada. Tres estados: sin valoración, útil, no útil. Decidir no descuenta minutos ni altera voto; votar no cambia decisión, tarea o sesiones. Mostrar registrar avance vinculado solo cuando se cumplan las reglas de HU-11. Mantener operaciones pendientes visibles y recuperables incluso cuando cambia la recomendación o la pestaña durante la sesión.

Indicadores: contar tareas pendientes con datos reales; sumar únicamente slots válidos de AvailabilityService para disponibilidad. No confundir tiempo libre con tiempo ya reservado o minutos estudiados. Próximas tareas a partir de tareas reales y fechas; ordenar de forma explícita y documentada sin alterar el motor. Si no hay datos o falla consulta, omitir o mostrar estado adecuado, nunca inventar cifras.

### 4.2 Tareas

Tarjetas blancas, jerarquía de título y materia asociada si existe, fecha límite, prioridad con texto, saldo y estimación. Mantener creación, edición, completar, reabrir y eliminar existentes. Acceso visible a registrar avance para tareas pendientes con saldo; menú de acciones secundarias. Filtro pendientes/completadas y búsqueda local son mejoras propuestas: implementar solo si compatibles con alcance y datos.

Indicador de tiempo estimado cubierto, si estimado >0 y saldo válido: `(estimado - pendiente) / estimado`, acotado visualmente 0..1. No presentarlo como minutos realmente estudiados ni como porcentaje real de finalización (puede haber ajustes de saldo). Si no se puede calcular, mostrar saldo sin porcentaje. Al llegar a cero, indicar «Sin minutos pendientes» y mantener pendiente hasta completar manualmente. No alterar reglas de revisión/patch/eliminación lógica de #59 ni la coordinación del cliente de Tareas.

### 4.3 Registrar avance

Pantalla o formulario adaptable, título, tarea, saldo vigente y estimado, minutos enteros positivos, intervalo inicio/fin en hora local editable, acción Guardar avance y confirmación. Por defecto el fin es la hora de apertura y el inicio se calcula con los minutos ingresados. Conservar normalización UTC, intervalo fin > inicio y reglas del contrato; no introducir nuevas restricciones sobre fechas futuras o duración activa sin aprobación.

Independiente desde Tareas o vinculado desde Hoy con ID confirmado aceptado. No generar un vínculo inventado. Mantener payload inmutable/UUID, protección de doble envío, recuperación de resultado incierto y lectura de saldo actual después de confirmar; si falla lectura, reintentar solo lectura. No perder un envío pendiente al navegar. No mostrar el recibo histórico como saldo actual.

### 4.4 Agenda (unificada)

```text
Mi agenda                            [+ Añadir]
Tu tiempo, en un solo lugar.
[ Mi día             | Horario semanal ]
[<] 30 nov – 6 dic [>]
 L30  M1  M2  J3  V4  S5  D6
Mi día:
[3 h disponibles para estudiar]
08:00  Matemáticas II      08:00–09:30 · Clase
09:30  Tiempo para estudiar 09:30–11:00
11:00  Ingeniería de Software 11:00–12:30 · Clase
13:30  Tiempo para estudiar 13:30–15:00
15:00  Gimnasio             15:00–16:00 · Actividad personal
[Preferencias de estudio]
Horario semanal:
[Todo] [Clases] [Personal]
          L   M   X   J   V   S   D
08:00    MAT     MAT     MAT
10:00         BD      BD
11:00    IS      IS      IS
15:00    Gym Gym Gym Gym Gym Gym Gym
[Importar horario UPSA]
```

**Mi día:** predeterminada en móvil. Seleccionar cualquier día de la semana, navegar semanas y volver al día actual. Lista cronológica con clases importadas y manuales vigentes, actividades personales vigentes y slots realmente calculados por AvailabilityService. Mostrar sumatoria de slots, no contar intervalos ocupados. Mantener los resultados sin preferencias, sin huecos y fallo de origen diferenciados. Usar reloj y fechas locales para el servicio; respetar buffers, vigencias, sesión mínima y hora actual. Mostrar actividades superpuestas sin ocultarlas y sin descontar dos veces su unión; el cálculo corresponde al motor. No completar artificialmente toda la jornada con huecos si el rango o buffer no lo permite.

**Horario semanal:** cuadrícula lunes a domingo, horas y bloques de clases (importadas/manuales) y actividades personales. Filtro Todo por defecto, Clases y Personal. Filtros únicamente visuales: jamás alteran el cálculo de disponibilidad. No mostrar huecos como bloques semanales por defecto. En móvil, permitir consultar nombres completos y detalles tocando un bloque o seleccionando un día; si la cuadrícula no cabe de forma legible, usar desplazamiento horizontal deliberado dentro del calendario con eje horario reconocible o una vista ampliada, sin overflow general de la página. En escritorio aprovechar siete columnas. Respetar 00:00–24:00 y superposiciones. La leyenda debe distinguir clases/actividad por etiqueta o icono además del color. No codificar colores como datos del dominio salvo aprobación.

**+ Añadir:** mostrar menú accesible con Clase universitaria, Actividad personal, Importar horario UPSA. Clase requiere materia, día, inicio/fin y vigencia según contrato. PDF mantiene selección, revisión editable, vigencia explícita y confirmación; no editar/borrar bloques importados mediante CRUD manual, ni reemplazar actividades personales al reimportar. Los registros manuales conservan sus reglas actuales. Facilitar gestión/edición/borrado de actividades personales sin esconderla en ajustes.

**Actividad personal (nombre visible de bloqueo personal):** título, inicio/fin, día ISO y vigencia inicio/fin obligatoria. Ejemplo gimnasio 15:00–16:00 todos los días. El contrato almacena un registro por día (siete registros en ese ejemplo), no una materia, ni una recurrencia indefinida. Se permiten superposiciones. Un intervalo que cruza medianoche requiere dos registros según contrato. 24:00 solo como fin. Selección múltiple de días es mejora propuesta: si se implementa con CRUD actual, informar éxito parcial y reintentar únicamente días fallidos sin duplicar registros confirmados; no prometer atomicidad de lote. Edición/borrado por registro sigue siendo válido; gestión de series requeriría aprobación aparte. No inferir vigencia. No cambiar la entidad, API ni algoritmo.

### 4.5 Materias

Tarjetas con nombre, código/grupo y datos reales disponibles, acciones de gestión existentes. Diferenciar materias/grupos aunque compartan nombre o código. Conteos de tareas si relación y datos lo permiten, no inventarlos. Colores/íconos sugeridos por presentación, sin persistencia nueva. Mantener flujos de materias importadas y manuales y restricciones referenciales.

### 4.6 Bienvenida, autenticación y perfil

Marca reconocible, eslogan, formulario de acceso y creación de cuenta existentes. En móvil una columna, sin pantalla introductoria obligatoria que agregue pulsaciones; en escritorio ilustración abstracta opcional. No modificar Supabase Auth ni añadir métodos de acceso no soportados. Mostrar errores comprensibles, estado de carga y controles accesibles. No exponer tokens ni correos en capturas. Perfil: información disponible, preferencias y cierre de sesión; preservar aislamiento y descarte de respuestas tardías. No inventar avatar, nombre de usuario ni gestión de cuenta que no exista.

## 5. Sistema de componentes Flutter

Centralizar `ThemeData`, `ColorScheme`, `TextTheme`, espaciado, radios, colores semánticos y breakpoints; utilizar Material 3 y componentes nativos. Usar extensiones o widgets propios únicamente cuando reduzcan duplicación real. Componentes de referencia: navegación adaptable, cabecera, tarjeta de recomendación, tarjeta de tarea, chip de estado/prioridad, evento de agenda, indicador de saldo, botón principal/secundario, campo de texto/fecha/hora, estados de carga/vacío/error y aviso de operación pendiente.

Mantener feedback visible y accesible sin depender de animación o color. Estados: normal, focus, disabled, loading, confirmación, fallo recuperable y fallo definitivo. No afirmar éxito antes de confirmación. Los avisos que permiten recuperar una escritura no deben desaparecer automáticamente. No reemplazar controladores de sesión por estado local de widgets que se pierde al navegar. Para diálogos/hojas inferiores, controlar altura, scroll, SafeArea y teclado. Mantener cadenas en español claro y nombres consistentes.

Galería explícita de diseño con fixtures sintéticas: paleta, tipografía, botones, campos, tarjetas, estados, prioridades, indicadores, navegación y calendario de muestra. No conectar a Supabase ni sustituir main. Incluir evidencia de dimensiones móvil/escritorio y comandos reproducibles. No usar capturas con datos privados.

## 6. Secuencia de PRs

| Etapa | Alcance | Límite |
|---|---|---|
| 1 | Identidad, tema y galería de componentes | Sin rediseñar flujos ni navegación funcional todavía |
| 2 | Navegación adaptable, cuatro destinos, autenticación | Agenda contenedora de vistas existentes; preservar enlaces, formularios y estado |
| 3 | Hoy y recomendaciones | Conservar HU-09/10/11/12 y estados de recuperación |
| 4 | Tareas y registrar avance | Coordinar con #59 y adaptación de cliente; no cambiar saldo/reglas |
| 5 | Agenda: Mi día, Horario semanal, filtros y + Añadir | Reutilizar servicios y CRUD; no migraciones |
| 6 | Materias, perfil, preferencias y actividades personales | No añadir persistencia fuera de contratos |
| 7 | Auditoría móvil, accesibilidad y regresión | Pruebas reales después de integración HTTPS para cerrar #17 |

Un PR por alcance, desde origin/main actualizado y worktree independiente. No tocar `pacm/feat/tasks-ui` ni otros worktrees. La líder aprueba cambios a dependencias, arquitectura y contratos. Ramas propuestas sujetas a AGENTS.md. No cerrar historias funcionales por tener solo interfaces con fakes. Backend de interacciones pendiente #26, #28, #59 y #12 y adaptación del cliente según acuerdos. El trabajo visual puede avanzar en paralelo sin activar los adaptadores antes de tiempo.

## 7. Criterios de aceptación y validación

- [ ] Identidad coherente; nombre visible CampusFlow sin renombrar paquete Dart; sin marca oficial UPSA no autorizada.
- [ ] Cuatro destinos y todos los flujos previos accesibles; navegación contextual y retorno correctos.
- [ ] 320/360/390/430 px sin overflow accidental, teclado virtual y texto ampliado utilizables.
- [ ] Tablet/escritorio y orientación horizontal adecuados; calendario semanal legible con alternativa diaria.
- [ ] Contraste, foco, etiquetas semánticas, teclado, áreas táctiles y mensajes de error verificados.
- [ ] Agenda presenta correctamente clases y actividades, incluidas coincidencias; filtros no cambian disponibilidad.
- [ ] PDF mantiene confirmación y vigencia; actividades mantienen vigencia, CRUD y semántica de bloqueo.
- [ ] Recomendaciones, decisiones, votos, registro de avance y reintentos preservan contratos.
- [ ] No mostrar métricas falsas, datos de otra cuenta ni saldos históricos como actuales.
- [ ] `flutter analyze`, `flutter test`, `flutter build web`, `git diff --check` y pruebas de widgets específicas ejecutadas; reportar omitidas y motivos.
- [ ] Pruebas visuales en Chromium móvil y escritorio; prueba real en Android Chrome e iOS Safari cuando haya acceso, con HTTPS para cierre HU-16.
- [ ] Piloto con estudiantes: comprobar sin ayuda importar PDF, encontrar el horario, añadir gimnasio, localizar disponibilidad, registrar avance y valorar una recomendación. Registrar problemas observados, no inventar resultados.

## 8. Referencias internas y decisiones pendientes

- [HU-16 #17](https://github.com/paolacrispin/campusflow/issues/17): criterios de navegador móvil y HTTPS.
- [HU-08 #9](https://github.com/paolacrispin/campusflow/issues/9): disponibilidad calculada con clases y bloqueos.
- [Contratos de datos](https://github.com/paolacrispin/campusflow/blob/main/docs/02_DATA_CONTRACTS.md): bloques, vigencias, disponibilidad y recomendaciones.
- [Contratos de interacciones](https://github.com/paolacrispin/campusflow/blob/main/docs/11_STUDY_INTERACTIONS.md): decisiones, sesiones, voto, idempotencia y saldo.
- [AGENTS.md](https://github.com/paolacrispin/campusflow/blob/main/AGENTS.md): restricciones de agentes.
- [PR #60](https://github.com/paolacrispin/campusflow/pull/60), [#61](https://github.com/paolacrispin/campusflow/pull/61), [#62](https://github.com/paolacrispin/campusflow/pull/62): interfaces de interacciones fusionadas.

Pendientes: recursos finales del logotipo, licencias de fuentes, auditoría completa de contrastes, implementación y pruebas de accesibilidad, alcance de selección múltiple/series de actividades, verificación de indicadores con datos disponibles, integración real y piloto. Este manual no autoriza nuevas funcionalidades fuera del MVP ni constituye evidencia de pruebas ejecutadas.

## Anexo · Galería de la etapa 1

Ejecuta desde este worktree:

```bash
flutter pub get --enforce-lockfile
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8174 \
  --target tool/design_system_gallery.dart
```

Abre `http://127.0.0.1:8174`. **Identidad** muestra los colores, la escala y las cuatro variantes conceptuales. **Componentes** permite validar un formulario de fecha y hora y accionar una tarjeta de ejemplo. **Estados** permite recorrer un aviso pendiente y reintentar. **Navegación y agenda** incluye una barra o un rail de muestra y un calendario con vista diaria y semanal. Los datos de la galería viven en memoria.

`lib/design_system/` concentra los tokens, el tema Material 3, el símbolo vectorial y los componentes reutilizables. El tema se aplica al arranque y a la aplicación. La reorganización de la navegación y la adopción de los componentes en pantallas funcionales pertenecen a las etapas siguientes.

Inter y Plus Jakarta Sans se empaquetan como archivos TTF estáticos para los pesos de la escala. Ambas familias traen su licencia SIL Open Font License 1.1 en `assets/fonts/`. Las fuentes no se solicitan a la red en tiempo de ejecución. [Inter](https://github.com/google/fonts/tree/main/ofl/inter) · [Plus Jakarta Sans](https://github.com/google/fonts/tree/main/ofl/plusjakartasans)

Las combinaciones de texto principales y semánticas se prueban con el umbral WCAG AA de 4,5:1. La verificación de la etapa 1 cubre la galería y sirve como base para la auditoría posterior de las pantallas funcionales. [WCAG 2.2, criterio 1.4.3](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)
