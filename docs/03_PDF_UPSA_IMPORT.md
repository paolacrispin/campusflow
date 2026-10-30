# 03 — Importador PDF UPSA: alcance y primer experimento

## Evidencia disponible
Se inspeccionó **un PDF real UPSA** de 2 páginas, con texto recuperable. La primera contiene catálogo de materias (código + grupo + nombre) y cuadrícula lunes-sábado; la segunda contiene recordatorios que NO representan clases. La extracción experimental anterior produjo 13 bloques para ese único archivo; aún falta reproducirla **en Flutter Web** y contrastar otros documentos.

**El PDF real no se incorpora al repositorio:** contiene datos identificativos. Tampoco se incluye una copia redaccionada, ya que tapar visualmente el nombre puede dejarlo recuperable en la capa de texto.

## Hito de factibilidad en 48 horas
1. Instalar Flutter Web, abrir PDF de prueba en navegador Android/desktop.
2. Agregar `pdfrx` en rama `spike/pdf-upsa` verificando requisitos del paquete en la versión real del SDK.
3. Extraer texto estructurado (texto, cajas/posiciones y página).
4. Detectar encabezado y límites de la tabla en página 1.
5. Construir una lista de celdas de día/horario; verificar manualmente 13 bloques del PDF de prueba.
6. Asegurar que ningún horario de atención en página 2 se guarde como clase.
7. Medir tiempo y memoria en móvil objetivo; documentar biblioteca y versión.
8. Dejar evidencia de tests sin publicar el PDF privado.

## Parser determinístico
- Reconocer plantilla por código y estructura, no por nombre del estudiante.
- Localizar catálogo por encabezados SIGLA / MATERIA / DOCENTE.
- Leer celdas por posición/columnas; no confiar en orden lineal del texto.
- Identificar sigla, grupo, aula, inicio y fin; enlazar catálogo por `(sigla, grupo)`.
- Normalizar días ISO y horas a minutos.
- Si hay ambigüedad, registrar issue y enviar a corrección; **nunca inventar horarios**.
- Página 2: ignorar recordatorios y atención de programas.
- Solicitar vigencia del semestre al estudiante; no inferirla del timestamp del PDF.

## UX
Seleccionar archivo → validar tamaño y tipo → extraer → detectar plantilla → preview de clases editable → mostrar errores/solapamientos → confirmar vigencia → guardar lote.

**Fallback obligatorio:** ingreso manual de bloques cuando el PDF es imagen, desconocido, corrupto o no extraíble.

## Límites propuestos (ajustables tras medir)
Una plantilla UPSA digital, hasta 5 MB y 5 páginas; no PDF protegido, no OCR, no multiformato, no garantía de total exactitud. Los límites no están técnicamente medidos todavía.

## Tests iniciales imprescindibles
PDF válido, escaneado, corrupto, plantilla desconocida, fila ambigua, grupo duplicado, clase repetida, sábados, viernes sin clases, bloque que ocupa varias celdas, segunda página con horarios no académicos, preview cancelada, idempotencia y aislamiento multiusuario.

## Criterio stop/go
Si en 48 horas no se pueden reconstruir los 13 bloques del documento de referencia en Flutter Web con precisión suficiente, no retrasar el MVP: habilitar edición manual primero y tratar parser automático como P1 o cambiar motor con ADR firmado por líder.
