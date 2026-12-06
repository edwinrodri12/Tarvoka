# M03 Corbeta — V1.0, candidato 3D original
Estado: prototipo nativo de arte, sin aprobación artística ni integración táctica/Studio. El catálogo vigente mantiene M03 como escolta costera y futura familia de escolta; no modifica combate, sonar, campaña, economía ni la absorción de M04. M07 sigue en su propia cadena de QA.

Alcance exclusivo: M03CorvetteV1.gd, test_m03_corvette_v1.gd y QA dedicada. Silueta de escolta con casco cerrado estilizado, puente facetado, identidad de ocho facciones, cubierta, radar, detalle por LOD6/8/13, caché de geometría y efectos cosméticos preasignados. No representa especificaciones de un buque real. Las proporciones, colores neutros y componentes de cubierta son decisiones reversibles de prototipo, sujetas a revisión con Bastion.

Siguiente paso: validar Godot 4.3 y revisar renders reales, corregir contactos/visibilidad y acabado. No editar BattleTerrain3D, UnitModels3D, adaptadores ni Pages mientras estén reservados. Integración posterior solo con evidencia y coordinación.

## V1.0 evidencia y revisión

Run 47598651191 job 145921517092 SUCCESS, artefacto 15965318914 SHA256 186af48db7dbc14e6fc28a98a50f1d04acb1bdb3c7ab62ff81a62a5b36502a21 verificado localmente, CRC limpio. 27 variantes, 135 estados y 22 renders. Presupuestos asignados LOD6/8/13: 1320/1492/1852 triángulos; sanos visibles 932/1104/1464; 40 mallas únicas/1557 instancias. Revisión visual directa: silueta legible pero acabado básico; humo en conos escalonados y estela rígida, cubierta sin grano. No cumple todavía nivel Bastion.

## V1.1 candidato apilado

Humo volumétrico lobulado continuo, estela curva con color progresivo, plataforma de proa, registros y equipamiento de cubierta, grano opaco determinista de 64x64 con mipmaps solo LOD8/13. Sin cambio táctico. Exige pruebas de cierre de plume, presupuesto, textura compartida y renders equivalentes; no aprobar antes de ver V1.1 real. Mantener #1262 intacto durante CI; reconciliar candidato de arte tras revisar evidencia.
