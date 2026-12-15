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

## Bloqueo del publicador histórico detectado y corregido
El flujo Pages copia BastionStudioAdapter.gd desde el snapshot actual pero solo una lista histórica de módulos Guard; la nueva precarga InfantryGuardIntegralReview.gd no estaba incluida y rompería el import. Se añade staging de cierre transitivo exacto de referencias literales Guard, rechazo de fuentes ausentes/redirigidas, verificación SHA256 de cada módulo y prueba de la fuente real más cuatro fixtures negativos. Se añade gate de las dos pruebas nativas Guard sobre el host FINAL compuesto (no solo el visor base), antes del export Web. No se ha ejecutado el workflow de publicación ni se ha desplegado desde el candidato. El gate nuevo de staging se ejecuta en CI conjunta sin despliegue. Se conserva el checkout histórico y no se sustituyen otros activos.

## Continuación: regresión G05 detectada en CI
Run 49630743486, job 152850832365: el gate falla antes de Godot al exigir el literal LOD8, obsoleto tras la conservación de soldados nativos simplificados (8/6). Se ajusta el contrato estático al selector real y se amplía el test del noveno G05: familia nativa, identidad visual turquesa, kit premium ausente, malla opaca y pose/restauración. No se modifica ningún script de juego ni se reduce el presupuesto validado de ocho kits. El comparador GitHub entre la base jugable y fceb97a mostró 60 archivos modificados y ninguna ruta scripts/core/. La nueva validación nativa queda pendiente. Otros fallos observados, asignados a frentes independientes: test_landscape_command_results.gd:267 (audio/UX), test_dossier_comparison.gd:156 (viewport y recursos al salir). No se elimina ningún gate.

## Continuación: identidad canónica del helicóptero en visor móvil
Run 49630742862, job 152850828160: Godot importó correctamente y ejecutó el caso de rotación/daño/cambio de modelo; falló el único control final que aún buscaba «Helicóptero A01» en el selector. ModernArsenal asigna A05 a attack_heli y A01 a uav_recon; el adaptador actual muestra «A05 · Helicóptero HAT-29 · V14.15» y «A01 · Dron de reconocimiento · V30 FINAL». Se conserva la verificación de clipping y se valida por índice de rol, código canónico y revisión, incluyendo separación del dron. Se mantiene el nombre histórico del test/workflow y el marcador PASS para no romper consumidores. No se cambia el modelo, la UI ni sus reglas. Validación nueva pendiente.
