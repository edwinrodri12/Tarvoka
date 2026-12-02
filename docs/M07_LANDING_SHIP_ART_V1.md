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


## 2026-12-02 — V1.3: humo continuo, impactos y controles de inspección

- Sustituye esferas discontinuas por una sola malla cerrada irregular de ocho anillos, radios no uniformes, normales suaves e índices. 8 lados LOD6/8, 12 lados LOD13. Material opaco; no se afirma humo volumétrico/alpha avanzado. Raíz cercana a la llama de popa. Diagnóstico numérico independiente: 128/192 triángulos, 192/288 aristas, 0 inconsistencias topológicas, volúmenes orientados -.0784052428/-.0835680237, áreas mínimas .0006368904/.00040267125. No es prueba de Godot.
- Impactos visuales independientes de bala y explosión, a babor/estribor, con destello, núcleo, volumen de ceniza y escalas por fase. Preasignados, se ocultan al finalizar y se reinician al cambiar daño; rechazo de fase no finita y de impacto durante D4. No cambia armas, daño táctico ni lógica de combate.
- M07StudioControlsV1.gd: panel nativo reutilizable para montar en el visor compartido (no crea otra escena). Selectores 9/3/5, botones de 44 px, navegación, rampa reversible, impacto, explosión, hundimiento y reparación. Conserva fase de rampa, daño/ambiente y hundimiento al sustituir modelo. Todavía no enlazado al selector general ni publicado. Prueba nativa preparada para señales de selector, contacto, aislamiento entre instancias, continuidad y cambios reales de píxeles en los impactos. Doce capturas previstas.
- El PR #1037 V1.0 sigue pendiente de CI; #1035 M01 también pendiente. Main avanzó a 7bbb52f con seis archivos de UI independientes; no se tocaron. La rama conserva historial de V1.1/V1.2, aunque el nombre de rama sea histórico. No hay ejecutable Godot local ni parser GDScript instalado; nueva revisión pendiente de validación nativa. Reanudar comprobando #1037, validar candidato V1.3, integrar panel en el visor único después de reconciliar cambios de otros agentes, y revisar capturas/materiales/rendimiento antes de aprobación.


## 2026-12-02 — base V1.0 validada y candidato V1.3 en Studio compartido

- M01 aprobado: PR #1035 8/8 checks, integrado en d7dfa4a630abd426b1d36996f6566abf2bc45d3d. M07 base #1037 6/6, Godot nativo y Android incluidos, integrada en 80e22fe229c764dbc19afae9a7a19677c8becd02. No equivale a aprobación artística comercial M07.
- Descargado artefacto nativo V1.0 15582789164: SHA256 28bb920269194e954888113377825d1288a41150d35882f4d74af4c35faef15c, CRC íntegro, seis PNG 900x650 con hashes exactos, seis imágenes distintas y todos los píxeles alpha 255. Revisión visual: silueta útil, cubierta/rampa legibles, aspecto todavía simple, superestructura trasera y superficies requieren detalle. No son capturas V1.3.
- Candidato V1.3 integrado en rama integration/m07-v13-studio-20261202, no en main. Nuevo índice de M07 en selector del Studio existente, cámara/viewport originales, agua compartida, panel nativo, alias ?unidad=m07 y ?unidad=landing_ship, D0–D4. No se añadió rol a catálogo táctico ni transporte jugable. Pruebas de selección, rampa, continuidad de facción, daño, impactos, hundimiento, reparación y pestañas añadidas al test compartido. Browser Chromium/WebGL preparado para cuatro capturas (1280x720 y 844x390, D0 y D3), informe con hashes de arte/controles, fuente/bundle, encuadre y errores. Ninguna de estas nuevas pruebas ha corrido todavía.
- Reconciliación con A07: main e77a4f29 incorporó cambios al flujo de Pages. Se reaplicaron exclusivamente las 48 líneas de M07 y se verificó que, al retirarlas, se recupera exactamente el contenido A07 de main (blob c734533ba3f6b8d1ed4b5240ff83e2834beb3cc0); se conservaron los ocho archivos concurrentes. Merge de rama d1e5341e421d9599cc77ec03e4a2dd2add51d223.
- Siguiente: PR de integración y nueva CI; revisar 12 imágenes nativas V1.3 y cuatro WebGL reales, corregir problemas, mejorar acabado de referencia Bastion, publicar en único visor solo tras validar, y conservar M01 congelada.


## 2026-12-02 — V1.4: acabado naval conformado y transiciones del visor

- Seguimiento aislado art/m07-v14-maritime-finish-20261202 desde candidato V1.3 236197d3 / PR #1044. No altera el PR de integración mientras se espera su primera CI ni main. M01 y A07 permanecen intactos.
- Borda sólida, franja de facción y remate superior con perfil común de cinco estaciones; tapas de servicio recortadas siguiendo exactamente las estaciones locales. Casco con transición de color inferior mediante vértices, sin segunda malla superpuesta. Cristales de popa, antenas de radio de inspección y placa de identidad de facción en cara exterior de rampa. Estela de dos cintas curvas, color por vértice, escala periódica sin partículas ni transparencia.
- Diagnóstico matemático independiente sobre constantes de blob 72d1fbfa: reconstrucción de 16 sólidos de LOD13 (paredes, franjas, remates y diez tapas), 368 triángulos, 0 aristas no manifold/inconsistentes, área mínima .00063, volúmenes cerrados coinciden con longitud*espesor*altura. 501 muestras longitudinales de apoyo al casco: solape transversal mínimo .174756896, en y=.445. No es prueba ejecutada en Godot ni certificación visual.
- Controles: navegación recoge primero la rampa si estaba abierta, preserva la fase al invertir movimiento, Detener cancela cola/impacto y estela, cambios de pestaña del visor no congelan la vista adjunta; cambiar unidad desvincula el modelo. Los tests de 27 variantes incluyen contactos, color de casco, identidad de proa, estela, navegación y cancelación, continuidad en pestañas, topología. Versiones y nombres de artefactos nativo/WebGL sincronizados a V1.4; siguen previstas 12 PNG nativos y cuatro WebGL. No se modifican armas, daño táctico, reglas, guardados o transporte jugable.
- Commits: b8b20628 geometría, f5beed14 registros/estela, 587074e7 transiciones, 951acb40 regresiones, cinco commits de sincronización de evidencias hasta e79c1048. Al cierre, #1044 sigue abierto y mergeable; head 236197d3 sin runs pull_request/push ni estados combinados disponibles. Main e77a4f29. No hay Godot local: la V1.4 no está renderizada ni probada en runtime; no se publica ni fusiona prematuramente.
- Reanudar verificando CI exacta de #1044. Si no aparece, diagnosticar disparadores/permisos de Actions y preparar ejecución válida, evitando batería duplicada. Revisar capturas V1.3 y comparar V1.4 con pruebas nativas/WebGL propias tras reconciliar main. No aprobar acabado comercial ni activar rol táctico sin evidencia.


## 2026-12-02 — V1.4: encuadre y prueba de publicación

- Encuadre calculado sobre envolvente estable de la geometría real, obtenida una vez por reconstrucción: rampa en 0/.5/1, estela y cuatro fases de D3. Reproyección ortográfica al rotar/redimensionar, centro y márgenes explícitos; la cámara no sigue el casco hundido. Panel al lado de controles de animación originales y evidencia de botones de 44 px.
- Prueba compartida ampliada: tamaños físicos 960x360 y 360x640, encuadre sano y D3, rotación, cámara fija durante rampa y hundimiento. Prueba WebGL exige controles rápidos visibles y encuadre significativo. Ambas pendientes de ejecución real.
- Publicación: manifest con m07, enlace, estado EN REVISION, hashes SHA256 de arte y controles; menú compacto para ambos alias. Prueba Chromium verifica manifiesto servido, entrada, panel, cuatro capturas y hashes. Archiva el script, manifest y fuentes exactas para repetir la prueba después de publicar, con verificación adicional de manifest, HTML y paquete público. Mantiene compatibilidad con snapshots anteriores sin M07. JavaScript del auditor analizado sintácticamente sin error mediante compilación de función; no se ejecutó Chromium ni Godot.
- Bloqueo verificado: #1044 sigue sin runs para su head 236197d3, tampoco para merge SHA ni estados combinados. No se pudo descargar Godot ni código bruto: DNS del entorno no resuelve github.com/raw.githubusercontent.com. Main permaneció e77a4f29. No se modifican mecánicas tácticas.
- Decisión: puesto que V1.3 no tiene ninguna ejecución registrada, se consolidará V1.4 en el mismo PR por avance fast-forward con comprobación de head esperado, conservando 236197d3 en historial. No crear otro PR redundante. Reanudar comprobando CI del nuevo head; no fusionar hasta contar con evidencia nativa y WebGL del candidato exacto.


## 2026-12-02 — V1.4: prueba independiente y reconciliación de clima/A07

- Test nativo ampliado a 135 estados medidos (9 variantes de facción × 3 LOD × 5 daños), mallas/triángulos asignados y visibles, paridad de facciones, ocultación total en D4 y restauración. Dieciséis capturas previstas, con referencia común, navegación, dos fases de rampa, daño, impactos, hundimiento completo y reparación. El auditor verifica píxeles opacos decodificados, cambios reales frente a referencia, equivalencia de reparación, fondo tras hundimiento, inventario y hashes; registra source_commit, candidate_head y hashes de las fuentes. No mide FPS.
- Nuevos tools/review_m07_evidence.py (blob 9dcbed6226aeb04edd176d7391192f13ee7ca604) y tools/test_review_m07_evidence.py (1bd99d6db6098dfad2ed2563f5d72e0a58a4f97c). Copias locales verificadas por git hash-object; se ejecutaron 10/10 pruebas Python con fixtures sintéticos y las funciones de decodificación PNG copiadas de review_m01_evidence.py. También se compararon, con Pillow independiente, 877500 muestras RGB de los seis PNG reales V1.0: coincidencia exacta, hashes y CRC ZIP correctos. No son pruebas de Godot V1.4 ni datos reales de su geometría.
- Workflow dedicado acepta push de rama de integración, sin desplegar Pages, ejecuta auditor y conserva fuente exacta y manifest reejecutable. Hasta este checkpoint, las consultas de runs push y pull_request del head f5a3fecf no devuelven ejecuciones. No hay ejecutable Godot local. No se puede fusionar ni aprobar visualmente.
- Main avanzó desde e77a4f29 hasta 3abfea859ee5ef192c223fe246c32aa706ee2e38, 25 archivos ajenos de clima, biomas y A07. Único solape: workflow compartido. Reconciliación en tres vías sobre base e77a4f29: 14 bloques M07 y 11 bloques ajenos sin solape; reconstrucción exacta de ambas entradas, blob combinado 784512c86d99773a865260b710b5f01678f18943. Los cambios ajenos se conservan.
- Reanudar en el head actualizado del PR #1044: confirmar CI de revisión exacta, descargar artefactos y repetir auditor, revisar las 16 imágenes nativas y cuatro WebGL, corregir problemas reales y continuar acabado comercial. Mantener M01 y lógica táctica congeladas.


## 2026-12-02 — V1.4: correcciones de contacto, continuidad y selección

- Corregidos los apoyos de guías de carga y ventilación de popa; diagnóstico numérico a partir del blob a202bd2c: intersección vertical positiva .0025 y .005, respectivamente. Márgenes de planta mínimos .0175/.095 para guía y .100/.170 para ventilación (x/z). Sin cambio de topología ni de mecánicas tácticas.
- Estela visible durante todo el ciclo de navegación, incluidos los extremos 0 y 1, con escala coincidente exactamente en ambos extremos según comprobación numérica. Hundimiento oculta la estela y restablece su escala. Facción fuera de rango usa material neutral.
- El panel comparte el mecanismo existente de propiedad/restauración de visibilidad del selector genérico de facción. Rechaza reconstrucciones obsoletas o índices inválidos y no altera otros modelos. Selector de facción con ajuste compacto, tooltips y validación de índices; los impactos cortos dejan de actualizarse al extinguirse.
- Regresiones nativas añadidas: apoyo de accesorios, continuidad de estela, neutral de seguridad, limpieza al hundirse, LOD sin selección, liberación de impactos y reconstrucción obsoleta sobre tanque. Pendientes en Godot.
- Reejecutadas localmente las 10 pruebas del auditor Python, todas correctas (copias de auditor y tests con blobs 9dcbed62 y 1bd99d6d; decoder M01 extraído). No se afirma renderizado nuevo. Main permanece 3abfea85; PR #1044 sin ejecuciones registradas para push/pull_request. Las herramientas GitHub disponibles permiten consultar y reintentar jobs existentes, pero no iniciar un workflow inexistente. Godot no está instalado. Conservar el candidato y no fusionar sin pruebas nativas y WebGL del head exacto.
- Próxima prioridad: iniciar/recuperar CI del PR #1044 y revisar sus artefactos antes de otro incremento artístico. No incrementar versiones para suplir la falta de validación.


## 2026-12-02 — V1.4: reutilización de geometría y recuperación de QA

- Recursos de malla inmutables reutilizados entre reconstrucciones de M07: casco, perfiles de borda, sólidos biselados, cajas, cilindros, penacho, estelas, llama y volúmenes de impacto. Claves dependen únicamente de geometría; materiales, transformaciones, nodos y visibilidad siguen siendo independientes. Caché acotada al repertorio fijo de esta unidad. No cambia la silueta, las reglas ni el catálogo táctico.
- QA Godot preparada para comparar identificadores de recursos de las nueve variantes por LOD, aislamiento de materiales y hundimiento entre instancias, inventario y reutilización de recursos. Se exige más de tres instancias por recurso único en el agregado de 27 variantes. El auditor comprueba que el total coincide con los 135 estados de geometría, rechaza datos faltantes, booleanos y ratios insuficientes. No es una medición de memoria, FPS ni rendimiento Android.
- Pruebas Python ejecutadas localmente: 13/13 en 2.406 s, con fixtures sintéticos y funciones de decodificación M01 copiadas. Coincidencia exacta de los blobs probados y publicados: ca244aab42a3e3031da0eab58ec284625756ff28 (auditor) y dd8bfd6bb5f9f0c07e742ccb796f994fe9edd803 (tests).
- Prueba compartida adicional para transición M07 → biomas/clima V21 → M07, si está presente el adaptador V21: mismo viewport/cámara, retirada de panel y agua, descarte de eventos obsoletos y reconstrucción del modelo correcto. Sin modificaciones a fuentes V21.
- Flujo Pages: disparo manual de la rama integration/m07-v13-studio-20261202 toma ahora su SHA exacto, tiene grupo de concurrencia independiente, exige las dependencias M07 y archiva build/web como tarvoka-m07-unified-web-preview después del chequeo M07 WebGL. La condición de despliegue público permanece intacta; ni el PR ni el dispatch de esta rama despliegan. Verificado estáticamente en blob ad589ec6.
- Bloqueo: consultas pull_request, push, workflow_dispatch y SHA de merge del PR no devuelven runs; Godot y parser GDScript no están instalados y no hay herramienta de dispatch disponible. No se puede confirmar la ejecución, la reducción real de recursos ni el encuadre. Main 3abfea85 al revisar. No fusionar ni generar otra revisión estética sin evidencia. Si se requiere intervención, ejecutar los workflows nativo M07 y Pages con Run workflow seleccionando la rama de integración, no main.
- Reanudar desde el nuevo head exacto del PR #1044, comprobar ejecuciones, descargar capturas/manifest, verificar caché y revisar visualmente en Godot/WebGL. M01 congelada; no publicar M07 antes de validar.


## 2026-12-02 — V1.4: encuadre medible y diagnóstico de CI

- Auditor nativo: sobre el fondo realmente vacío de la captura de hundimiento, mide cobertura del primer plano y caja delimitadora muestreada. Rechaza vistas vacías, sobredimensionadas, recortadas y fondos incoherentes aunque sus hashes sean válidos. Margen de 4 muestras (8 px) y cobertura provisional del 5–65 % en vistas completas; D4 parcial/completo queda exento del margen/cobertura, pero no de la identidad de fondo ni del resto de pruebas. No es una certificación artística.
- Validación local: 17/17 pruebas Python (3.218 s), usando las funciones de decodificación M01 copiadas. Blobs de las fuentes locales probadas y publicadas coinciden: auditor 4d485c5f4558002889c8fc819f0de4f70f3b70df y tests ec3a2424226e904ed6dc8e41dd3ebdc475e05b30. Las seis imágenes nativas reales V1.0 archivadas pasan la nueva comprobación de silueta: cobertura mínima .198161 y máxima .212903; no hay capturas nuevas V1.4.
- Workflow dedicado: checkout con profundidad 2 y sin persistir credenciales, verifica que el código/pruebas M07 del merge checkout coincidan con el head candidato, conserva hashes de fuentes/dependencias y versión exacta de Godot, y archiva registros de importación, auditor y ejecución incluso ante fallo. Añadidos disparadores por cambios de VisualStyle y decoder M01. YAML exacto blob a05cc2632dd8f47fdabc21aa289a3fa3f639fb0c validado localmente con PyYAML y bash -n en 6 bloques. Prueba del comando de procedencia en repositorio temporal: acepta merge con cambio independiente, rechaza fuente M07 alterada (exit 1).
- La forma del modelo, las mecánicas y otras unidades no cambian en este checkpoint. Main 3abfea85. Sigue ausente cualquier ejecución registrada del candidato; no se puede iniciar manualmente con las herramientas disponibles ni ejecutar Godot localmente. Siguiente paso indispensable: lanzar workflow nativo M07 en la rama integration/m07-v13-studio-20261202; después el workflow de Studio compartido en esa misma rama (sin despliegue), revisar artefactos y corregir defectos observados. No fusionar o incrementar revisiones visuales por ausencia de resultados.
