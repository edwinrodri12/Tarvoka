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

Siguiente medida de R1, aún sin hacer: actualizar las unidades de forma incremental al mover, sin liberar terreno ni sectores. Hoy un movimiento sigue reconstruyendo la escena, aunque mucho más barata. Esta reconstrucción está muy acoplada a los receptores de restos (M02/M03/M04/M06/M07/M08/A03/A04/A06/A08) en `_refresh_from_board`, así que requiere un diseño aparte con sus propias pruebas.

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
