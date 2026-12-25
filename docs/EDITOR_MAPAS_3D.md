# Editor de mapas 3D (24-dic)

Petición de Edwin: que los mapas del jugador se vean en 3D como una partida normal, con un editor completo. Se abre en **Escaramuza → CREA TU PROPIO MAPA EN 3D**.

## Qué permite

- Dibujar sobre el mismo tablero 3D de la batalla: terreno (pincel, relleno, simetría), edificios de cada bando o neutrales, unidades, mover, copiar, borrar, deshacer y rehacer.
- Tamaños de 10 × 8 a 48 × 36, biomas, clima fijo o cambiante, niebla, primer turno, créditos por mando y señales por controlar.
- Duelo, equipos y todos contra todos, con las mismas reglas de Conquista. Evolución y poderes activos.
- Biblioteca de mapas propios, copia por código y lectura de los mapas del editor anterior.
- Un mapa en el que nadie puede ganar avisa, pero deja jugar.

Un dedo dibuja; dos dedos mueven y amplían. Se abre con el mapa entero a la vista y la cuadrícula puesta. **Cámara → Ver el mapa entero** vuelve a esa vista.

## Archivos

`scripts/community/PlayerMap.gd` (documento, validación, código y arranque), `PlayerMapEditor.gd` (herramientas), `PlayerMapEditorScreen.gd` y `PlayerMapBoard3D.gd` (pantalla), `PlayerMapLibrary.gd` (guardado en `user://tarvoka_player_maps_v2`), `BuildingPortraits.gd` (miniaturas 3D). Pruebas: `tests/test_player_map.gd`, `test_map_editor_view.gd`, `test_local_map_battle.gd`, `test_local_map_victory.gd`.

El taller en red conserva el editor V1.

## Reconstrucción del terreno

La caché de sectores nunca acertaba sin niebla porque su clave se modificaba después de guardarla. Corregida, y se reutilizan crestas y dunas. Al cambiar una casilla en el PC de desarrollo: 24 × 18 pasa de 131-160 ms a 57-69; 48 × 36 de 462-838 a 184-236. La primera construcción sigue tardando (hasta 5,4 s en desierto de 48 × 36). Sin medir en teléfono.