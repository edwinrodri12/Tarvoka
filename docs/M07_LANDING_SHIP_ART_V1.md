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


## 2026-12-02 — V1.1: continuidad de cubierta, mecanismos y daño

- Rama separada art/m07-v11-deck-rig-damage-20261202 desde 962cea9f, para no invalidar CI de #1037. No modifica M01 ni archivos compartidos.
- Cubierta extendida hasta la bisagra de proa, anchura ajustada al casco y rampa, superficie superior coincidente a y=.5075 y contacto a z=-1.56. Bisagras fijas independientes; ejes y rotores articulados separados de soportes, tres palas radiales.
- D0 limpio, D1 marcas, D2 fuego/humo, D3 intensidad superior/restos, D4 hundimiento y ocultación al final; reparación restablece transformaciones, animaciones periódicas sin asignaciones nuevas y rechazo de fases no finitas. Efectos son prototipo de acabado, no aprobación visual.
- Diagnóstico matemático independiente: reconstrucción del algoritmo del casco con 92 triángulos, 138 aristas, 0 aristas no manifold ni orientación inconsistente, volumen orientado -2.847524575, área mínima .0104167197. Contacto de rampa/cubierta sin brecha (error numérico <1e-15). No equivale a ejecutar Godot.
- Regresión ampliada a continuidad, soporte fijo, daño, hundimiento, reparación y diez vistas reales. CI y prueba de materiales/renderizado siguen pendientes. No se cambió el presupuesto de juego ni se integró el visor. Límite provisional de inspección de la prueba sube de 3000 a 4500 triángulos para incluir todos los FX preasignados; pendiente medir conteos reales.
- Próximo paso: comprobar #1037, corregir defectos, aplicar V1.1 sobre rama validada y ejecutar QA nativa; luego refinar puente/casco, FX y visor compartido.


## 2026-12-02 — V1.2: exterior y superestructura

- Commit be8b9856: tres sólidos octogonales biselados para bloque de popa, puente y techo, sustituyen cajas rectangulares. Cristales frontales ajustados a la cara plana; bordas y hombros de proa bajan hasta penetrar casco .015; registros laterales se embeben .003 en borda. Remates, amarres y puerta de servicio solo LOD13.
- Superficie antideslizante original 64x64 RGB8 con mipmaps y proyección triplanar, compartida por cubierta/rampa en LOD8/13 y entre instancias, sin geometría ni textura nueva para LOD6. Pigmentos oficiales intactos.
- Reconstrucción matemática independiente de los tres sólidos: 28 triángulos/42 aristas cada uno, 0 aristas no manifold o inconsistentes; volúmenes orientados -.5784525, -.2036295, -.0593055; áreas mínimas .024925514, .011773328, .003500179. Solape frontal de vidrio .002; margen al chaflán .025. No es validación real de Godot.
- Regresión ampliada en 541e12e7 y workflow alineado en 2784765f: verificar las cuatro mallas cerradas, contacto, texturas, LOD, estados D0–D4 y 10 capturas. Pendiente ejecución nativa y revisión visual. V1.0 #1037 sigue como referencia en CI. V1.2 queda en rama de seguimiento sin alterar main ni M01. Próximo: validar candidato original y luego esta rama, corregir según PNG reales, desarrollar impactos y humo mejorado, conectar al visor compartido sin cambios de reglas.
