# Visual integration candidate — 15 diciembre 2026

No fusionar automáticamente en la rama jugable. Se prepara una rama conjunta para evitar que Codex tenga que resolver manualmente el mismo adaptador en tres PR.

- Base compartida del adaptador: 173aff5039b2fe988b3520e54cf7bb127517fab4.
- PR #1842 d20f071ceaa32c14a989dee5dbacb18fe1b25ca5: M03, G13, A05 y continuidad M05.
- PR #1844 9e3b66ab3ad3700b8cf46460787e91f06dccabba: Guardia integral, regresiones y cámara.
- PR #1847 2dee0856b1da53af171ccbe0dbaa51997fb3cce3: catálogo naval, acciones M01/M05 y agua.
- Reconciliación: ambos parches del adaptador se reaplicaron al blob base y se comprobó identidad textual (ignorando salto final). Son exclusivamente inserciones. Los cuatro puntos de inserción comunes se ordenaron Guardia → naval para liberar primero su cámara y conservar las dos familias de funciones. No se descartó ninguna línea de ambos parches.
- Las demás rutas no se solapan, se copiaron blobs exactos. Se ajustó el alias de audio de impacto pesado de M01/M05 y se libera la propiedad del tween al finalizar. La prueba de hundimiento compara la transformación rígida completa, no presupone que el origen de la malla sea cero.
- Se añadió prueba de dos ciclos de selección de ocho roles, recursos, cámara/viewport, agua, controles y destrucción de actores anteriores, más ejecución unificada de siete pruebas nativas y tres pruebas del compositor web. Las ramas históricas conservan sus pruebas más amplias.
- Evidencia previa: Guardia 49628464503 SUCCESS; naval 49629627979 SUCCESS; composición y A05 49628220952 SUCCESS; M03 49627735851 SUCCESS. No son pruebas del nuevo commit integrado.
- Pendientes: CI de este candidato y de las tres ramas; revisar capturas nuevas; no despliegue Pages ni APK física; revisar edificios, clima, terrenos y cuatro bocetos anteriores de infantería. No confundir recuperación técnica con aprobación artística.
