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

## V1.5 candidato de acabado separado

V1.4 integrada cb3256b tras 6/6 CI. Mantener #1276 sobre V1.4 hasta completar exportación y publicación, no cambiar su identidad durante CI. V1.5 incorpora plume más corto, lobulado, con variación tonal, y escalera de acceso posterior adherida al casco, sin cambiar dimensiones ni mecánicas. Local Godot 4.3 PASS 27/135/24 renders en proyecto mínimo; hashes Git exactos de arte 4edb9dd2 y test 717c09dc. LOD6/8/13 asignados 1332/1532/4052, visibles D0 996/1168/3620, 74 recursos/2475 instancias. Comparación visual: humo menos monolítico, escalera visible, aún revisión comercial. Auditor y CI completos pendientes. No promover a main antes de coordinar integración V1.4.
