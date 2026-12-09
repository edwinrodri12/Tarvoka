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

## Candidatura Studio del logístico V94.4 (2026-12-02)

Rama independiente de #1042, base d67505b6715ab833c71cbab9f64cd5dedca937ef. El rig InfantryFamilyV1 es idéntico al de arte (blob 2923cc874ba4ede2feebc7452fb779926bbfd11c). El snapshot Sculpt V93 coincide con el arte normalizando class_name y preload; Kit V93 coincide exactamente salvo la extensión V94.4. Se traslada el código exacto del commit artístico 3021fb060c166e868dc83d08c1e2671ba9e0d091 con nombres de snapshot y comprobación de visibilidad. Se activa exclusivamente para build_studio_infantry(logistic, faction, 13), usa pose y restauración del snapshot y conserva escala 0.83. LOD8 y build() sin cambios; no se modifica catálogo táctico. El mismo visor muestra V94.4 sólo si las tres piezas físicas existen y están visibles. QA del Studio verifica contacto independiente, facción 0/5, transición V1/LOD8, y control negativo de visibilidad. Pendiente Godot, WebGL y revisión visual; no publicar antes de validar. La candidatura #1042 del médico permanece intacta.

### Verificación de recibo y ciclos de daño en Studio

La ruta de revisión sella una vez las capas físicas de cada pieza y registra IDs de recursos y transforms locales, sin recalcular la proyección al cambiar cámara. La edición sólo certifica V94.4 si coinciden los recursos y anclajes y son visibles/opacos. Se añaden controles negativos de desplazamiento +0.05 y sustitución del recurso con mismo recuento, más restauración. QA valida persistencia D3 caminando, caída D4 y restauración de materiales originales, además de aislamiento de build() en LOD8 y LOD13. El cuerpo normal de build() se comparó byte por byte con #1042: idéntico. CI de #1051 aún no disponible; ninguna de estas pruebas nuevas se ha ejecutado en Godot.

### Studio V94.5 — lectura directa de buffers de render

Sincronizado con arte 3ce9c0c06c903c00e19b11e46bf574e30077f37b. Godot 4.3 get_faces() cuantiza por TriangleMesh a 0.0001; se confirma por código oficial y diagnóstico nativo 46948840048 (sólo 24 fallos de contacto, material aprobado). La construcción y el recibo Studio leen ahora los buffers crudos; QA independiente también. Se preservan margen 4e-5, capas, recursos, anclajes, negativos y daño. La edición indica V94.5 sólo con recibo físico válido; la comprobación rápida usa longitud de superficie y el mismo ID de recurso. Simulación local: 20 de 126 contactos únicos fallan con redondeo, error máximo 4.97406e-5; buffer crudo 7.36e-9. Aún pendiente ejecución nativa exacta. No cambia build() ni LOD8 ni mecánicas.

### Candidatura WebGL V94.5 — acceso directo y evidencia real

Rama QA separada de #1051, basada en su SHA bbe39f9 y main 74e366d (7 commits concurrentes, sin archivos en conflicto). Se preservan los overlays nuevos de edificios y HUD de main. El alias fijo `?unidad=logistico` selecciona exclusivamente infantería logística; `g16` sigue seleccionando vehículo. El acceso muestra el dorso y emite evidencia desde las mallas reales: tres piezas, 240 triángulos, vista nativa, opacidad, rectángulo del pack proyectado. Se limpia el recibo al cambiar modelo y no certifica V1/LOD8. Se añade prueba Playwright de escritorio y móvil, manifiesto/link y captura de píxeles de mochila, más repetición tras despliegue. No se ha ejecutado Godot/WebGL para esta rama. #1051 original permanece sin modificaciones mientras termina CI.

### QA offline del acceso logístico

El comprobador de píxeles y recibos se separa del lanzador Playwright; 13/13 casos locales Node pasan (primero se detectó y corrigió redondeo de un píxel en límites enteros). Incluye rechazo de imagen vacía/uniforme/recortada/transparente, overlay sobre mochila, falso rol/LOD/material/triángulos y manifiesto de despliegue con hash obsoleto. Los dos blobs probados: 599b5506258748acd701ca030ef40795483c818e y ff56f9a615f179174e13305b639e059a2d9c7e4b. La prueba WebGL usa ese mismo módulo, exige pintura real de facción y manifiesto servido exacto, y se archiva/repite en el despliegue. No es ejecución real de Godot o Chromium de esta candidatura; sigue pendiente CI.

### Aislamiento de animaciones logísticas del visor

Se corrige el ciclo de vida de los Tweens de logística: callbacks ligados al Node3D que inició cada giro/acción, comprobación de categoría/rol/identidad, cancelación de pausados al cambiar modelo/facción/LOD/categoría, detener, girar manualmente o iniciar otra acción. Al completar trabajo se vuelve a idle sin curar daño. QA nativa añade giro pausado cancelado por vista dorsal, trabajo pausado cancelado por nueva facción, finalización natural, transición de categoría y recibo limpio. Se localiza sólo al logístico a pie. Validación nativa pendiente; no se afirma que la prueba haya corrido. Médico público V93 ya verificado en run 46952036995 y artefacto 15647234809 (SHA dc133f2393d8683e980c4652a5f1c816d2a09745a7925395e633ed15bb53a407), cuatro capturas con 151 mallas visibles y cero errores/transparencias. Candidatura original #1051 y V95 #1057 permanecen intactas.


**Aislamiento de procedencia V94.5:** la mochila logística usa `LogisticStudioPackReview.gd`; el kit médico V93 vuelve al archivo idéntico de su revisión fijada. Se conserva la geometría de las tres piezas logísticas, las tolerancias y la comprobación física; el refinamiento se aplica exclusivamente después de construir el kit logístico LOD13 del Studio. El manifiesto identifica el módulo logístico por su propio SHA-256.

## Guardia G01 — comparaciones y coordinación (2026-12-08)

Estado: revisión nativa, no aprobación comercial, no nuevo despliegue público. #1496 (QA únicamente) quedó integrado en main 8f52db27, cinco flujos exitosos. #1513 y #1523 permanecen como antecedentes de la candidatura #1537; no fusionarlos por separado ni sustituir los cambios concurrentes de A08.

- #1537, 6f9ee0e14706aa9c94805b1f447333959757f4cd: máscara y orejeras conservan vértices exactos del render (no los de colisión redondeados). Godot 4.3 nativo 47994939072 y 47994939267 PASS, 86/86 contratos 47994939115 PASS. Artefactos 16138122894 y 16139541371, ZIP y CRC verificados localmente. Máscara: 8 facciones, 288 poses, 40 daños, 25.455 píxeles modificados sólo dentro de la cabeza, tres retornos independientes, restauración exacta, aislamiento de especialista. Orejeras: 436 normales modificadas por pieza, 160 triángulos por pieza sin incremento, tangentes ortogonales, 25.439 píxeles frontales y 29.166 laterales, cero fuera de cabeza. Checkout real c229d8be comparte árbol exacto dbdedb324fcf15756dfe2981ca7213131dfad524. WebGL 47994939059 pendiente en paso pointer al corte; no se certifica.
- Rama conjunta staging/guard-four-a08-six-current-main-20261208: c53aefb4 combina exactamente A08 82763c41, Guardia 6f9ee0e1 y main 29484297. Conservación inversa exacta de los dos archivos compartidos (12 hunks del adaptador y 3 de Pages); 1.563 hojas. 3cbf8a63 añade prueba conjunta 47996682240 PASS, 8 facciones repartidas en dos layouts, cuatro controles Guardia y neutral/wing A08, 16+48 actores retirados y ninguno retenido. Artefacto 16138144958: comparaciones de píxeles restauradas exactamente en los dos tamaños. b0701fc5 limpia recibos del Guardia al salir de rol/categoría, conserva seriales; 47997342745 PASS, artefacto 16139253560: 8/8 roles y categoría limpios, 0 actores retenidos. No se afirma verificación browser de la nueva limpieza ni Android físico.
- Candidata de geometría redondeada independiente art/guard-rounded-mask-geometry-20261208, 6e6efc42736c99db36c954e7cc694dae067e40aa: nuevo helper InfantryGuardRoundedMaskReview.gd, test y workflow; no cambia el adaptador ni el modelo por defecto. Godot 4.3 47997896872 PASS; artefacto 16139019122, SHA256 1e49a4dde4adfab929f7c7d982725cf9da2d87e8fb0666b2a114a106e167a181, CRC y PNG verificados. Dos mejillas de 82 vértices únicos/240 aristas/160 triángulos, cerradas; +160 triángulos por actor, 99.134%–99.135% de contacto de referencia, 8 facciones/288 poses/40 daños, 26.534 oblicuo/11.979 lateral/28.203 frontal píxeles cambiados, sin cambios fuera de cabeza y retorno exacto. Inspección visual: contorno más redondo, todavía facetado, piel expuesta y separación visual entre piezas; no alcanza Bastion. Mantener aislado hasta decidir la siguiente revisión estética y comprobar su control en visor.
- Reanudación: confirmar resultado real desktop/mobile del cuarto control de #1537 y auditoría archivada; conservar los avances A08 y coordinar actualización de su rama antes del PR único de producción. El último main 619152ec sólo añadió diez paths independientes del HUD; incorporar sin sobrescrituras y repetir gates requeridos para el candidato exacto. No despliegue ni cambios de reglas/arte aprobado. Visor general: https://edwinrodri12.github.io/Tarvoka/.

### Certificación WebGL completada (2026-12-09)

#1537 exacto 6f9ee0e1: 43/43 flujos exitosos. Pages 47994939059/job 147235901684 terminó SUCCESS; deploy SKIPPED. PASS GUARD FOUR INDEPENDENT COMPARISONS WEBGL POINTER, artefacto 16138894246 SHA256 aa8ef677a300d7f3629de975a6cd48b8e29c0857cb631495e3265aeb2c8c3511, PCK f5fdcfb10181d153482839b75e188c47d4d39514f42e02b3f67eb834a8ca538e. ZIP/CRC y auditor archivado reejecutado localmente sin PCK: 27.399 píxeles desktop 1280×720, 8.013 móvil 844×390, retorno exacto de cinco frames y cuerpo completo, reutilización de recursos, cuatro controles independientes, 16 touchmove y un desplazamiento requerido. El recibo original CI sí certificó PCK estricto; la repetición local no. No es publicación. La rama conjunta conserva cuatro cambios nuevos del radar de objetivos en main b8a94ead, sin solape. A08 matriz Bastion b9062483 se mantiene separada y sin CI atribuible al corte; no se incorpora sin coordinar.

### Continuación 2026-12-09 — pruebas artísticas y recuperación de publicación

- #1542 9a41c738: 58/59 flujos aprobados. Pages 48341926318, job 148438452038, falló al obtener el cuerpo PCK mediante Chromium: Network.getResponseBody / Request content was evicted from inspector cache. Los dos archivados médico/logístico posteriores no disponían de archivos por la interrupción; no son fallos visuales demostrados. Deploy omitido.
- A08 candidato coordinado a15ee9ba: corrección CDP y puertas completas. Fixture 48346046123 SUCCESS: 117 pruebas Python (28+4+7+24+21+33), contrato touch, YAML y 56 casos de navegación Chromium. No modificar ramas A08 reservadas. Se conserva la corrección Guard probada 05e225cc con dos blobs exactos y las aserciones de 24 reconstrucciones en el workflow de producción. 48343158828 SUCCESS, artefacto 16303244280 SHA256 42c04ec21d32804efee0f7a036aa73fdbcca7f6d468e29ed2c532c36241d4b0f, 8 facciones, 24 reconstrucciones, 16 salidas de rol, 0 retenidas, 8 rechazos preservan estado. Unión a1a90267, sólo tres archivos respecto de a15ee9ba; no se afirma CI de esa unión todavía.
- Máscara continua a334e6b4: nativo 48342634669 SUCCESS, regresión redondeada aprobada, artefacto 16304987379 SHA256 825e5a84d572d9aeb688b5dc1c2bd32c6a5947498b7b8f0a4613cc819ba46af4. 8 facciones/288 poses/40 daños, 98 vértices/288 aristas/192 triángulos, +148 respecto de barbilla previa, dot mínimo .954525, tangente máxima .000166, 11/11 secciones de cada mejilla, contacto visor .0062 de altura, tres áreas positivas, cambio de 25903 frontal/16819 oblicuo/3240 lateral píxeles exclusivamente cabeza, restauración RGBA exacta. Candidata experimental separada.
- Matriz 16492e3f nativo 48343906742 SUCCESS, artefacto 16304832178 SHA256 c3c7b36d4ab433e9867c50ba7c13fae47395a5189eb79da92b1aad4ad35c27c8: 50 PNG, 8 láminas, 32 transiciones localizadas (993–34596 píxeles); verificación local de SHA/CRC y diferencias. Guard continuo 67 mallas visibles, 5804 tris, 31 materiales, sin mapas normales/texturas; Bastion V25 referencia 859 mallas, 133397 tris, 76 materiales, 70 mallas con normal map. Son presupuestos del visor, no objetivo de igualar triángulos ni FPS. Visualmente la máscara continua cubre la piel, pero falta detalle de paneles, costuras y materiales; no aprobación comercial.
- Reconciliación preserva 10 rutas concurrentes de main 8ac9ccb5aa11d362e03c7a55f9d890cd2ffe7ca3. La nueva cabeza del PR requiere sus propios flujos completos; no publicar hasta certificación exacta y coordinación. Ninguna prueba física Android.

### Continuación 2026-12-09 — PBR certificado y control facial nativo

- #1542 4eb60ed5: 64/65 workflows SUCCESS; Pages 48346933711 aún en ejecución, pasó A08 real, los cuatro controles Guard pointer y archivados; pendiente resultado naval/resto y despliegue omitido en PR. Artefacto 16312010037 SHA256 a70e2f71b052bb17897c39fbd88db8fcb0016a7912ce74c0c0fbe305d5818e40; auditor local archivado reejecutado sin PCK (no strict), 27.399 desktop / 8.013 mobile, 16 touch moves, scroll real, retorno exacto y cuatro controles independientes. Manifest PCK 333c81d5f16b587234fa08bdd26eb6bab2c134dce1eadb47d732900928538d17. CI original sí verifica PCK. No publicación.
- PBR 9cae9f89 nativo 48347584036 SUCCESS, artifact 16307990985 SHA256 35bb10b690c8ea84c8af78d6039b31cf39c1cfe5e69bd699e91899d7a53305f6, ZIP/CRC y comparación RGBA local verificados. 8 facciones, 288 poses, 40 estados de daño, 0 triángulos adicionales, 98.307 bytes de tres mapas mipmapped 128x64, 345 texels oscuros/384 relieve/378 rugosidad, 192 tris/98 vertices/288 edges, min normal dot .954525, max tangent dot .00016585. Frontal 11.241 y oblicuo 8.468 pixeles, cero fuera de cabeza, exacto retorno. Inspección: dos canales visibles, todavía superficies simples y piel lateral bajo orejera. No aprobación comercial.
- Rama aislada art/guard-mask-studio-modes-20261209 6aded98cdfbf4b7fe47af23ee9737d971ca3bb1f: seis blobs de arte/pruebas certificados más helper InfantryGuardMaskStudioModes, adaptador, nuevo test y workflow. Un control nativo Máscara 3D · comparar, ciclo original/redondeada/continua/PBR/original, requiere casco curvo y sin acabado superficial, bloqueo explícito de cambios incompatibles mientras activo, rollback recursos y bancos si transición falla, evidencia de mallas/materiales y seriales, conserva otros controles y limpia bancos antes de reemplazo. No cambio al modelo por defecto. Run 48358812282 en cola; aún no probado. No integrar hasta evidencia nativa y browser.
- Reconciliación nueva rama staging/guard-a08-reconciled-post-webgl-20261209: 23 rutas main cbced4294c393c7c2094b41eb10ba3c1e3c89981 sin solape de blobs, preserva candidato exacto y registro. No promover PR mientras último Pages se ejecuta. Siguiente: revisar resultado Pages, estado main/mergeable, comprobar nueva prueba de control, reparar y validar; no mezclar arte experimental con puerta de producción actual. Android físico no probado.
