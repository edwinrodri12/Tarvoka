# M03 Corbeta — V1.0, candidato 3D original
Estado: prototipo nativo de arte, sin aprobación artística ni integración táctica/Studio. El catálogo vigente mantiene M03 como escolta costera y futura familia de escolta; no modifica combate, sonar, campaña, economía ni la absorción de M04. M07 sigue en su propia cadena de QA.

Alcance exclusivo: M03CorvetteV1.gd, test_m03_corvette_v1.gd y QA dedicada. Silueta de escolta con casco cerrado estilizado, puente facetado, identidad de ocho facciones, cubierta, radar, detalle por LOD6/8/13, caché de geometría y efectos cosméticos preasignados. No representa especificaciones de un buque real. Las proporciones, colores neutros y componentes de cubierta son decisiones reversibles de prototipo, sujetas a revisión con Bastion.

Siguiente paso: validar Godot 4.3 y revisar renders reales, corregir contactos/visibilidad y acabado. No editar BattleTerrain3D, UnitModels3D, adaptadores ni Pages mientras estén reservados. Integración posterior solo con evidencia y coordinación.

## V1.0 evidencia y revisión

Run 47598651191 job 145921517092 SUCCESS, artefacto 15965318914 SHA256 186af48db7dbc14e6fc28a98a50f1d04acb1bdb3c7ab62ff81a62a5b36502a21 verificado localmente, CRC limpio. 27 variantes, 135 estados y 22 renders. Presupuestos asignados LOD6/8/13: 1320/1492/1852 triángulos; sanos visibles 932/1104/1464; 40 mallas únicas/1557 instancias. Revisión visual directa: silueta legible pero acabado básico; humo en conos escalonados y estela rígida, cubierta sin grano. No cumple todavía nivel Bastion.

## V1.1 candidato apilado

Humo volumétrico lobulado continuo, estela curva con color progresivo, plataforma de proa, registros y equipamiento de cubierta, grano opaco determinista de 64x64 con mipmaps solo LOD8/13. Sin cambio táctico. Exige pruebas de cierre de plume, presupuesto, textura compartida y renders equivalentes; no aprobar antes de ver V1.1 real. Mantener #1262 intacto durante CI; reconciliar candidato de arte tras revisar evidencia.

## V1.1 evidencia

Run 47599081161 job 145922880573 SUCCESS, ZIP 15966351822 SHA256 9c8b3df4bfb2e744251db95f1b24d4de32245f83d57516fc86cbae2b669a0fc6 verificado localmente. LOD6/8/13 asignados 1332/1532/2304 triángulos; sanos visibles 996/1168/1912; 48 mallas únicas y 1602 instancias. Comparación real de ocho capturas V1.0/V1.1: plume continuo y estela curva, mejoras de cubierta; reparación RGB exacta. Todavía acabado plano del casco y falta detalle macro. No arte aprobado.

## V1.2 candidato

Grano de acero determinista con mipmaps, paneles cerrados conformados al tramo planar real del casco, juntas y detalles ópticos del mástil solo LOD13. Conserva exactamente 1332/1532 triángulos asignados LOD6/8 y materiales tácticos de V1.1. QA exige contacto firmado de vértices con superficie real y dos inspecciones más cercanas (24 renders). Revisión visual y CI pendientes.

## V1.2 evidencia

47599518173 / 145924250858 SUCCESS: 27 variantes, 135 estados, 24 PNG. ZIP 15966552481 SHA256 05e0ee64fbf68856379941f06cd046bf107d943527743ebfa815c6d1b0aa6ab2 local CRC y vista directa. LOD6/8/13 asignados 1332/1532/2700, visibles sanos 996/1168/2308; 55 recursos/1782 instancias. Contacto de paneles comprobado. Se observó antena aparentemente flotante y puente demasiado saturado; no se aprueba comercialmente.

## V1.3 candidato

Soporte de antena, contacto radar/mástil, ajustes de sensores y luces, pintura estructural del puente moderada conservando color exacto de facción en banda. Radar con cara y divisiones solo LOD13. Se mantiene presupuesto geométrico táctico. QA agrega comprobaciones de apoyo y color, 24 capturas. Pendiente revisión real.

## V1.3 evidencia consolidada

Run 47601487990 / 145930473033 SUCCESS: 27 variantes, 135 estados, 24 PNG, diez regresiones independientes, dos auditorías idénticas y controles nativos PASS. ZIP 15966534007 SHA256 06962a551db6dd945cb9cfaee55d8678d787725a3bc6399a404b5a6a7f2416e1 verificado localmente. LOD6/8/13 asignados 1332/1532/2812; visibles D0 996/1168/2420. Comparación visual real con Bastion archivado 15960075695: M03 ya tiene soportes y acabado más equilibrado, pero aún menos microdetalle.

## V1.4 candidato separado

Acabado de inspección: 24 fijaciones ajustadas a placas, marcos de cristales, registros con relieve, paneles de torre y rejillas, contraste de acero; base de mástil ahora físicamente asentada en superestructura. Conserva conteo geométrico LOD6/8, sin cambio de mecánicas. Revisión nativa y artística pendientes; integración V1.3 separada no invalidada.

## V1.4 local y consolidación limpia

Instantánea exacta c78d38c4 recuperada de artifact 15967453226, ZIP SHA256 a98a9eb6da323e999dd3d1a90d69dd1aafb55d2189ceffb69b9848431ade91c9; Godot oficial 4.3 SHA512 verificado. Prueba local en proyecto aislado con las fuentes exactas de arte y dependencias: 27 variantes/135 estados/24 renders, auditor 10/10, controles PASS, inspección visual directa. LOD6/8/13 asignados 1332/1532/3940 y sanos visibles 996/1168/3548, 72 recursos/2421 instancias. V1.4 conserva LOD tácticos. No implica importación completa ni aprobación artística.

Cámara 929841bb probada localmente con blobs exactos ffe8a5eb y bacbfea6, 24 combinaciones de pantalla/aspecto/ángulo, entradas inválidas y D4 estable. Se calcula el candidato antes de tocar la cámara compartida. Workflow permanente añade este test y sus hashes; ningún runner experimental se incorpora.

Mapa táctico beb40724 pasó localmente en snapshot completo con caché de clases: flota, niebla para dos observadores, movimiento/combate real, 2 renders, estado intacto. Aún no integrado; preservar cambios concurrentes de BattleTerrain3D y validar de nuevo con V1.4. No se altera el perfil existente. El candidato limpio #1262 solo reserva archivos propios de arte/control/QA; no activa mapa, Studio, Pages, catálogo ni mecánicas. CI nuevo y coordinación pendientes.


## 2026-12-06 UTC — V1.4 integrada; visor y mapa real en fase de integración

- #1262 8185c31d 6/6 CI y nativa 47603323764 SUCCESS; integrado `cb3256b57d42d2b6d408c66ce2a2301631e60b31`. Postmerge nativa 47605377431 SUCCESS, 27 variantes/135 estados/24 renders, 10/10 auditor, controles y cámara. Solo arte/controles/QA, no activa mapa ni Studio.
- #1276 V1.3 b45f12f4 9/9 CI, WebGL real 47602030566 SUCCESS. Artifacts 15968347234 SHA256 7fc5c89d3f4f791830f99c579326ae5152514cde869b51d557a34ab3934d2f88 y 15967919468 SHA256 bc2ab2b9a9b9fb9c6168923cbc43b6ed759785955d85f9bd04432519b4245aef descargados, CRC y hashes verificados localmente, manifest y PCK raíz exactos, 4/4 PNG+RGB, 2/2 selectores reales, geometría D0/D3 2420/2692 coincide nativo. No despliegue público en PR. Auditor independiente 5f70bb62, experimento 53b42ebf run 47604745465 SUCCESS 8/8 y archivo nativo 24 PNG /135 estados. Excepción explícita histórica V1.3 sin recibo nativo de cámara, V1.4 exige los tres hashes. No integrar el workflow experimental.
- #1276 actualizado sin force a 77cadf4f sobre d61f034b (13 archivos, sin solapamiento). Pages 47605106167 export activo, nativa 47605106159 pendiente; al fusionar arte previo, comprobar los 10 blobs de arte iguales, reducir a tres archivos propios Studio y reconciliar main actual. Exigir WebGL real y cruce estricto nativo/WebGL V1.4 antes de afirmar publicación nueva. Esperar despliegue y replay público.
- Mapa V1.4 b629dd28 run 47603734848 SUCCESS. Reproductor 46b37b44 run 47604099997 SUCCESS. Puente de recibos confirmado con evento exterior real TouchBoard, no Session duplicada; host 8f31ecc2 separado. Primer CI 47605324126 falló en fixture por require_order_confirmation=false, corregido sin cambiar reglas. Candidato final 5c8bf767 run 47605885364 job 145944252623 SUCCESS: mapa táctico, reproductor, recibos de órdenes reales, mapa live con preview/cancelación/stale, daño y hundimiento, IA detallada/rápida/deshabilitada/stale. Fuente exacta recuperada 15969271534 SHA256 1cac5f4c79db1e39be49cddda26f481aa443d08ccfd4fec85406d784228d0f11; local Godot 4.3 reprodujo las cuatro suites y M07, A08 IA playback 130, A08 IA movement 118, campamentos PASS. Cuatro blobs locales de cambios exactos verificados: 123ef08e, fa0344d0, 329540ae, f0887ab9. Guardas de identidad tras refresh, fotograma lento, procedencia de facción y retiro. Reconciliado limpio 7c1f3f0b sobre cb3256b, 9 rutas (10 blobs arte iguales), rama integration/m03-live-clean-after-art-20261206. NO integrar hasta #1276 publicado y coordinación #1278 (BattleTerrain3D), #1281 (Battle3DMapView); exportador compartido copia Terrain y necesita M03. Reaplicar solo hunks M03 si esos agentes integran primero. No tocar estadísticas, economía, campaña, transporte o AI autoritativa.
- V1.5 f2010819 independiente: smoke lobulado más corto y escalera adherida, local y CI 47605734970 SUCCESS 27/135/24, 10/10 auditor, controles, cámara; LOD6/8/13 asignados 1332/1532/4052, D0 visible 996/1168/3620, 74 mallas/2475 instancias. Blobs exactos 4edb9dd2,717c09dc y auditores 1575745c,5b660122. No cambiar V1.4 durante publicación y mapa; no afirmar aprobación comercial. Android físico no validado.
- Siguiente: completar CI #1276, verificar cuatro capturas WebGL y tres identidades de fuente V1.4 contra 47605106159, publicación/replay público; reconciliar 7c1f3f0b con Terrain/MapView liberados y ejecutar nueva CI completa; después promover V1.5 con revisión visual y actualizar auditor/etiquetas de revisión exacta. No Codex/Work ni cambios automatización.


## 2026-12-06 UTC — evidencia WebGL V1.4 y reconciliación con infantería

- M07 postmerge e6c949da: Pages 47603234969 ambos jobs SUCCESS, public job 145945447348. Auditor local exacto blob 5a8f062a, `--require-manual-selector --require-rgb-receipts`, PASS con native 15967984895 SHA af10e0170ae12ad4ce4f99647eda6ff542aaaa439a896e46094def34ae2b9f28, web 15969685740 SHA a50b95f9f96d53e98509a877208f66e13dd4b12e72df31ebac193480a50bd992, public 15969164535 SHA 206801956991bbac6212c43044b1084899fc0471e1bed74460768b44c28129a4. 135 estados, 4 predeploy + 4 public RGB, 2 selectores reales por conjunto. PCK 88765bb0adfc840f9bb13ba6b9d8f977d8b3025c1f098079ce36dc6b0d0ad321. No inferir publicación de revisiones posteriores.
- M03 #1276 77cadf4f: 10/10 CI, native 47605106159 SUCCESS, Pages 47605106167 SUCCESS (deploy skipped PR). Artefactos native 15969591186 SHA 6e341dc6ed38f4d50d2a6dcde83199d59c7139652433244e7e19640a90bef077, browser 15969539697 SHA cfb44c91b02c9027fcc4a44deef429e5e5e4f71d72138f630a59bef45111b27c, Pages 15970230632 SHA d318658161cf61a6c6c27cfc2ee39b20add0c1dee57275e65400ac7eeff9d37f. Verificados localmente ZIP, CRC, tres fuentes nativas/web exactas (arte, controles, cámara), 4 PNG opacos y hashes RGB distintos, 2 selectores; D0/D3 3548/3820 triángulos exactos. PCK raíz a337d40c0ed54e5d5e3007578a2ee7dd13efbbb648339433b1bf9b8e49c2336b y manifest idéntico, enlace M03 presente. No publicado. Reconciliación limpia #1276 a 5c1880e2 sobre eee4681a con solo tres rutas (Pages, adapter, checker), no reemplaza doc ni 9 blobs art ya integrados. CI nuevo obligatorio por cambio de Terrain/MapView.
- #1278 integrado e24de609, #1281 integrado 560540dc. M03 mapa candidato e5d1ddb0 sobre 4f20c40d; tres vías exactas: 5 hunks Terrain (+23 líneas), 20 MapView (+61 líneas), única coincidencia en declaraciones de preload resuelta conservando EngineerIndexController y CorvetteReceipts. Resto de siete rutas M03 conservadas (workflow trigger ajustado). Run 47607537420 en cola al corte. No activar en main hasta Studio #1276 integrado y exportador compatible; luego nueva CI sobre main.
- Auditor M03 80c4009f: recalcula 135 estados y presupuesto, valida logs, inventario de PNG, encuadre, foco selector, raíz PCK y manifest de archivo Pages. Histórico 47607278468 SUCCESS 13/13, PCK V1.3 b486fc4f, artifact 15969900953. Candidato limpio 3 rutas bad78295, gate 47607606321 SUCCESS, PR #1299 independiente. Reproducción estricta V1.4 sin excepción histórica lanzada en f34b15ae, no integrar runner experimental.
- V1.5 permanece f2010819 aprobada en native, no promover mientras se estabiliza publicación V1.4. Próximo: finalizar CI exacta de #1276 y #1299, confirmar reproducción V1.4 y fusionar sin conflictos; comprobar publicación real; integrar mapa e5d1ddb0 con último main y sus regresiones cruzadas de infantería/M07/A08. Sin cambios de reglas, sin APK física validada, sin Codex/Work.
