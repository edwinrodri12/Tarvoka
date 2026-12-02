# TARVOKA — Infantería V2, anatomía y acabados 3D (2026-11-20)

**Estado:** diseño implementado en rama de revisión PR #640. No aprobado visualmente; no fusionar sin renders, QA Godot y revisión Android. V1 y V2 están dentro del mismo repositorio y del MISMO Estudio 3D original, sin generar otro visor.

## Corrección del problema principal de V1

La primera maqueta tenía un chaleco rectangular, un macromódulo de mochila oscura, botas cuadradas, extremidades rígidas y el fusil apuntaba de lado sin contacto visual convincente con las manos. La V2 no añade una imagen de concepto: **sustituye físicamente estas superficies por nuevos MeshInstance3D nativos**.

- Torso: placa pectoral 3D de ocho lados, biselada y con tapa posterior; correas, bolsillos, cierres y parche central de facción.
- Mochila: volumen curvo con catorce secciones, cinchas, cremallera, bolsillos opcionales y banda trasera de facción. La caja opaca V1 se oculta, nunca se deja superpuesta.
- Anatomía: muslos, pantorrillas, mangas y antebrazos con volumen cerrado y conicidad; nuevas botas, punteras, suelas, manos enguantadas y dedos individuales en LOD13.
- Cabeza: casco cerrado facetado, auriculares, mejillas, protección de mentón, visor macizo de roughness 0.085 + clearcoat, marcas físicas opcionales de daño D3/D4.
- Arma: guardamanos, riel, empuñadura, marcas y ranuras auténticas en 3D; se reorienta ~67° para apuntar al frente. Los brazos elevan las manos hacia el arma.
- Variantes: perfil urbano con escudo facetado, defensivo con coraza extra y hombreras, explorador con sensor dorsal, antiblindaje con carga extra e ingeniero con herramientas visibles.
- Ocho facciones oficiales: etiquetas en pecho, casco, escudo, espalda, arma y cinchas; tela y blindaje militar con tonos distintos a las marcas de identidad.
- El trabajo **no cambia** el esquema de 24 familias, las mecánicas de captura ni la producción; los kits urbano y defensivo siguen siendo configuraciones visuales de G01. G03, G04 y G05 permanecen diferenciados.

## Código

| Archivo | Función |
| --- | --- |
| `scripts/ui/InfantryFamilyV1.gd` | Rig base, seis perfiles y marcas de daño |
| `scripts/ui/InfantrySculptFinishV2.gd` | Mallas orgánicas cerradas, PBR, acabado especializado y poses de manos |
| `scripts/ui/UnitModels3D.gd` | Construcción V1 → V2 para LOD13 y LOD8 y continuidad de poses |
| `scripts/ui/BastionStudioAdapter.gd` | Mismas pestañas, cámaras, selector de rol y materiales V2 |
| `tests/test_infantry_family_v1.gd` | Comprobaciones de regresión V1 |
| `tests/test_infantry_family_v2.gd` | 96 combinaciones, daño reversible, brazos, PBR y 20 capturas verdaderas |
| `tests/test_studio_full_animation_inventory.gd` | Ahora reconoce animación real de Guardia, Rastreador y cuatro configuraciones |
| `.github/workflows/infantry-family-native-3d-qa.yml` | Godot 4.3 headless/software rendering, modelos V1/V2 y fotografías |
| `.github/workflows/tarvoka-3d-pages.yml` | Publicación del mismo visor web, incluyendo el nuevo script V2 |

## Criterios de aceptación

- [ ] Godot parser y tests de 96 instancias (seis roles × ocho facciones × dos LOD).
- [ ] Las veinte capturas no están en blanco y diferencian verdaderamente V1 frente a V2.
- [ ] Manos alineadas con arma en 360°, torso y espalda sin cajas sobredimensionadas; botas posan sobre suelo.
- [ ] Revisión visual por ocho facciones, sin huecos ni transparencias, sin interferencia de mochilas/escudos.
- [ ] Visor web nativo accesible con animaciones; APK Android medible sin penalización grave de FPS.
- [ ] Aprobación artística antes de fusionar a `main`.

### Nota de QA anterior

El runner V1 había pasado la auditoría de 96 instancias y 13 PNG, **pero el workflow de Pages de la V1 falló debido a un test que todavía esperaba que G01/G03 no tuvieran animaciones**. La V2 corrige esa expectativa en `tests/test_studio_full_animation_inventory.gd`; el resultado de la nueva compilación debe verificarse en CI. No se debe afirmar que el visor web está publicado hasta lograr éxito y revisar la URL real.


## V94 — especialista logístico, ajuste dorsal (2026-12-02)

Rama artística independiente sobre la revisión nativa V93 `310bed947d0b20b91951818fde4dd42991e74c9d`. No altera la candidatura de publicación del médico, el catálogo táctico ni sus reglas.

- La placa de identificación y las dos cinchas dorsales reutilizan sus nodos, pivotes y materiales originales. Sus tres cajas planas se sustituyen por mallas cerradas ajustadas mediante proyección sobre la mochila real, con relieve exterior de 0.012 y penetración interior de 0.006.
- Exclusivo del logístico LOD13; LOD8 y los demás perfiles conservan su construcción. Presupuesto previsto: 56 + 92 + 92 triángulos en sustitución de 36; delta +204 por instancia detallada, sin añadir nodos de malla.
- Validación geométrica independiente de Godot sobre la mochila reconstruida: 4752 muestras interiores por capa, contornos cerrados y orientados; relieve exterior 0.011957–0.012062, capa interior -0.006043 a -0.005938. No equivale a render nativo.
- Se añadieron aserciones nativas de geometría, anclajes, materiales, aislamiento de roles y rechazo de proyección fuera de la mochila. El workflow exige 324 imágenes (321 V93 + 3 macros dorsales V94). Pruebas nativas pendientes.
- Cambios: `f1a8dfb` geometría, `3f00ac9` QA, `1fff56f` workflow.
- Reanudación: comprobar parser Godot 4.3 y CI en el SHA exacto de la rama; revisar las tres macros y comparar recursos/aislamiento con el artefacto V93. No fusionar ni publicar hasta obtener resultados verificables. Mantener separada la aprobación visual y la implementación del perfil jugable.

### V94.1 — corrección previa al render

Nota histórica corregida por V94.2: la revisión V94.1 confundió cinco columnas con cuatro y puso 132 vértices en el gate. El valor correcto es 168; ver V94.2. Comprobación independiente del algoritmo de topología: 5 dimensiones de grilla, aristas opuestas exactamente una vez, sin caras duplicadas, fórmula de triángulos exacta; PASS. Se rechazan ejes no finitos, repetidos o invertidos. La insignia conserva su pintura original sin paleta de desgaste; sólo las cinchas de tela conservan sus etapas PBR. El trigger push de QA incorpora exclusivamente la rama V94. CI de 229f998: reglas 46936298231 y Android 46936298235 SUCCESS; Pages 46936298517 FAILURE con las 35 aserciones médicas heredadas V86/V87, no prueba de render V94. No afirmar aprobación Godot ni WebGL del cambio corregido.

### Auditoría comparativa V94.1

`tools/review_logistic_native_evidence.py` (Python + Pillow) valida 321→324 capturas V2, 17 capturas V1, 160 configuraciones, 952/960 valores de recursos idénticos y delta de +204 triángulos sólo en las 8 variantes logísticas LOD13. Máscara de formación (438,302,527,370), medida sobre PNG V93; fuera de ella no puede cambiar un píxel. No se permite modificar otro rol, las capturas LOD8, ni reutilizar una macro. 13 pruebas locales del auditor PASS, incluida decodificación RGB, transparencia y cambios fuera de máscara. Lectura del ZIP real V93 (321/17/160) PASS; la comparación contra V94.1 permanece pendiente. Ejecutar desde el repositorio: `python -m pip install Pillow`; `python -m unittest discover -s tools -p test_review_logistic_native_evidence.py`; `python tools/review_logistic_native_evidence.py baseline-v93.zip candidate-v94.zip`. No equivale a aprobación visual ni a validación del render candidato. No sustituir pruebas de Godot.

### V94.1 — gate de comparación automático (rama de arte)

La QA nativa ahora ejecuta las 13 pruebas Python y compara el ZIP candidato con el artefacto exacto V93 ID 15585996924 del run 46838459100, cuyo SHA-256 `53bd841f9ae516d36ebb113b393dde1dfdf8d00d63ca79a558d1a0dfc1da9591` coincide con el ZIP local. Se fija Pillow 12.3.0; permiso de Actions únicamente de lectura, sin publicar ni desplegar. Se conserva el recibo JSON en infantry-logs. Gate condicionado exclusivamente a la rama V94: no introduce dependencia de artefactos temporales en main. El artefacto de referencia vence el 16-dic-2026; si caduca, recuperar un paquete verificable con el mismo hash o reconstruir y validar referencia, no omitir la comparación. Pendiente ejecución real del workflow.

### V94.2 — presupuesto derivado de la rejilla real

La placa dorsal conserva sus cinco coordenadas X y tres Y, las cinchas tres X y ocho Y. V94.1 introdujo un error al contar cuatro columnas. Se corrige el gate de producción para derivar 12*(nx*ny-1) vértices de triángulo a partir de los ejes, sin modificar la geometría. QA nativa independiente exige 168/276/276 vértices; el auditor exige +204 triángulos netos por logístico LOD13 y rechaza el antiguo +192. Se comprobó localmente la enumeración de triángulos y orientación de aristas para seis grillas, incluidas las reales 5×3 y 3×8. Sin nuevo render Godot. El SHA del artefacto de referencia V93 se volvió a verificar localmente.

### V94.3 — evidencia nativa recuperada y diagnóstico de contacto

Run original 46936298218, job 143658767067: 32 fallos nativos (8 de paleta de la insignia y 24 de contacto), no de topología ni presupuesto. Artefacto 15637710468 SHA-256 abfd97843459078e4593e1219e14d5156cdb691cd1c8f96a5b139a3a14eda546 descargado y verificado íntegro: 324 PNG V2, 17 V1, tres macros reales. Inspección visual de las cinco vistas confirma placa curvada y cinchas visibles. El recibo nativo prueba +204 triángulos exactamente en 8 logísticos LOD13, restantes 152 configuraciones idénticas, 952/960 campos iguales y formación exacta fuera de máscara. El test de contacto ahora proyecta XY mediante baricéntricas escalares independientes del raycast de producción, con epsilon de borde 0.00002 y el mismo umbral físico 0.00004; añade calibraciones y diagnóstico de primer vértice fallido. Hipótesis de precisión de borde pendiente de confirmar en Godot; no se elimina ningún gate físico. La prueba anterior de material fue corregida en V94.1.

El auditor de comparación inter-run no debe confundir diferencias de rasterización con un cambio de malla: 67 capturas no objetivo presentan 6298 píxeles distintos, 598 con delta RGB máximo >8 y suma de deltas 52976. Máximos por imagen 228/38/5939. Se limita a 256/40/6400 por imagen y 7000/700/60000 agregados; conserva exactitud de máscara de formación, identidad de recursos, PNG opacos y macros distintas. La única captura logística del workflow V1 (infantry_infantry_logistic_f0.png) usa Models.build(...,13), no geometría V1, y es objetivo válido. Los otros 16 conservan el gate. 19/19 pruebas Python PASS y comparación de los dos ZIP reales PASS con dichos límites. Esto no prueba ausencia absoluta de cambios pequeños; el recibo mantiene native_geometry_approved=false y art_approved=false. No confundir resultado con el run nativo fallido. Reanudar con ejecución exacta de V94.3 y diagnóstico si persiste contacto; no fusionar mientras falle. 

### V94.4 — proyección de borde robusta

Se sustituye únicamente la proyección de la nueva mochila logística por intersección de plano con tres aristas XY orientadas (epsilon relativo 1e-5); conserva offsets, topología, materiales, nodos y presupuesto +204. QA usa baricéntricas independientes y ahora exige cantidades exactas por capa (84/84 para placa y 138/138 para cinchas), además de un control de separación física +0.05 y restitución. Simulación local sobre la malla de mochila reconstruida en Float32: 15123 muestras, diferencia máxima plano/baricéntrica 2.78e-17, error máximo de contacto tras transformación 7.36e-9 y tres proyecciones fuera de superficie rechazadas. No reproduce los 24 fallos nativos históricos y no prueba que se hayan resuelto; se mantiene gate nativo. Main no se modifica. Reanudar por CI exacta y, si hay fallo, diagnóstico de primer vértice.

### V94.5 — causa raíz confirmada en Godot 4.3

Run V94.3 46948840048 / job 143704343899: ya pasan las 8 comprobaciones de material; quedan 24 fallos de contacto. Diagnóstico exacto en F0–F7: offsets exteriores 0.01195990193118, 0.01204317604698 y 0.01204180402342, apenas fuera del margen 4e-5. Godot 4.3-stable `scene/resources/mesh.cpp:508` usa TriangleMesh para get_faces; `core/math/triangle_mesh.cpp:136` aplica snappedf(0.0001). Blobs fuente oficiales 8b5e438aea62adf8b38ee8ffafa07e030cbe0c8a y 01b733183dc947eaffc50f162e267f7df3c57cab. Simulación local con cuantización real: 126 vértices únicos de capas, 20 errores >4e-5, máximo 4.97406e-5; con buffers crudos error máximo 7.36e-9. Se corrige producción y prueba independiente para usar surface_get_arrays(0)[Mesh.ARRAY_VERTEX], sin relajar margen, ni cambiar LOD8. Se exige una superficie triangular no indexada y se agrega regresión nativa que reproduce diferencia real entre buffer y TriangleMesh. La V94.4 quedó en 3021fb0; nuevo CI pendiente. Run e3cf225 había fallado en equipo físico por el presupuesto incorrecto V94.1; no usar como validación de V94.5.

## V95 — cantimploras esculpidas (candidatura posterior a V94.5)

Rama de arte separada, base 3ce9c0c06c903c00e19b11e46bf574e30077f37b, sin alterar las candidaturas V94.5 ni Studio. Sustituye los dos cilindros del logístico LOD13 por una malla compartida cerrada de 18 anillos/16 lados y 576 triángulos por pieza. Tres colores de vértice en una superficie (cuerpo verde oliva, banda/base y tapa), material PBR común y paleta de cinco estados de daño. Cuerpo con hombros, cuello y relieve alterno del tapón; fijación superior se embebe en el módulo lateral real. Mantiene el punto inferior -0.48; centro se desplaza de (±0.31,-0.34,0.36) a (±0.31,-0.36,0.42). No nuevos nodos, superficies, texturas ni cantimploras en LOD8. El código fuente Godot 4.3 confirma cilindro anterior de 12 segmentos, 4 anillos, 144 triángulos; delta previsto +864 en LOD13. Simulación local con perfil exacto en Float32: 576 triángulos, 864 aristas orientadas dobles, área mínima 3.42487e-5, volumen absoluto 0.001417, 17 puntos de anclaje dentro del módulo (0.01686–0.03000). QA nativa exige geometría, tres colores, material compartido, rayos independientes, control de separación y 327 PNG, incluidos tres macros de cantimploras. Sin render Godot aún; no declarar aprobación, ni integración en Studio/main. Pendiente revisión de silueta y clips durante animaciones, auditor de recursos entre V94.5/V95 y aprobación previa a integración.

### V95 — comparación nativa de recursos y aislamiento

Se amplía el auditor existente manteniendo su modo V94 por defecto. Modo `--revision V95`: exige 324→327 PNG, tres macros nuevas y distintas, delta +864 triángulos en los ocho logísticos LOD13, 952/960 campos idénticos, sin más materiales, mallas, superficies ni texturas. Limita diferencias de formación a (438,330,527,385), fuera de la cabeza y unidades contiguas; conserva límites de rasterización anteriores y exige cambios visibles en macro V94 y dorsal. La CI de esta rama busca exclusivamente el artefacto nativo exitoso del SHA 3ce9c0c06c903c00e19b11e46bf574e30077f37b, verifica hash del artefacto y falla si no hay referencia válida. Nunca usa el render V94 original fallido como aceptación V95. Se añaden diez casos de regresión; su ejecución local y el nuevo CI se registrarán aparte. El recibo sigue distinguiendo auditoría de aprobación artística.

### V95 — referencia aprobada y QA de movimiento

V94.5 arte 3ce9c0c: run 46951572253, job 143714031959 SUCCESS, log confirma 160 configuraciones, 324 PNG, presupuesto +204 y 952/960 campos idénticos a V93. Artefacto 15645686389 descargado y SHA-256 17d44f37cda063938d7301066c3bc89f13d718b77ca6f09184faeb1de88fc2d2 comprobado localmente. El auditor exacto actualizado (blobs 23868460f456335a7143728c1b1bfe6077d65429 y 08b0f717228a2255e26e73a9b6fadf86ee89c2ba) pasa 29/29 pruebas y vuelve a validar ZIP V93 vs V94.5; lectura diagnóstica V94 original 324/160/17 correcta. V94.5 conserva los 160 perfiles de recursos del V94 original y 293/324 PNG RGB exactos; cambios sólo atribuibles al logístico. Se fija ese artefacto exitoso por ID/hash en V95, sin dependencia de resultados fallidos.

Se amplía QA nativa del V95 a 35 poses (siete acciones, cinco fases), dos cantimploras y cuatro estados de daño, con validación del material restaurado y anclajes. Se prueba penetración muestreada contra la malla real del muslo del mismo lado, previa intersección AABB. Simulación independiente usando los perfiles V27 y giros de torso/pierna del rig: siete acciones × 17 fases × dos lados, cero vértices de cantimplora dentro del muslo correspondiente con margen 0.001. No es un barrido continuo ni prueba de colisiones completa. Pendiente ejecución nativa V95 y aprobación artística de sus tres macros. En la captura de producción no se cambian cámaras históricas ni mecánicas.

### V95 — dos renders nativos exactos y aislamiento físico reforzado

Runs 46955697682 y 46955685777 de cabf0b8: ambos pasan 160 modelos, 327 PNG V2 y 17 V1; fallan auditor estricto de formación. Artefactos 15650585605 (32c6cdfd656039ac0e88d932292474f566174a3c21ac112e9392d4e5173cf5bb) y 15651920502 (4b148fc515aaa9800273e3eeaa381973c2271f4238ed6815542bf8f50a238b54) descargados y hashes/ZIP íntegros. Los 344 PNG RGB son idénticos entre ambas ejecuciones, igual que los 160 perfiles de recursos. Frente a V94.5, sólo ocho perfiles cambian +864 triángulos; otros recursos 952/960 exactos. Fuera de máscara V95: 5 píxeles aislados frente y 2 dorso; otras 129 imágenes no objetivo, 4755 píxeles cambiados, 4673 fuertes, suma 310398. No atribuir a diferencias de máquina: son reproducibles entre revisiones, origen aún no demostrado. Inspección de seis macros reales muestra cantimploras cerradas y visibles.

No se amplía ninguna tolerancia genérica. Se añade gate de firmas nativas por nodo en las 160 configuraciones (mismos binario, script y checkout exacto V94.5 vs V95). Firma transforms/visibilidad, datos crudos de superficies, propiedades de materiales, texturas, paletas D0–D4 y buffers MultiMesh; se exige misma topología y exactamente 16 nodos de cantimplora diferentes. Únicamente si esa comparación pasa y el conjunto completo de 287 pares RGB no objetivo/máscaras coincide con el SHA 1696234bd0c6bb4569b1613bb11d621668427c91dc7399954219bee9bc1565e8 (131 pares cambiados), se reconoce la diferencia reproducida, sin aprobar cambios nuevos ni fingir igualdad de píxeles. 9/9 tests Python locales aprobados; blobs d54318f504de6ccc7c5dac2f0ce50fb07883c18e y bb1fc742b9e8524e16bf51956a0099251cdf9caa. Godot de firmas todavía pendiente; no aprobar V95 hasta que pase. Se mantienen ramas Studio separadas.
