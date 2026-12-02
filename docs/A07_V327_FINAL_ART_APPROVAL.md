# A07 — Caza multifunción V3.27 FINAL artístico

Fecha: 2026-12-02. Aprobación explícita del usuario: finalizar el A07, integrarlo al proyecto y comenzar otra unidad. Se congela el diseño V3.27 integrado en main; no reabrir por pulidos marginales ni cambiar mecánicas/estadísticas.

- Integración artística: e77a4f298cfd1390c35a66fa79077b447cccc3ad.
- Integración de optimización y auditoría: 3abfea859ee5ef192c223fe246c32aa706ee2e38.
- QA nativo de main exacto: https://github.com/edwinrodri12/Tarvoka/actions/runs/46948570376 (success).
- Candidato b792170: 26/27 workflows, 94 PNG auditados, 16 regresiones offline, 36 controles y 112 ajustes; Godot, WebGL y Android superados según registro de integración. Fallo histórico independiente G13 V11 #755.
- Visor único: https://edwinrodri12.github.io/Tarvoka/ (publicación exacta de esta revisión no comprobada en esta sesión).
- Archivos productivos y pruebas ya integrados: scripts/ui/UnitModels3D.gd, tests/test_fighter_native_v1.gd, tests/test_a07_fighter_shared_studio.gd, tests/test_a07_live_battle_actions.gd, .github/workflows/tarvoka-a07-fighter-native.yml.
- PRs #1049/#1050 (V3.28 experimentales) no forman parte de la versión aprobada. No integrarlos salvo defecto técnico reproducible, revisión aislada y pruebas nuevas. Mantener evidencias históricas.
- Pendiente técnico transversal: medición de FPS/memoria en teléfono físico y prueba comercial global; no afirmar resultados de hardware no medidos. No bloquea el cierre artístico.

Siguiente unidad asignada: A08 (bombardero táctico, familia existente y rol bomber), que conserva las reglas del catálogo. Desarrollo inicial aislado; no duplicar A07 ni tocar trabajos simultáneos de infantería, M01 o M07.
