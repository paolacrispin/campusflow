# Prompt para agente — HU-02/03/04 · importar horario UPSA

Actúa como desarrolladora Flutter Web. Lee `AGENTS.md`, `docs/00_MVP_SCOPE.md`, `docs/02_DATA_CONTRACTS.md` y `docs/03_PDF_UPSA_IMPORT.md`.

Implementa SOLO un spike del importador PDF UPSA dentro de `lib/features/import_schedule/` con tests en `test/import_schedule/`. Debe extraer texto/posiciones con biblioteca realmente compatible con el SDK local, detectar catálogo/columnas, obtener bloques día-código-grupo-aula-inicio-fin y devolver un draft de dominio; NO hacer escrituras Supabase. El PDF real se utiliza localmente, NO se sube a Git ni a servicios externos. Evalúa el archivo de referencia con 14 bloques (incluye un grupo con dos periodos consecutivos el mismo día, que cuentan como bloques separados) y confirma que la página de recordatorios no produce horarios. Si no puede detectarse de forma fiable, informa límites y propone fallback manual. No inventes datos de clases no reconocidas.

Entregables del PR: API elegida con versión instalada, código, tests realmente ejecutados, evidencias anonimizadas, diferencias esperadas/actuales, problemas pendientes. No cambies stack ni contratos sin solicitar aprobación de la líder.
