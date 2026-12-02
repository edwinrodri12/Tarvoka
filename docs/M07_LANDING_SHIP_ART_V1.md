# M07 — Buque de desembarco, candidato nativo V1.0

Fecha: 2026-12-02. Área de arte naval. M01 V1.21 aprobada expresamente por el usuario y congelada; integrada en main 0188cc1e. El PR #1035 conserva exclusivamente la corrección técnica de continuidad/evidencia, pendiente de CI. No reabrir su diseño sin defecto real.

## Alcance y dependencias

- M07 es familia mantenida en MILITARY_UNIT_CATALOG.md, UNIT_ROSTER_AUDIT_V02.md y CAMPAIGN_TECH_LEVELS_V1.md, prevista en C15. M02 y M04 son perfiles de otras familias, no nuevas clases independientes.
- Se selecciona M07 por su silueta y función diferenciadas. No se cambian catálogo de reglas, capacidad, estadísticas, guardados, economía ni campaña. Sin duplicar M01/M05.
- V1.0 es un modelo 3D nativo editable en Godot, no un render conceptual ni una unidad comercial aprobada. Casco ancho biselado cerrado, cubierta de carga abierta, puente de popa, ocho pigmentos oficiales más neutro, rampa articulada, radar, propulsores y estela. Tres niveles visuales (6/8/13). Acciones visuales idle/move/deploy/recover; no embarque real todavía.
- Archivos: scripts/ui/M07LandingShipV1.gd, tests/test_m07_landing_ship_v1.gd, .github/workflows/m07-native-qa.yml.
- QA programada: 27 combinaciones, topología de 92 triángulos del casco, orientación/volumen, materiales opacos, límites geométricos, rotación de rampa, rechazo de fase no finita, cuatro vistas nativas y dos vistas de rampa, hashes. Las pruebas de Godot y la revisión visual están pendientes al crear este registro.

## Reanudación

1. Ejecutar y revisar CI nativo y los seis PNG reales. Corregir silueta, juntas, accesos, proporciones y contacto de rampa según evidencia.
2. Esculpir detalles y materiales de calidad Bastion; añadir D0–D4, impactos y hundimiento, y validar presupuesto móvil/instancias.
3. Integrar el modelo en la fábrica y el visor 3D único con controles nativos específicos, conservar el catálogo/roles existentes y probar WebGL escritorio/móvil. No declarar publicación hasta verificar Pages.
4. Evaluar integración al juego con las reglas de transporte ya vigentes, sin inventar nuevas mecánicas ni modificar estadísticas aprobadas. No declarar embarque/descarga jugable por una animación del visor.

Rama: art/m07-landing-ship-v1-20261202. Este registro no equivale a aprobación comercial ni a pruebas físicas Android.
