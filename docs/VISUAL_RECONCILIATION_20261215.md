# Reconciliación visual 3D — entrega para Codex, 2026-12-15

Base exacta 9e48d969a1fb2a6cad1dc5582354b7ca14fb4e3d, rama integration/qa-playable-43-b24c4c4. No se cambia ninguna regla, perfil táctico, geometría aprobada, audio, APK ni publicación de Pages en esta entrega. La corrección G13 comparte el modelo y los controles V69 con el alias jugable mobile_aa conservando sus índices y el ID de rol. La prueba existente de inventario ahora exige paridad de geometría, controles y activación de animación. A05 es el código oficial del helicóptero; A01 es el dron de reconocimiento.

## Inventario histórico del visor nativo (29 entradas)

Esto reproduce la medición de Codex, no una nueva ejecución ni el catálogo de Pages. Los rótulos pueden diferir de la revisión del modelo. Los recuentos de mallas no equivalen a calidad.

| Rol | Medición y etiqueta en base |
| --- | --- |
| line | ★ INFANTERÍA BÁSICA · Guardia meshes=108 buttons=11 actions=11 |
| scout | Boceto anterior · Rastreador meshes=115 buttons=11 actions=11 |
| apc | Bastión P06 · V25 meshes=859 buttons=17 actions=17 |
| tank | Tanque G09 · V32 FINAL meshes=391 buttons=12 actions=12 |
| mlrs | G11 Lanzador · V33 meshes=616 buttons=18 actions=18 |
| attack_heli | Helicóptero A01 HAT-29 · V14.15 meshes=795 buttons=15 actions=15 |
| fighter | A07 · Caza multifunción · V3.27 EN REVISIÓN meshes=80 buttons=12 actions=12 |
| destroyer | Destructor meshes=113 buttons=0 actions=0 |
| aa_mobile | G13 · AA V69 · bocachas y anclajes mecanizados meshes=134 buttons=8 actions=8 |
| mobile_aa | Antiaéreo móvil meshes=41 buttons=0 actions=0 |
| ew_mobile | G15 · Guerra electrónica · V11C FINAL meshes=751 buttons=31 actions=31 |
| logistics_mobile | G16 · Logística blindada 6×6 · V6 FINAL meshes=495 buttons=25 actions=25 |
| infantry_urban | Boceto anterior · Guardia urbana meshes=111 buttons=11 actions=11 |
| infantry_defense | Boceto anterior · Guardia defensiva meshes=113 buttons=11 actions=11 |
| infantry_antitank | Boceto anterior · Rompedor meshes=103 buttons=11 actions=11 |
| infantry_engineer | ★ CAMPAMENTO DEFENSIVO · Ingeniero meshes=311 buttons=13 actions=13 |
| infantry_sniper | ★ CAMPAMENTO RECONOCIMIENTO · Francotirador meshes=119 buttons=11 actions=11 |
| infantry_logistic | ★ CAMPAMENTO SUMINISTROS · Logístico a pie meshes=115 buttons=11 actions=11 |
| infantry_medic | MÉDICO · V93 EN REVISIÓN meshes=151 buttons=11 actions=11 |
| infantry_commando | ★ UNIDAD ESPECIAL · Comando FS-24 meshes=121 buttons=11 actions=11 |
| uav_recon | A01 · Dron de reconocimiento · V30 FINAL meshes=54 buttons=9 actions=9 |
| fpv | A02 · Dron FPV · V31 EN REVISIÓN meshes=37 buttons=9 actions=9 |
| patrol | Patrullero meshes=64 buttons=0 actions=0 |
| bomber | A08 · Bombardero táctico · V1.11.0 meshes=128 buttons=12 actions=12 |
| missile_boat | M02 · Lancha misilera · V1.4.6 EN REVISIÓN meshes=105 buttons=13 actions=13 |
| submarine | M06 · Submarino · V1.5.8 EN REVISIÓN meshes=44 buttons=15 actions=15 |
| ucav | A04 · Dron de combate · V1.4.0 EN REVISIÓN meshes=18 buttons=13 actions=13 |
| transport_heli | A06 · Helicóptero de transporte · V1.2 EN REVISIÓN meshes=131 buttons=15 actions=15 |
| loitering | A03 · Munición merodeadora · V1.6.0 EN REVISIÓN meshes=10 buttons=12 actions=12 |

## Catálogo y rutas navales

MILITARY_UNIT_CATALOG.md enumera 32 códigos (G01–G16, A01–A08, M01–M08); UNIT_ROSTER_AUDIT_V02.md distingue familias y perfiles absorbidos. No contar M09 propuesto como aprobado ni contar alias del visor como nuevas unidades. Infantería especializada del visor es adicional a esa lista histórica. No sustituir un modelo por un boceto ni alterar el catálogo para resolver una diferencia de presentación.

| Código | Rol táctico | Procedencia / estado comprobado de fuente |
| --- | --- | --- |
| M01 | patrol | docs/M01_PATROL_ART_V1.md: V1.21 aprobada; fábrica UnitModels3D, controles propios en CampUnifiedStudioAdapterV1.gd.txt |
| M02 | missile_boat | M02MissileBoatV1.gd 95d0023145f021e6b1ea85a64f15dae5dc79d0cf; visor base V1.4.6 |
| M03 | corvette | M03CorvetteV1.gd b2a1db8fe65dd79a6a1ad08359ccaba08d2c795b; tablero con recibos y controles de composición; candidato de batching 8d4fc0067c872239b3916e0460805dbabf6deab5 debe compararse con mejoras posteriores, no restaurarse ciegamente |
| M04 | frigate | M04FrigateV1.gd d08edc7c6340da1df503a37d29f2e719d3fa3328 coincide con #1787 y aprobación #1835; marcador M04InspectionV13 y compositor posterior ya presentes |
| M05 | destroyer | docs/DESTROYER_ART_V17.md: V1.36 congelado; controles propios en CampUnifiedStudioAdapterV1.gd.txt |
| M06 | submarine | M06SubmarineV1.gd 44626557b6dc3c0121cad10801ada48ec53f6b82; visor base V1.5.8 |
| M07 | landing_ship | M07LandingShipV1.gd 24496daf151fd11e5b2a3b6f2918ba7631e709a8; overlay V1.6 de inspección y controles presentes |
| M08 | usv | M08SurfaceDroneV1.gd d09c5932aa88f443942610b8897c5bae56b2c616; compositor exige inspección V1.7 / táctico V1.3 |

M03/M04/M07/M08 no figuran en UnitModels3D.ROLES de 29 entradas, pero los cuatro están en BattleTerrain3D y Battle3DMapView; el visor publicado agrega roles y controles mediante el adaptador Camp y overlays. No añadirlos simultáneamente a ROLES sin reconciliar índices, navegación, Android y composición. M01/M05 sin botones genéricos en prueba nativa no significa ausencia de controles en el host público. M04_SHARED_STUDIO_RECONCILIATION.md confirma la adaptación M04 sobre M08 V1.7/V1.3; no copiar el antiguo #1787 completo.

## Próximo paso exacto

1. Ejecutar importación Godot 4.3 y tests/test_studio_model_inventory.gd en esta rama, además de las pruebas G13 específicas. Comparar captura G13 original y alias, con las ocho facciones. La ejecución nativa está pendiente.
2. Componer el host público desde la misma revisión siguiendo .github/workflows/tarvoka-3d-pages.yml (Camp, M07, M08, M04). Ejecutar suites dedicadas M01–M08 en el host compuesto y auditar studio-version.json y recibos; verificar navegación por selector, no sólo URL directa. No desplegar desde un checkout histórico. Confirmar URL pública y paquete exacto después del despliegue autorizado.
3. Guardia: #1782 ea184b561e64c1aafdedf81a49033697e10f119f es candidato amplio (214 archivos en compare desde su ancestro), no reemplazar BastionStudioAdapter completo; reconciliar exclusivamente módulos/overlay y pruebas con el host actual. #1768 es referencia previa; revisar ingeniero, médico, francotirador, logística y comando con fuentes de mayor calidad antes de volver a modelar. Los cuatro rótulos de boceto de la base siguen pendientes.
4. Recuperar renders y métricas de edificios, ciudades, campamentos, biomas y clima mediante sus pruebas de origen y visor compuesto. Revisar docs/WEATHER_BIOMES_V21.md; no reactivar edificios retirados. Android: contrastar #1839 con el frente de plataforma; no modificar sus archivos sin coordinación.
5. A03 #1833 y #1840: preservar el hotfix de importación y revisar candidato artístico pendiente; A08 #1736 y M04 #1835 ya tienen fuentes integradas en la base según los registros. No duplicar aportes de audio #1838 ni trasladar archivos compartidos antiguos.

Limitación: acceso GitHub por conector, sin clon local, sin Godot ni navegador WebGL en el entorno. Comprobación de fuente y anclas solamente; no hay captura nueva, mediciones Android ni prueba de publicación. No equivale a cierre comercial.

## Continuación: recuperación M03 V1.39
- Comparación exacta de fuente: el blob b96414b8bc5b1d1871b79843b56534e85578cdfa de #1742, al retirar exclusivamente la función de agrupación táctica y su fábrica, es idéntico al blob base b2a1db8fe65dd79a6a1ad08359ccaba08d2c795b. La prueba táctica histórica, al retirar exclusivamente los nuevos controles de agrupación, también es idéntica a la actual. Se reutilizan los tres blobs exactos de modelo y pruebas; en BattleTerrain3D se cambia una sola llamada a build_tactical, preservando native_quality_lod y todos los cambios de audio/IA/Android. No modificar escenas de inspección ni reglas.
- Evidencia histórica: run 49076387337 y 49076692931 SUCCESS; 36 corbetas, 6 comparaciones RGB exactas, 144 draw calls menos por fase. No son mediciones nuevas ni FPS de Android. Se programa reproducción exacta en esta rama con las pruebas de flota, niebla, combate y capturas, sin publicación. #1742 sigue siendo referencia; no fusionar dos veces el mismo aporte.
- QA del visor nativo reforzada con timeout, importación explícita --quit, comprobación de errores, render GL por software y marcador PASS obligatorio. No se declara resultado hasta recibir CI.

- Resultado de CI 49627214525 SUCCESS (job 152838198525, commit 2c670dd1): 29 roles, G13 alias 134 mallas y 8 botones/acciones, iguales al original; la prueba del radar y metadato V69 pasó. El log aún mostraba A01 al reconstruir helicóptero: corregidas las dos rutas restantes y añadida comprobación de etiqueta y detalles. No se declara resultado del nuevo commit antes de CI.
- Añadido gate de composición naval sobre las fuentes reales actuales, no un despliegue: ejecuta las pruebas existentes de reversión M07/M08/M04, stagers con recibos y negativos, navegación pública por alias. El workflow no requiere tokens de publicación. El visor público no fue accesible mediante la consulta HTTP de esta sesión; no certificar contenido vigente.

## M05: continuidad de hundimiento en el visor publicado
El adaptador anterior aplicaba D4 a 0.45 después de cualquier cambio de facción/LOD, aunque el hundimiento hubiera terminado. Se registra la fase visual exacta en el mismo modelo, igual que el patrullero; la sustitución preserva esta fase y el ciclo ambiental de humo/fuego, construye primero el candidato y solo retira el anterior si es válido. No cambia HP, movimiento, modelo, materiales, valores ni reglas de combate. Se añade test nativo de 27 transiciones de LOD (neutral + 8 facciones × 3 fases) y reparación. Se conservan overlays M03/M04/M07/M08; gate de composición pendiente. No afirmar despliegue ni prueba WebGL hasta CI correspondiente.
