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
