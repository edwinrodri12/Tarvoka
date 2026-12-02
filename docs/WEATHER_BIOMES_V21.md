# Clima 3D y seis biomas V21 — 2026-12-02

Alcance: preservar tres climas, cinco tipos de terreno y cuatro biomas previos. Añadir dos identidades visuales seleccionables (desierto y urbano) con los índices 4 y 5; no cambian movilidad, combate, balance, guardados históricos o catálogo de edificios.

Clima: BattleWeather3D usa dos MultiMesh de hasta 144 elementos cada uno, origen exclusivo de casillas públicas visibles, un overlay de superficie conforme a la geometría, luz y fondo interpolados durante 1.2 s. El ahorro de batería suprime precipitación y sombras. La capa es visual; no modifica ni lee unidades ocultas. Las superficies cambian de humedad/cobertura de nieve visual, no simulan acumulación física.

Biomas: colores, arena y pequeñas ondulaciones, vegetación árida, asfalto y pavimento urbano, fondo, selección en Main/SkirmishSetup, paleta de minimapa y guardados mediante el validador existente. No añade edificios decorativos que pudieran confundirse con productores. No cambia el terreno táctico ni crea obstáculos falsos.

Validación prevista: ampliar test V20 conservando su marcador de CI, test V19, nueva prueba V21 en OpenGL real y capturas de ambos ambientes. Pendiente observar resultados exactos de CI y revisar capturas; el teléfono físico y la incorporación al visor publicado deben verificarse antes de certificar cierre comercial. No se requiere APK al usuario.

## Segundo bloque: robustez y acabado
- El clima fijo despejado evita construir mallas de efectos y precipitación; se conserva el mismo flujo de luces. El clima variable sí prepara recursos y mantiene los pesos visuales al reconstruir el tablero. Se distribuyen partículas por el conjunto visible sin sesgo por divisor de tamaño de mapa.
- Arena con ondas periódicas y pavimento con juntas mediante dos texturas procedurales de 64×64; pintura de carril horneada en las mallas de carretera existentes, sin draw calls por marcas; variantes 2D/minimapa compatibles.
- QA V21 cambia el clima con cuatro turnos autoritativos de BattleSession y reabre la vista real desde Main. Comprueba persistencia de pesos antes de interpolar y que no se modifica la partida por el efecto.
- Pendiente: publicación del Estudio histórico /batalla/ fijado a rama V19; requiere un puente seguro para mostrar el mismo render actual, no otro visor ni sustituir los modelos aprobados. No confundir el código V21 en rama con publicación web efectiva.

## Tercer bloque: un único visor
El Estudio publicado principal incorpora una nueva categoría BIOMAS Y CLIMA 3D mediante un adaptador aditivo sobre el catálogo de campamentos, usando exactamente BattleTerrain3D y BattleWeather3D del snapshot de publicación. Conserva el mismo SubViewport y cámara, vuelve a las categorías de unidades y edificios y no añade órdenes ni recursos al estado de partida. Se mantiene /batalla/ V19 como ruta histórica. Prueba real de cambio entre categorías y los seis biomas incorporada a Pages. Estado: código en rama, pendiente CI y publicación verificadas.

## Auditoría estática final de esta ejecución
- Prueba Web situada después de import Godot, no antes. Se preserva visibilidad previa de controles aunque pertenezcan a varias listas; sustitución de malla sin punteros a nodos eliminados. La capa húmeda/nieve queda sobre asfalto y marcas viales.
- Prueba ampliada de orígenes visibles en los tamaños/biomas ya cubiertos por V20, existencia de geometría desierto/urbano, opacidad de cobertura y movimiento efectivo de partículas. No se ha ejecutado localmente: el entorno no contiene Godot y Git directo no resuelve github.com. Consultar los checks exactos del PR #1033 y corregir cualquier fallo antes de integrar. Revisar capturas de Web y Android; la prueba física queda para la fase final del juego.


## Integración concurrente — radar 3D
Se reconcilió con main `7bbb52f1` sin perder la huella proyectada del radar, sus preferencias, la actualización M01 V1.21 ni el catálogo de clima. Se amplía la prueba V21 para verificar la huella del radar antes/después de reconstruir el terreno y la recuperación de partículas/sombras al salir del ahorro. No equivale a ejecución Godot; CI pendiente del nuevo commit.

## Dependencia del visor y evidencias de cierre
Se confirmó que el checkout histórico `feat/infantry-barracks-v5-final-corner-clearance-20261116` no tiene Weather.gd; el ensamblado V21 ahora lo copia y compara con el mismo snapshot del renderizador, sin afectar versiones anteriores. Scenarios.gd coincide por SHA de blob. La prueba del mismo visor genera 18 PNG (6 biomas × 3 climas), verifica cambios de imagen, estado meteorológico y vuelta a despejado, y exige las 18 evidencias en CI. Se conserva el log y las capturas como artefacto. Pendiente ejecución exacta de Godot y revisión visual.

## Cierre de regresiones — 2 diciembre
En `b815890` CI V20/V21, V19, APK, visor, motor y HUD pasaron. Artefacto `tarvoka-v21-six-biomes-three-climates-native-studio` registrado (18 PNG exigidos por CI); imágenes aún no inspeccionadas individualmente. Tres workflows fallaron: G11 V29 capturas, G11 launcher y City V5. Se mantienen los contratos de capturas históricas G11 de cuatro biomas, mientras los tests funcionales recorren los seis y V21 conserva su matriz de 18. City V5 se adapta a la realidad de main: dos capitales HQ V24 y dos ciudades civiles V4, con validaciones específicas y sin cambio de modelos ni reglas. Se requiere repetir CI del nuevo head; no se ha confirmado la causa exacta del fallo City mediante logs (endpoint no disponible), solo se ha corregido la incompatibilidad comprobable por código.

## Inspección visual del artefacto real y corrección de superficie
Se descargó y revisó la matriz de 18 PNG de 838×648 del artefacto 15586360930 (run 46837874210, b815890). El log Godot 4.3/OpenGL confirma PASS del visor. Las tres condiciones se distinguen; se detectó que las crestas desérticas rectangulares sobresalían de la capa húmeda/nevada. Se unifica la geometría de crestas y cobertura mediante un anillo sin solape y una cima compartida, con variación determinista, sin nuevas capas ni cambios de altura táctica. Prueba de vértices y número de triángulos en los mapas existentes. El visor añade los seis sitios reales de la economía clásica en el escenario de inspección (sin órdenes) para evaluar también la convivencia con ciudades, HQ y cuarteles. Pendiente inspeccionar renders del nuevo commit, no se declara aprobado por las imágenes anteriores.
Los logs exactos de los tres fallos previos confirmaron City V5 línea 127 (esperaba V4 en una capital HQ), G11 V25 contador de cuatro y G11 V29 galería de doce. Las correcciones ya estaban guardadas en 4ab266e/e318dd8; se deben verificar de nuevo.

## Ruta alternativa de CI y cierre de ciclo
PR activo #1045, misma rama e historial que #1033. Los endpoints de runs/check-runs/check-suites no registraron ejecución del head 9b2cdfe incluso después de reabrir y recrear el PR. Se amplía el workflow nativo V20/V21 con disparador push de la rama y main, manteniendo pull_request y workflow_dispatch. En push de la rama o dispatch se ejecutan además las tres pruebas históricas fallidas (G11 V25, G11 V29 capturas y City V5) en el mismo checkout y se archivan logs/capturas sin ocultar errores. La prueba V21 cubre el ciclo completo mediante BattleSession, clima fijo despejado sin buffers en mapa real de 40×30, lluvia fija en mapa de 1200 casillas, límite de partículas y ahorro. No se ha ejecutado esta revisión aún. Entorno local: Godot y conectividad GitHub directa no disponibles. No fusionar hasta verificar CI exacta y capturas nuevas.

### Activación comprobada
El commit 811c5d9 activó realmente el workflow por push (run 46933765285; Godot import exitoso, GPU aún en curso al preparar el siguiente commit). Se habilita el mismo disparador para el visor unificado, checkout de SHA exacto en rama V21, grupo de concurrencia aislado y artefacto de previsualización descargable; no se permite desplegar desde la rama. El workflow nativo conserva y comprueba el SHA del checkout. Se debe verificar el resultado del nuevo head antes de merge; no se interpretan comprobaciones en curso como aprobadas.
