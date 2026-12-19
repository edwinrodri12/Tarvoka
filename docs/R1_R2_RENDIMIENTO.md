# R1 y R2 · Rendimiento al seleccionar/mover y orientación (#1857)

Rama: `claude/f1-f2-fog-mobility` (comparte presentación con F1/F2). Base: `d70727d`.

Toda la evidencia de este documento es **provisional**: Godot 4.8 en Windows, CPU de escritorio, modo headless. Falta repetirla con Godot 4.3, que no está instalado en esta máquina, y medirla en un Android físico, que no está disponible. Aquí no se declara resuelta la congelación que Edwin observó en Android: solo se documenta lo medido y lo corregido.

## Diagnóstico medido

Herramientas:
- `tools/qa/profile_select_move.gd` mide Main y la vista 3D, a 10x8 y 40x30. Desglosa por fase y por rol.
- `tools/qa/profile_unit_models.gd` mide, por rol, el tiempo de construcción y de clonado, los nodos y las mallas.

Hallazgos:

1. Cada selección reconstruía la capa de alcances dos veces. Corregido en d88fdf9, con una clave de memo. Toque de selección a 40x30: p50 25,1 → 7,6 ms.
2. Confirmar un movimiento libera y reconstruye toda la escena 3D (`_refresh_from_board` → `open_from_state` → `Terrain.build`). Antes de R1, a 40x30:
   - `Terrain.build`: 81 ms, de los cuales unidades 50, sectores 14, recolección 7 y sitios 5,5.
   - Refresco completo: aproximadamente 111 ms.
3. El coste de las unidades lo dominan los modelos pesados (nivel 8):

   | Modelo | Construcción | Mallas |
   |---|---|---|
   | Tanque G09 | 60–64 ms | 601 |
   | Ingeniero | 63 ms | 283 |
   | G13 | 13 ms | — |

   El tanque no reutilizaba ningún recurso entre instancias: 0 de 593 mallas y materiales compartidos.
4. No se fusionan a ciegas las mallas del tanque: 48 de sus 53 nombres de pieza los usan el código de daño, pulido y pintura. Hornear un LOD táctico que conserve esos nodos queda como tarea del flujo de arte (A1/A2).

## R1 · Caché de plantillas de modelos (`scripts/ui/UnitModelTemplateCache.gd`)

`Models.build(role, faction, finish, level)` depende solo de sus parámetros. Para los roles permitidos, la primera construcción se empaqueta una vez en un `PackedScene`, y las unidades siguientes se instancian a partir de él.

- **Se comparte:** recursos `Mesh` y `Material`, y los recursos guardados en metadatos de revisión antes/después. Ya había precedentes: la caché de mallas del caza y las primitivas compartidas de la Guardia.
- **Es propio de cada instancia:** cada nodo, transformación, visibilidad y contenedor de metadatos (copia profunda).
- **Guard por plantilla:** si el modelo tiene scripts adjuntos o metadatos que apuntan a nodos, `NodePath`, RID, Callable u otros objetos que no son recursos, nunca entra en caché. Esas referencias seguirían apuntando a la plantilla. Por ejemplo, el dron A01 se rechaza.
- **Lista permitida:** solo `tank` y `mobile_aa` (también alias `bulwark` y `sam`). Antes de añadir cada rol se auditó su código en ejecución:
  - `TankDamage3D` y `TankVisualRig3D` solo cambian visibilidad y transformaciones; el rig ya documenta que los materiales pueden compartirse.
  - `G13BattleActionsV70` no toca materiales.
- **Excluidos con motivo:**
  - Ingeniero: guarda `tarvoka_v17_damage_flash`, materiales que pueden alterarse por instancia.
  - Dron A01: referencias a nodos.
  - El resto de roles: no auditados.
- No cambia reglas, guardados, red, el filtrado público ni la calidad gráfica. Cada modelo es idéntico por valor a una construcción nueva.

Prueba: `tests/test_r1_unit_model_template_cache.gd`. Cubre:
- Determinismo de `Models.build`: construir en caché no elimina variedad visual entre unidades.
- Igualdad por valor entre una instancia cacheada y una construcción nueva: rutas, clases, transformaciones, visibilidad, sombras, capas, rangos de visibilidad, mallas (tipo, superficies, AABB, longitudes), materiales por propiedades y metadatos.
- Independencia entre instancias en nodos y contenedores; ausencia de `owner`.
- El guard rechaza metadatos con nodos.
- `Terrain.build` reconstruido dos veces da el mismo resultado y reutiliza plantillas.

Coste medido de miss frente a hit:

| Modelo | Miss | Hit |
|---|---|---|
| Tanque LOD8 | 90 ms | 2,1–2,9 ms |
| Tanque LOD6 | 33 ms | 1 ms |
| Tanque LOD13 | 130 ms | 3 ms |
| G13 LOD8 | 16 ms | 0,5–0,9 ms |
| G13 LOD13 | 36 ms | 1,2–1,8 ms |

Efecto en `profile_select_move` a 40x30, antes de la ruta G13:

| Medida | Antes | Después |
|---|---|---|
| `Terrain.build` | 81 ms | 44 ms |
| Unidades | 50 ms | 18 ms |
| Tanque | 27,7 ms | 1,3 ms |
| `_refresh_from_board` | ~111 ms | 53–62 ms |

### R1 · Caché de sectores de terreno (commit e68c8f4)

Al confirmar un movimiento se reconstruye la escena 3D, pero la mayoría de los sectores de 8x8 casillas conservan las mismas casillas públicas.

- **Clave:** la malla de un sector es función pura de cuatro cosas: sus casillas, el anillo de una casilla a su alrededor (que leen las alturas de vértice y los tintes de esquina), el bioma y la calidad.
- **Acierto y fallo:** un sector idéntico se instancia desde una copia empaquetada en vez de regenerar su geometría `SurfaceTool`. La igualdad se comprueba sobre los datos completos de la clave, no solo sobre su hash. Cualquier cambio de niebla, terreno o bioma reconstruye el sector.
- **Contador público:** el contador `terrain_blend_palette_samples` se restaura exactamente en un acierto.
- **Prueba** `tests/test_r1_terrain_chunk_cache.gd` (175 comprobaciones):
  - 6 biomas × niebla × calidad: la escena cacheada es igual a una construcción desde cero, vértice a vértice (arrays de superficie, materiales, metadatos), y en todos los contadores públicos.
  - Tras un movimiento que revela niebla, los sectores sin cambios se reutilizan, los cambiados se reconstruyen, y el resultado es igual a una construcción desde cero.

### R1 · Plantillas de instalaciones (commit 6eddfee)

- **Fábricas puras:** `CivilianCity.build(tier, faction, damage, lod)`, `Headquarters3D.build(level, faction, damage)` e `InfantryBarracks.build(level, colour, damage)`.
- **Caché genérica:** `UnitModelTemplateCache.cached(key, builder)` aplica el mismo guard por plantilla que la caché de unidades. Las tres funciones `build_site()` instancian desde ella.
- **Sin estado compartido mutable:** en ejecución solo el LOD de la ciudad sustituye sus propios hijos, por instancia. Nada edita mallas ni materiales compartidos.
- **Instrumentación:** `render_stats.site_build_us` registra el coste por tipo de instalación (solo metadatos).
- **Prueba** `tests/test_r1_site_template_cache.gd` (191 comprobaciones):
  - Determinismo de cada fábrica para 4 facciones × 3 niveles de daño.
  - La instancia cacheada es igual por valor a una construcción nueva. Se normalizan los contadores de nombres automáticos del motor (`@Node3D@N` / `_Node3D_N`), que difieren entre dos construcciones cualesquiera.
  - Cambio de LOD de ciudad independiente entre instancias.
  - Una segunda escena en vivo es idéntica a la primera y reutiliza plantillas.
- **Coste medio fallo/acierto:**

| Instalación | Fallo | Acierto |
|---|---|---|
| Ciudad LOD2 | 3,5 ms | 0,13 ms |
| Ciudad LOD0 | 8,2 ms | 0,47 ms |
| Cuartel de infantería | 6,0 ms | 0,32 ms |
| Cuartel general | 0,6 ms | 0,04 ms |

### Efecto acumulado de R1 en `tools/qa/profile_select_move.gd`

Escritorio Windows, Godot 4.8, provisional.

| Medida | 40x30 antes de R1 | Plantillas de unidades | + sectores | + instalaciones |
|---|---|---|---|---|
| `Terrain.build` | 81 ms | 44 ms | 22 ms | 18,7 ms |
| `_refresh_from_board` | ~111 ms | 53–62 ms | 33 ms | 30,5 ms |
| Toque de confirmar movimiento | 137 ms | 75 ms | 42 ms | 40 ms |

En 10x8 con economía, `Terrain.build` baja de 19,3 a 10,1 ms y `_refresh_from_board` de 31 a 21,6 ms.

Lo que queda del coste es la reconstrucción de nodos y los receptores de restos de `_refresh_from_board`. La actualización incremental solo de unidades sigue descartada por ahora: está acoplada a unos diez receptores (M02/M03/M04/M06/M07/M08/A03/A04/A06/A08) y requiere un diseño aparte con sus propias pruebas. Antes de seguir optimizando hay que medir en Android real.
## R2 · Orientación persistente y reloj de efectos (commit 5c10275)

- `BattlePublicMotion3D` guarda el último rumbo público por bando observador y por unidad:
  - Al desplegarse, la unidad mira hacia el lado opuesto, siguiendo el eje largo.
  - El movimiento gira la raíz del vehículo con `TankRig.heading_yaw`; los modelos miran hacia -Z.
  - El ataque de infantería registra su dirección.
  - Al terminar el efecto se reaplica el rumbo guardado.
  - La infantería gira su propio hijo `Infanteria_3D`, no la raíz.
- `Battle3DMapView` reaplica los rumbos tras cada reconstrucción y los borra con el marcador de cámara al cambiar de partida o de observador.
- `TouchBoard` limita cada paso de presentación a 50 ms (`MAX_EFFECT_STEP`). Un cuadro largo (reconstrucción, recolección de basura, vuelta desde segundo plano) ya no consume la animación entera de golpe.
- Prueba: `tests/test_r2_heading_and_effect_clock.gd` (17 comprobaciones).

## Resultados de regresión (Godot 4.8, perfil aislado)

- **OK:** test_r2_heading_and_effect_clock, test_r1_unit_model_template_cache, test_visibility, test_p010_fog_diamond, test_p010_visibility_parity, test_touch_board, test_battle_public_motion, test_3d_multiturn_hotseat, test_battle_camera_continuity, test_battle_ui_motion, test_attack_helicopter_v14_13_motion, test_m03/m04/m08 motion, test_ost43_all_campaign_routes, test_ost43_battle_session_routing y las suites p010 de rutas.
- **Fallan igual en la base `d70727d`, por tanto ya existían:** test_bastion_v9_distance_motion (2 comprobaciones), test_live_battle_four_biomes_v20 (aserción en la línea 129), test_online_battle_screen y test_online_lobby_screen.
- El barrido 3D final con la caché está en la sección siguiente.

## Medición con OpenGL real · 19-dic (Godot 4.3, Iris Xe)

`profile_select_move.gd` con `--rendering-method gl_compatibility`, CPU de escritorio, 10 repeticiones. No es una medida de Android.

| Paso | 10x8 | 40x30 |
|---|---|---|
| Seleccionar (toque) | 4,7 ms | 10,0 ms |
| Previsualizar movimiento | 10,0 ms | 11,8 ms |
| Confirmar movimiento | 59,2 ms | 68,3 ms |
| `_refresh_from_board` completo | 49,2 ms | 51,4 ms |

Desglose del refresco a 40x30, por mediana:
- `Terrain.build`: 29,7 ms.
- Liberar la escena anterior: 5,5 ms.
- `inspect_cell`: 2,8 ms.
- Rumbos R2: 2,2 ms.
- `add_child`: 1,5 ms.

**Cuidado con el modo headless.** El renderizador ficticio infla la liberación de la escena hasta unos 65 ms. Ese coste aparece solo con las mallas primitivas únicas de cuatro unidades. Con OpenGL real la liberación cuesta entre 3,5 y 7 ms. Las decisiones de optimización deben basarse en ejecuciones con OpenGL, nunca en tiempos headless de liberación.

**Siguiente optimización con mayor impacto:** confirmar un movimiento todavía reconstruye toda la escena 3D, y el 58 % de ese tiempo es `Terrain.build`. Hay que actualizar solo la unidad movida y la niebla, con la misma autoridad pública y sin tocar reglas. Así se evita reconstruir el terreno, los sectores y los edificios.
