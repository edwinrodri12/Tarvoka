# Campamentos tácticos — fase V1 de integración

El Estudio 3D único ya se publicó con los cuatro modelos (run 45306126869). Este PR independiente empieza la lógica real sin introducir clases jugables ni alterar las estadísticas de unidades existentes.

- Un especialista exclusivo construye en su casilla de tierra, consume su acción y créditos, y permanece vivo. Máximo combinado de tres campamentos por facción. Sin solapamiento con edificios permanentes, relés u otros campamentos.
- El identificador jugable existente `engineer` (G05) corresponde al constructor defensivo. Las otras tres identidades están definidas en el arte, pero aún no disponen de perfil jugable aprobado.
- El estado opcional `camps` conserva propietario, tipo, posición, HP y visión. JSON v1 sigue siendo compatible con partidas antiguas; entradas malformadas, duplicadas, en agua o solapadas se rechazan.
- Defensa: +2 cobertura exclusivamente contra ataque terrestre de una unidad que ocupa su campamento amistoso. El mismo cálculo alimenta ataque real, contraataque, predicción pública e IA.
- Reconocimiento: visión sin ocupante, radio explícito de escenario, misma oclusión del terreno. Ocultar campamentos enemigos fuera de visión en la observación de IA.
- No se fija el precio de construcción, HP ni radio de reconocimiento: el API recibe un perfil **interno de escenario** explícito. Los números de los tests son únicamente fixtures, no balance de lanzamiento. El HUD no expone aún construcción ni altera partidas normales.
- Pendiente antes de activación pública: perfiles jugables del francotirador, logístico a pie y médico, tabla de construcción definitiva, objetivo/destrucción atacable, servicios de suministro/curación al terminar turno, modelos de mapa y UI/IA de construcción. Sin ingresos ni producción en campamentos. No publicar APK con esta integración parcial como funcionalidad terminada.

## Reanudación 2026-12-02
Se recupera el PR #693 sobre main `3abfea8` (clima V21 integrado, optimización IA/LOS y combate conservadas). Se adaptan los cinco sitios de previsión de IA, los golpes y contraataques con copias superficiales optimizadas y la visión por diamante. Sin modificar balance ni activar HUD. Pendiente CI y servicios.

### Servicios tácticos V1.1
Se añade `CampServices.gd` y el contrato opcional `BattleSession.end_turn(state, camp_service_policy)`; no hay activación estándar. Solo la unidad terrestre aliada viva que ocupa el campamento recibe servicio; suministros usan el precio de munición/combustible existente y la recarga parcial asequible; médico solo identidades de infantería con HP máximo conocido y perfil interno explícito. Un servicio por campamento por turno, sin modificar ingresos ni producción, no afecta unidades cercanas o enemigas. Los valores médicos de prueba 2 PV/40 créditos son fixtures, no tabla comercial aprobada. Pruebas de ocupación, coste, saldo limitado, turno y guardado. Pendiente CI, perfiles jugables restantes, destrucción, HUD/IA y visuales reales de batalla. No se introduce una nueva clase de edificio.

### Presentación táctica 3D V1.2
`BattleTerrain3D` renderiza campamentos persistentes con la factoría nativa aprobada LOD8 (sin nueva escultura). Tamaño calculado desde AABB de mallas visibles; cuando hay ocupante público usa franja posterior compacta sin mover la unidad lógica. Solo muestra campamentos propios conocidos o enemigos actualmente visibles, nunca nuevos campamentos a partir de información oculta. El daño visual se deriva del HP existente. QA dedicada exige mallas reales, escala y propiedad, una captura OpenGL, ocupación y ausencia de fugas de niebla. No se declara acabado visual hasta ejecutar CI e inspeccionar PNG, en especial convivencia con vehículos ocupantes. Aún no hay HUD/órdenes para construir ni ataques directos al campamento. Los modelos aprobados se conservan.
