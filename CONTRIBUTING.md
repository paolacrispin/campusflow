# Guía para contribuir

- Abrir una rama para cada historia: `feat/hu-02-pdf-picker` o `fix/pdf-layout`.
- Mantener PR pequeños; título `HU-XX: resumen`.
- Antes del PR ejecutar `flutter analyze`, `flutter test`, `flutter build web`.
- Usar fixtures sintéticos; PDFs reales y claves nunca se versionan.
- Si un cambio exige alterar `docs/02_DATA_CONTRACTS.md` o una migración SQL, explicar justificación y obtener aprobación de la líder.
- Revisar PR de la otra desarrolladora, no confiar ciegamente en cambios generados por agente.
- Resolver conflictos y re-ejecutar checks antes de integrar.
