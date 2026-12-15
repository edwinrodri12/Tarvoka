# Guardia G01 — recuperación aislada de acabado integral

Base 173aff5039b2fe988b3520e54cf7bb127517fab4, fuente aprobada como candidato técnico #1782 ea184b561e64c1aafdedf81a49033697e10f119f. Se recuperan 32 módulos exactos de Guardia: 29 añadidos y tres revisiones existentes (Grip, HelmetTrim, Shoulder). Se comprobaron todas las rutas preload/load literales de estos módulos: sus dependencias externas al bloque son idénticas en la base. No se trasladan el adaptador antiguo completo, el publicador, A08 ni el tablero. El cambio Grip evita poses tardías de cadáver y roll residual; HelmetTrim añade sampler opcional; Shoulder ajusta perfil del acabado de hombrera. Mantener candidato separado hasta validar no regresiones.

La integración añade un botón opcional al visor nativo existente. Recupera la protección física base y aplica el acabado integral sobre el mismo actor; restaura la combinación anterior con una segunda pulsación. No fuerza variantes de máscara elegidas por el usuario; no reemplaza el modelo táctico predeterminado ni promete persistencia del acabado al cambiar de facción o unidad. La composición de Pages y las pruebas históricas completas de navegación WebGL deben reconciliarse por separado, no publicar esta rama.

Fuente exacta de los módulos recuperados:
- scripts/ui/InfantryGuardArmTextileReview.gd — 4a070cce5ae8322b9b174d9cf883621eec0f088b
- scripts/ui/InfantryGuardBodyPreset.gd — d9e6a830c1b2f6b0f82e4cfd5d76ff4ae846758d
- scripts/ui/InfantryGuardBootUpperReview.gd — 047514f44547af8624a2efe97c14e3a0769f9e41
- scripts/ui/InfantryGuardChestPanelReview.gd — 18cf91cde6e80c09fa16c0a20e1d9c2492c1b51f
- scripts/ui/InfantryGuardContinuousMaskReview.gd — a7a2a1d3242b166c199e202a290df8f46129aa53
- scripts/ui/InfantryGuardCurvedVisorReview.gd — 81575213ff95bb9cf54c70040de14b71bfedf326
- scripts/ui/InfantryGuardEarPanelReview.gd — c5b35b8323c507e4b7bdbf02a0a448c7ba5f31a7
- scripts/ui/InfantryGuardEarSurfaceReview.gd — 67fdf61c680f959f850e154368785a96e6f3ea11
- scripts/ui/InfantryGuardEquipmentShellReview.gd — 3e5ab62095aa3194082dfe1387808619bf7fd6ba
- scripts/ui/InfantryGuardGripReview.gd — 8d03d648e497cfdceef306164f119181af19a72a (base b854d3c05ba1b48a72e7fe80812c1969cb509696)
- scripts/ui/InfantryGuardHeadComparison.gd — c2fd70582b30f9aff13ec7cbbde0229b79c4ecbe
- scripts/ui/InfantryGuardHelmetPanelReview.gd — 5af6826a12709833691cb6f6ee8f33d99e8a05df
- scripts/ui/InfantryGuardHelmetShellReview.gd — 721d153fb8403f811a70563def36182ec792a8bf
- scripts/ui/InfantryGuardHelmetTrim.gd — 20c29c7d996936d6b4abc914db3842879558bbd7 (base a8a9a343d3867d955b3588d061f383a7c7d2c584)
- scripts/ui/InfantryGuardIntegralLowerArmorReview.gd — 383dd3aeaee036851f83b48e53da3557f44a3c0f
- scripts/ui/InfantryGuardIntegralReview.gd — bf48bd55b0a77d31c3ce5ed3fcc0c98a2757ab64
- scripts/ui/InfantryGuardKneeBadgeReview.gd — a8a1d39839d82c0afe99fa77d7a347878f80930c
- scripts/ui/InfantryGuardLegPanelReview.gd — 935404e57d072044bd7f0e0213cada858b3076d7
- scripts/ui/InfantryGuardLowerBodyReview.gd — 970a5211d2b8805f50c4fd33da1bffe996bb5029
- scripts/ui/InfantryGuardMaskReliefReview.gd — 329975d14128d31f2c479ebd66e3eb6ab4d3b129
- scripts/ui/InfantryGuardMaskStudioModes.gd — 76a61530b3c1b02dad3698b8d57e2a49eabcfb10
- scripts/ui/InfantryGuardMaskSurfaceReview.gd — 1625174bd94a562bc18a835c2104b158ceb7acec
- scripts/ui/InfantryGuardNeckCollarReview.gd — 6ef2ea38a45d72da824e0fd94532badb34d05921
- scripts/ui/InfantryGuardPackTextileReview.gd — c880e2bfb58f2d2b4154f2d44b8ac34b809868ca
- scripts/ui/InfantryGuardRoundedMaskReview.gd — c59e45850213ab5118a55d407d01a63134075c22
- scripts/ui/InfantryGuardShellComparison.gd — 56923baa1e43c9b12b07daec2323be0fa1134e0e
- scripts/ui/InfantryGuardShoulderPanelReview.gd — ce0ee510c91f03e83c927f8c4b745a875d3b51af
- scripts/ui/InfantryGuardShoulderReview.gd — 83f6fbfa35b97cc8569ed2297ee34f3e42255fd9 (base ca4d170b51f2e14d8440807afaec461324200c3c)
- scripts/ui/InfantryGuardSoleSurfaceReview.gd — 10f96dd9d5fc643479011585d2631a73991316e7
- scripts/ui/InfantryGuardToeCapReview.gd — 38c8f3eb2ef6da8269b63baf2f657161dee4f28a
- scripts/ui/InfantryGuardUniformTextileReview.gd — 45cdd160789c1bc37a0bb17539098be7c6113c97
- scripts/ui/InfantryGuardVisorLaminateReview.gd — 41685ee0f7ec84f4aa185ca0856dd693459e41c0

QA nueva: 8 facciones, dos tamaños de ventana, botones reales, 24 PNG, inventario de materiales, restauración de recursos y raster, separación del ingeniero, liberación de actores. El resultado está pendiente. No afirmar acabado comercial ni publicación. Reanudar comprobando el run de esta rama, comparar las capturas con Bastion y revisar las pruebas de regresión Grip/HelmetTrim/Shoulder. Este PR es sucesor parcial de #1782, no autoriza cerrar o fusionar el histórico completo.

## Validación 15 diciembre
Run 49628464503 (job 152842659422) SUCCESS sobre 5690e5429571d3bdefc874ee49dfd9189b5584f8: 8 facciones, 24 PNG reales, restauración exacta de geometría y raster, 39 texturas corporales y 11 de cabeza, 0 actores retenidos y recibo verificado por SHA. No equivale a aprobación artística. Se recuperan además los dos tests originales de #1782 que acompañan las revisiones Grip y Shoulder, conservando sus negativos (33 acciones tardías por facción y muestreo denso de contacto de hombrera). Se añade gate de seis pruebas antiguas incluyendo agarre, ciclo de vida, casco, hombreras, cara en tablero y compartición de geometría. Los cuatro tests restantes se mantienen sin cambios. La nueva ejecución está pendiente.

## Inspección de capturas reales y cámara
Se descargó el artefacto 16922442449 de la primera ejecución: 24 PNG, los ocho pares base/restaurado coinciden píxel por píxel mediante comparación independiente RGB. Se observa mejora de casco y placas, pero sobra espacio vacío y el acabado aún no se declara comercial. Se añade encuadre opcional centrado y se corrige el botón Acercar casco para que, mientras está activo el integral, no reconstruya LOD13 ni pierda sus recursos. La cámara conserva y restaura su estado, se libera al reconstruir o salir de rol, y el giro manual detiene el 360°. No cambia la geometría. Se añade test de 16 PNG y ocho facciones; pendiente de nueva CI.
