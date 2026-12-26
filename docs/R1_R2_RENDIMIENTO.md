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

## Caché de plantillas, segundo lote · 19-dic

**Qué cambia**
- `UnitModelTemplateCache` admite ahora más roles: la familia de infantería (rastreador, urbana, defensa, antitanque, francotirador, logística, sanitaria y comando), la guerra electrónica G15, el destructor y el APC P06. Los dos caminos del APC en `BattleTerrain3D` pasan por la caché.
- Roles excluidos a propósito:
  - Patrulla: el humo LOD13 anima su `ShaderMaterial`.
  - Ingeniero: crea materiales de destello por instancia.
  - Dron de reconocimiento: guarda referencias a nodos en metadatos.
  - Guardia (`line`): ya comparte primitivas con su propio pool por mapa, que debe liberarse con el mapa, y cada instancia es dueña de sus materiales. La prueba aprobada `test_guard_tactical_primitive_sharing` falló al incluirla.

**Defecto encontrado y corregido**
- La auditoría en batalla real detectó que el movimiento del APC (`APCTacticalLOD8.pose`) gira las ruedas escribiendo en el `MultiMesh`. Con una plantilla compartida, mover un APC habría girado las ruedas de todos los APC de esa facción, y la plantilla habría quedado posada.
- Ahora cada modelo de la caché tiene su propio `MultiMesh`, tanto en el acierto como en la copia que se empaqueta en el fallo. La malla instanciada y sus materiales siguen compartidos.
- La corrección es general: protege también a cualquier otro equipo de rodadura que anime instancias.

**Prueba nueva: `tests/test_r1_template_cache_roles.gd` (396 comprobaciones, OpenGL)**
- Cada rol nuevo, en LOD6 y en LOD8 con acabado y para dos facciones, coincide con una construcción nueva. Se comparan todas las propiedades almacenadas de mallas y materiales, de forma recursiva.
- Dos APC de la caché: mover uno no cambia el otro ni la plantilla.
- Batalla real en `Main` con la vista 3D abierta, 11 roles lógicos (con el tanque y el antiaéreo del primer lote), 63 acciones de ambos bandos, daño y bajas. Al terminar, todas las plantillas siguen siendo idénticas a una construcción nueva.
- Workflow nuevo `f1-u-r-branch-qa.yml`. Ejecuta las 12 suites de esta rama (F1/F2, U1/U2, R1/R2), que antes no corría ningún CI: las de reglas e interfaz en headless y las R1/R2 con OpenGL bajo Xvfb, donde no generan errores espurios del renderizador ficticio.

**Medición con OpenGL real** (Iris Xe, mapa 40x30, `profile_select_move.gd --army 20`, 52 unidades, medianas de 10 repeticiones; no es una medida de Android)

| Paso | Antes | Después |
|---|---|---|
| `Terrain.build` | 146,8 ms | 68,5 ms |
| Unidades dentro de `Terrain.build` | 128,4 ms | 52,3 ms |
| `_refresh_from_board` completo | 188,1 ms (p95 251) | 103,2 ms (p95 110) |
| Confirmar movimiento (toque) | 239,8 ms | 166,0 ms |

Por rol, cada instancia pasa de 30,9 ms a 3,3 ms en guerra electrónica, de 5,7 ms a 0,6 ms en infantería y de 1,2 ms a 0,2 ms en el APC.

**Lo que queda.** El resto del coste de confirmar un movimiento es la reconstrucción completa de la escena, y la siguiente mejora es la actualización incremental. Logística G16 (6,9 ms por instancia) queda pendiente de auditar sus scripts de daño antes de cachearla.

## Panel de medición en el dispositivo · 19-dic

- **Cómo se usa.** En la batalla 3D en vivo, un toque con tres dedos sobre el mapa abre o cierra un panel de solo lectura.
  - El nodo `RendimientoPruebas` (`scripts/ui/BattlePerfOverlay.gd`) no existe hasta el primer uso.
  - No se guarda en las preferencias ni recibe toques.
  - El gesto no cambia nada más: el tercer dedo ya solo reiniciaba el pellizco y nunca producía un toque.
- **Qué muestra:**
  - FPS y tiempo de cuadro (p50, p95 y peor) de los últimos 120 cuadros.
  - Coste de la última reconstrucción completa de la escena 3D, su máximo y cuántas veces ha ocurrido.
  - Llamadas de dibujo, objetos y primitivas.
  - Memoria estática, memoria de vídeo y número de nodos.
  - Tamaño del mapa y número de unidades.
  - Modelo del dispositivo, GPU y renderizador.
- **Para qué sirve.** Edwin puede hacer una captura en el Galaxy S23 Ultra, y sus cifras sustituyen a las de escritorio como base de las siguientes decisiones.
- **Prueba:** `tests/test_r1_performance_overlay.gd` (15 comprobaciones, OpenGL, en `f1-u-r-branch-qa.yml`):
  - el panel no existe por defecto;
  - el pellizco con dos dedos no lo abre;
  - tres dedos lo abren y lo cierran;
  - el gesto no da órdenes ni selecciona;
  - el panel informa de cada dato.
- **Primer hallazgo en escritorio** (Iris Xe, 10x8, 12 unidades): unas 2.700 llamadas de dibujo y 3.850 objetos por cuadro. En GPU móvil, con GLES3, eso pesa probablemente más en los FPS que la reconstrucción en CPU. Es el siguiente objetivo, pendiente de confirmar con la captura del teléfono: agrupar mallas estáticas y reducir los objetos por unidad y por sombra.

## El tablero 2D ya no se dibuja bajo la vista 3D · 19-dic

- **Causa.** El panel de medición permitió descubrirla: el reparto de llamadas de dibujo (`tools/qa/zz_drawcall_probe.gd`, solo local) mostró que el tablero 2D se seguía dibujando en cada cuadro detrás de la vista 3D a pantalla completa, aunque esta lo tapa con un fondo opaco.
- **Coste antes del cambio, con OpenGL:**

  | Mapa | Total | Del tablero 2D oculto | Objetos totales |
  |---|---|---|---|
  | 40x30 | 5.157 llamadas | 3.667 (71 %) | 10.529 |
  | 10x8 | 2.733 llamadas | 368 | — |

- **Cambio.** `Battle3DMapView` oculta el tablero solo mientras la vista es visible y su rectángulo lo cubre por completo. Lo restaura antes de ocultarse en `close_view`, cuando cambia la visibilidad (por ejemplo, cuando el centro de mando cierra la vista) y al salir del árbol.
- **Lo que no cambia:**
  - El `_process` del tablero, el ritmo de la IA, las reglas y las órdenes siguen funcionando.
  - El audio de clima y los efectos ya seguían al propietario 3D (`_sfx_live_3d`).
  - Godot entrega la notificación de visibilidad a la vista antes de emitir la señal que escucha el tablero.
- **Resultado:**

  | Mapa | Llamadas de dibujo | Objetos |
  |---|---|---|
  | 40x30 | 5.157 → 1.490 (−71 %) | 10.529 → 2.204 |
  | 10x8 | 2.733 → 2.365 | — |

  Además, el tablero oculto ya no repite su `_draw` mientras está cubierto.
- **Prueba:** `tests/test_r1_board_occlusion.gd` (11 comprobaciones, OpenGL):
  - el tablero se oculta y sigue procesando;
  - las llamadas de dibujo bajan al menos a la mitad a 40x30;
  - el turno avanza con el tablero oculto;
  - el tablero se restaura al cerrar, al abrir el centro de mando y al salir la vista del árbol.
- **Lo que queda a 10x8.** Las unas 2.300 llamadas restantes son la propia escena 3D. Cada objeto cuenta dos veces (pasada de color y de sombra). Los mayores consumidores son las instalaciones urbanas (219 mallas sueltas cada una) y algunas unidades (226 piezas). El siguiente paso es fusionar las mallas estáticas de las instalaciones por material dentro de su plantilla.

## Fusión de mallas estáticas de los edificios · 19-dic

**Cambio**
- `scripts/ui/StaticMeshBatcher.gd` reúne, dentro de un mismo modelo de instalación, todas las mallas estáticas que se dibujan con un material idéntico en contenido. El resultado es un `MeshInstance3D` por grupo, con los vértices ya transformados al espacio local del modelo.
- Solo fusiona mallas que nada puede direccionar por separado: sin script, sin metadatos, sin hijos, visibles, con material opaco, sin superposición, sin rango de visibilidad y sin transformación reflejada.
- Los contenedores, con sus nombres y metadatos, se conservan. Las pruebas y el código que buscan una etapa por nombre la siguen encontrando.
- Hay una instancia por material, y no una sola por edificio, para que el número de instancias siga reflejando el nivel de detalle (lo exige `test_civilian_city_battle_v5`).

**Dónde se aplica:** solo en la batalla en vivo.
- `CivilianCityBattle3D.build_site` y `InfantryBarracksBattle3D.build_site`, dentro de su plantilla en caché.
- El cambio de detalle de la ciudad en tiempo de ejecución (`set_runtime_detail`).
- `build()`, la escultura aprobada que usa el Estudio, no cambia.
- `actual_3d_meshes` sigue siendo el número de piezas de arte. Se añade `static_mesh_batches`.
- El cuartel general ya estaba consolidado (`MallaConsolidadaMapaV5`).

**Resultado por modelo (superficies dibujadas)**

| Modelo | Antes | Después |
|---|---|---|
| Cuartel N1 | 178 | 66 |
| Cuartel N2 | 450 | 82 |
| Cuartel N3 | 815 | 90 |
| Ciudad T1 LOD0 | 179 | 32 |
| Ciudad T3 LOD0 | 384 | 38 |
| Ciudad T3 LOD2 | 45 | 16 |
| Ruinas (D4) | 14 | 4 |

Cada superficie ahorrada evita una llamada de dibujo en la pasada de color y otra en la de sombras.

**Equivalencia visual.** `tests/test_r1_static_mesh_batching.gd` (124 comprobaciones, OpenGL) renderiza cada caso original y fusionado con la misma cámara, luz y sombra. Para los 9 casos de cuartel y los 8 de ciudad:
- el edificio ocupa entre el 12 % y el 25 % del encuadre;
- difieren como máximo el 0,0017 % de los píxeles (redondeo de coma flotante);
- se conservan los contenedores y sus metadatos, los metadatos de la raíz y la caja envolvente;
- en la batalla en vivo, las instalaciones llegan fusionadas, y el cambio a LOD0 de la ciudad mantiene la fusión.

**Batalla real** (OpenGL, Iris Xe, apertura por defecto):

| Mapa | Antes | Después | Acumulado del día |
|---|---|---|---|
| 10x8 | 2.365 llamadas | 1.405 (−41 %) | desde 2.733 (−49 %) |
| 40x30 | 1.490 llamadas | 1.266 | desde 5.157 (−75 %) |

**Resto de instalaciones (medido).** La base aérea, la base naval y el centro de drones ya son una sola malla. Tienen 4 o 5 superficies, cada una con un material distinto, en los perfiles cercano y lejano: el fusionador no encuentra nada que unir. Las fábricas y los depósitos tienen 6 piezas.

**Barrido.** Las 15 suites de instalaciones y de batalla 3D pasan con OpenGL y sin errores (ciudad V4/V5/V7, cuartel V11, cuartel general V24, caché de instalaciones, cuatro biomas, ocultación del tablero, HUD inmersivo, partida local por turnos, secuencia de la IA A08, clima V21).

**Siguiente paso: las unidades.** En la batalla 10x8 el tanque tiene 226 piezas, el antiaéreo móvil 78, el explorador 47 y la infantería de línea 42. El código de animación busca piezas por nombre: torreta, cañón, chasis, `RuedaG09V7_*`, `G09V14*`, antenas, arma secundaria y efectos. Por eso hay que fusionar solo dentro de cada parte rígida y conservar las piezas direccionadas.

## Fusión de mallas del tanque G09 · 19-dic

**Cambio.** `UnitModelTemplateCache.battle_ready` fusiona por material las piezas estáticas del tanque antes de guardarlo en caché. Solo afecta a la batalla en vivo. El Estudio y el Arsenal construyen con `Models.build`, sin fusión.

**Piezas móviles.** Se conservan como nodos propios y su contenido estático se fusiona dentro de ellas, así que siguen moviéndose juntas:
- torreta, cañón y chasis;
- las 14 ruedas y los 14 bujes;
- los 4 efectos.

Los nombres salen de las constantes del propio rig (`TankVisualRig3D`). La fusión no usa ninguna lista escrita a mano.

**Por qué no se aplican las etapas de daño.** `TankDamage3D.apply_stage` solo se llama desde el Estudio y el Arsenal (comprobado con grep).

**Cómo se verifican las piezas móviles.** `StaticMeshBatcher.discover_dynamic` pone una copia del modelo en 9 tipos de pose, 10 instantes y 2 orientaciones, y lista todo nodo cuya transformación, visibilidad, malla o material cambie. Las 16 variantes probadas (calidad 31/13/8/6, con y sin acabado, dos facciones) solo cambian esas 35 piezas. La prueba falla si aparece otra.

**Coste de la fusión.** Bajó de 228 a 38 ms por plantilla (escritorio) gracias a dos cambios:
- la clave de material es ahora el `Array` de valores, que se compara en C++ (antes se convertía cada propiedad a texto);
- los arrays se concatenan una sola vez, para evitar las copias de `Packed*Array`.

Las tangentes solo se conservan si el material las lee: mapa de normales, de altura, anisotropía, detalle, capa transparente, retroiluminación o refracción.

**Superficies por variante**

| Variante | Antes | Después |
|---|---|---|
| Batalla, calidad normal (L6 sin acabado) | 226 | **39** |
| L6 con acabado | 353 | 85 |
| L31 con acabado | 435 | 226 |

**Equivalencia visual.** `tests/test_r1_unit_static_batching.gd` (769 comprobaciones, OpenGL) renderiza el original y el fusionado en reposo, movimiento, disparo, impacto de bala, impacto explosivo y daño. La peor diferencia es del 0,0064 % de los píxeles.

**Pruebas de caché.** Las pruebas `test_r1_unit_model_template_cache` y `test_r1_template_cache_roles` comparan ahora con `battle_ready(Models.build(...))`. Para los roles sin fusión, esa función devuelve el mismo modelo.

**Batalla real** (OpenGL, Iris Xe):

| Mapa | Antes | Después | Acumulado del día |
|---|---|---|---|
| 10x8 | 1.405 llamadas | 1.031 | desde 2.733 (−62 %) |
| 40x30 | 1.266 llamadas | 892 | desde 5.157 (−83 %) |

**Siguiente paso.** Aplicar lo mismo al antiaéreo móvil (78 piezas), al explorador (47) y a la infantería (42). Cada rol necesita su lista de piezas móviles, sacada de su rig y verificada con `discover_dynamic`.

## Fusión de variantes de color y coste real de la luz en móvil · 19-dic

**Hallazgo medido.** Con el renderizador del móvil (GL Compatibility), el sol con sombra dibuja cada objeto **dos veces** en la pasada de color: una pasada base y otra aditiva de luz. A eso se suma el mapa de sombras. Medido en la batalla 10x8:

| Sol | Llamadas de la pasada de color |
|---|---|
| Con sombra | 895 |
| Sin sombra | 453 |

Por eso, cada superficie fusionada ahorra unas tres llamadas en GPU, no una.
- `BattleWeather3D.advance` vuelve a activar la sombra en cada fotograma salvo en ahorro de batería. Por eso las pruebas anteriores de apagar la sombra no cambiaban nada.
- Quitar las sombras reduciría la calidad gráfica. Es decisión de Edwin y no se ha tocado.

**Cambio.** `StaticMeshBatcher` agrupa también las piezas cuyos materiales difieren **solo** en `albedo_color`:
- comparten un material con `vertex_color_use_as_albedo` y `vertex_color_is_srgb`, con albedo blanco;
- cada pieza lleva su color original en sus vértices, en sRGB, así que el sombreador aplica la misma conversión;
- textura, rugosidad, metal, emisión y el resto deben seguir siendo idénticos;
- las piezas que ya tenían color de vértice o lo usan como albedo no entran en esta agrupación.

**Resultado por modelo (superficies)**

| Modelo | Original | Mismo material | Ahora |
|---|---|---|---|
| Cuartel N3 | 815 | 90 | **29** |
| Ciudad T3 LOD0 | 384 | 38 | **4** |
| Ciudad LOD2 | 45 | 16 | **3** |
| Tanque de batalla | 226 | 39 | **25** |
| Tanque L31 con acabado | 435 | 226 | **175** |

Peor diferencia de píxeles: 0,0075 % (en `test_r1_static_mesh_batching` y `test_r1_unit_static_batching`).

**Prueba modificada.** En `test_civilian_city_battle_v5.gd:275`, `full_count>far_count*2` contaba nodos dibujables. Con la fusión, la ciudad completa son 4 nodos y la lejana 3, así que esa cuenta ya no mide el detalle. La intención de la comprobación (el LOD lejano es más barato) se mantiene, ahora con:
- las piezas de arte aprobadas (`actual_3d_meshes`, más del doble);
- los triángulos visibles (más del doble);
- `full_count>=far_count`;
- la vuelta a los mismos triángulos al alejar la cámara.

Ninguna comprobación se ha eliminado.

**Batalla real** (OpenGL, Iris Xe):

| Mapa | Antes | Después | Acumulado del día |
|---|---|---|---|
| 10x8 | 1.031 llamadas | **791** | desde 2.733 (−71 %) |
| 40x30 | 892 llamadas | **776** | desde 5.157 (−85 %) |

**Barrido.** Pasan 24 suites de instalaciones, caché, tanque y batalla 3D, y las dos de fusión.

## Opciones gráficas individuales · 19-dic

Lo pidió Edwin: poder desactivar las sombras y cualquier otro efecto que haga lento el juego y no sea prioritario.

**Dónde están.** Ajustes → RENDIMIENTO, debajo del perfil general «Gráficos: calidad alta / rendimiento»:

| Opción | Valores | Qué cambia |
|---|---|---|
| Sombras | activadas / desactivadas | Sin sombra desaparecen la pasada aditiva de luz y el mapa de sombras. Pasada de color medida en batalla 10x8 de calidad alta: 808 → 405 llamadas. |
| Resolución 3D | nativa / equilibrada | Equilibrada: tope de 1280x800 en lugar de los píxeles físicos del teléfono (hasta 2560x1440). Se conservan los modelos de calidad alta. |
| Suavizado de bordes | activado / desactivado | MSAA 2x del mapa 3D. |
| Lluvia y nieve animadas | activadas / desactivadas | Partículas. El tinte del suelo mojado o nevado se mantiene porque informa del clima. |

**Guardado.** En un archivo propio y versionado, `user://tarvoka_graphics_preferences_v1.cfg` (`scripts/ui/GraphicsPreferences.gd`), separado de `DisplayPreferences` (cuyo contrato de cuatro campos no cambia) y de las partidas. Los archivos inválidos vuelven a los valores por defecto.

**Comportamiento.**
- Los valores por defecto reproducen exactamente el comportamiento anterior.
- El perfil RENDIMIENTO sigue desactivándolo todo.
- Se aplican a la batalla abierta sin reconstruirla (`Battle3DMapView.apply_graphics_preferences`) y también al tablero 3D de campaña.

**Reflejos.** El renderizador de Android (GL Compatibility) no tiene SSR ni sondas de reflejo, y el entorno de batalla no usa cielo, *glow* ni SSAO. No hay reflejos en tiempo real que desactivar.

**Prueba.** `tests/test_r1_graphics_options.gd` (47 comprobaciones, OpenGL) cubre la validación del archivo, los botones reales de Ajustes, cada opción aplicada a la batalla en vivo, su conservación al reconstruir, la reactivación, que el perfil de ahorro siga prevaleciendo y que la partida no cambie.

**Barrido de regresión (27 suites con OpenGL).** 26 PASS. `test_landscape_command_results:267` falla igual en la base d70727d, así que es preexistente. Las dos referencias Android se ejecutaron con su variable `TARVOKA_*_REFERENCE`.

> **Trampa local de importación de audio.** Si `test_sfx_unified_actual_main` falla en «human phase retains one turn cue», revisa `assets/audio/v1/*.wav.import`. Unos `.import` locales antiguos con `compress/mode=2` (QOA) hacen que `AudioDirector._clip` rechace el clip, porque solo acepta PCM de 16 bits. Una importación limpia con Godot 4.3, que es lo que hace CI, genera `mode=0`. Esos archivos no están versionados.

## Congelación al mover una unidad · causa raíz · 19-dic

**Reporte.** Edwin, Galaxy S23 Ultra, APK `b798ef1`: el juego se detiene al mover una unidad.

**Medición** (`tools/qa/profile_select_move.gd -- --hq --army 20 --biome …`, OpenGL, perfil de calidad alta igual que en Android, 52 unidades):

| Caso | Confirmar movimiento antes | Tanque HQ en caché | Más 4 roles en caché |
|---|---|---|---|
| 10x8 templado | 5 063 ms | 875 ms | 217 ms |
| 10x8 costero | 6 852 ms | 893 ms | 231 ms |
| 40x30 templado | 4 054 ms | 600 ms | 217 ms |
| 40x30 costero | 3 989 ms | 605 ms | 197 ms |

**Causa.** Cada movimiento reconstruye las unidades de la escena 3D. El tanque G09 de calidad alta (L31, el que usa el teléfono) guarda en sus metadatos tablas de nodos para sus efectos:
- `tarvoka_fx_v17_smoke_refs` y `tarvoka_fx_v17_fire_refs` (TankFXV17);
- `tarvoka_v32_hit_nodes` (TankHitReactionV30).

La caché de plantillas rechazaba los modelos con referencias a nodos, así que **cada tanque se construía desde cero en cada movimiento: entre 0,8 y 2,3 s por tanque en el PC**. Los tanques de calidad normal (L6 y L8) sí estaban en caché, y por eso el problema no aparecía en las pruebas de escritorio sin `--hq`.

**Corrección** (`UnitModelTemplateCache.gd`):
- Los metadatos cuyos únicos objetos son nodos del mismo modelo se codifican como rutas relativas.
- Cada instancia los recibe apuntando a sus propios nodos, en el mismo orden de metadatos que una construcción directa.
- Cualquier otra referencia (nodos de fuera, `Callable`, `RID`…) sigue rechazando la caché.
- `battle_ready` marca como dinámicos todos los nodos referenciados, así que la fusión estática no los toca.

**Resultado.** Tanque L31: 5 ms por instancia en vez de unos 1 000 ms.

**Prueba.** `test_r1_unit_model_template_cache` (143 comprobaciones) cubre:
- el tanque L31 en las dos facciones, igual al construido desde cero;
- las 31 referencias dentro de su propia instancia;
- los impactos explosivos, el humo y el fuego posados, iguales a una construcción directa;
- que posar una instancia no toca a otra;
- que las referencias externas y los `Callable` se siguen rechazando.

**Pendiente.** En la misma medición quedan unos 0,5 s por movimiento repartidos entre roles que aún no están en caché: ingeniero (114 ms cada uno), helicóptero de ataque (118 ms), logística (30 ms) y dron de reconocimiento (27 ms). Cada uno necesita la misma auditoría de seguridad antes de añadirlo a la lista permitida.

### Tercera tanda de caché y fusión del antiaéreo · 19-dic

**Caché de roles.** Se añadieron tres roles: helicóptero de ataque, dron A01 y logística G16. Medido a los niveles que usa Android (L13 y L8): ninguno tiene scripts ni referencias externas.

**El ingeniero queda fuera de la caché y de la fusión, a propósito.** Ya tiene sus propias tuberías aprobadas (revisión de accesorios LOD8 e índice compartido) que cambian mallas buscadas por nombre y deben **liberar** las originales. Una plantilla las mantendría vivas: más memoria, no menos. Lo detectaron `test_engineer_index_battle_rebuild`, `test_engineer_index_scene_cache` y `test_engineer_lod8_accessory_review`, que fallaron en `cb95f9d` y vuelven a pasar.

**Límite de plantillas: de 64 a 128.** Con 64 se llenaba en una batalla real (unos 15 roles × 2 facciones × 1–2 niveles) y las unidades sobrantes volvían a construirse desde cero.

**Prueba de roles.** `test_r1_template_cache_roles` (849 comprobaciones) juega dos batallas reales completas, una con el perfil normal y otra con el perfil Android de calidad alta (unas 77 reconstrucciones cada una; el perfil se comprueba en **cada** reconstrucción, no al final, porque la vista 3D se cierra al terminar la batalla). Después comprueba que ninguna plantilla ha cambiado y que cada una sigue siendo igual a una construcción directa.

**Fusión de mallas del antiaéreo G13** (`BATCHED_ROLES`): sus 14 partes móviles se descubrieron con `discover_dynamic`. La única animación de batalla del G13 es `G13BattleActionsV70`, que pasa por `Models.pose_model`.

| Nivel | Superficies (todas) | Visibles |
|---|---|---|
| L13 | 195 → 138 | 138 → 78 |
| L8 | 78 → 71 | — |
| L6 | 26 → 19 | — |

Diferencia de píxeles en cinco poses: máximo 0,0197 %. `test_r1_unit_static_batching`: 989 comprobaciones.

**Resultado del movimiento.** Confirmar un movimiento baja de 600–893 ms a 197–231 ms. `Terrain.build` pasa de 4 524 ms a 134 ms.

**Fusión de mallas de la infantería** (ocho roles; no Guardia ni ingeniero). Además de las partes del rig, el juego busca por nombre piezas sin metadatos solo para leerlas. Por ejemplo, `InfantryGroundContact` lee `Bota_±1` y `V2_Suela_±1`: si se fusionaran, los pies dejarían de seguir el terreno sin dar ningún error. Por eso se protege **todo** nombre que buscan los scripts de infantería. La prueba compara la alineación de pies sobre una pendiente entre el modelo fusionado y el original.

| Rol (ejemplo) | L8 (Android) | L13 (Android) | L6 |
|---|---|---|---|
| explorador | 79 → 56 | 115 → 60 | 47 → 21 |
| antitanque | 71 → 52 | 103 → 56 | 41 → 20 |
| comando | 83 → 61 | 121 → 65 | 44 → 21 |

Diferencia de píxeles con encuadre cercano (el soldado llena la imagen como un tanque): máximo 0,0069 %. `test_r1_unit_static_batching`: 2 336 comprobaciones (incluía al ingeniero antes de excluirlo). Barrido de 85 pruebas de infantería, antiaéreo y batalla: todas pasan salvo dos fallos previos.

**Fallos previos, no causados aquí** (ya fallan en la base de integración `d70727d`):
- `test_engineer_lod8_index_review`: igualdad exacta de píxeles en `damaged_move` en la GPU local Intel Iris Xe. En CI se ejecuta aparte (`engineer-lod8-index-qa.yml`, Linux).
- `test_sfx_live_battle`: cuatro pisadas conocidas.

### Primera apertura de la batalla 3D · 19-dic

Medido con `profile_select_move --hq --army 20` (52 unidades), que ahora también desglosa la primera apertura por fases y roles.

- **Primera apertura: 6,1–6,3 s → 4,1 s.** El tanque de calidad alta pasa de 4,4 s a 2,3 s (dos facciones).
- **Causa:** casi todo era construir el modelo L31, no la caché (empaquetar y fusionar suma ~120 ms). Por pasada, primera vez / siguientes:
  - `TankSurface.apply_finish`: 870 / 331 ms.
  - `TankHero.apply`: 580 ms.
  - `TankArmorV10.finish_materials`: 570 / 94 ms.
  - `TankWearV25.apply`: 335 ms por cada facción nueva.

**Cambios**, todos con resultado idéntico bit a bit:
- `TankSurface3D.apply_finish` copia el material en superficial, no en profundo. Las tres texturas se sustituyen justo después por los mapas compartidos y nadie edita texturas en sitio, así que la copia profunda duplicaba texturas para tirarlas. Por construcción: 331 → ~150 ms.
- Rejilla de alturas por acabado: antes había 6 llamadas a `_height` por píxel.
- `TankHeroV7._smooth_grid`: los mismos valores que `_smooth_hash`, con las mismas operaciones en el mismo orden, pero con hashes de retícula y pesos calculados una vez por fila o columna. Lo usan las texturas del ejército, el microrrelieve, la rugosidad, las máscaras de esmalte V10 y el desgaste V25.

**Verificación:**
- Arnés de equivalencia sobre tanque L31 (facciones 0, 1 y 3), L13, L8 y L6: firma de **todas** las propiedades de **todos** los materiales (texturas por hash de contenido) y dos renders por variante. Cero diferencias. Antes del cambio se comprobó que el arnés es determinista.
- 94 de 94 pruebas que tocan el tanque pasan.

**Coste del ingeniero fuera de la caché.** Cada ingeniero se reconstruye en cada refresco: 117 ms por ingeniero. Con dos en el tablero, confirmar un movimiento pasa de ~217 a ~450 ms en este PC. Sigue muy lejos de los 4–7 s del inicio.
- El 70 % está en `InfantryEngineerV17.apply`. El bucle de hombros y piernas (`for side in [-1,1]`) cuesta 55 ms: regenera geometría pura (`V13._lathe`, `_forged_profile`, `_conformal_press`) que solo depende de constantes y de `hero`.
- **Siguiente paso propuesto:** memorizar esa geometría con referencias débiles (comparte mientras haya ingenieros vivos y no retiene nada al cerrar), comprobando con las pruebas del índice del ingeniero que las mallas originales se siguen liberando.

### Pausa al empezar cada animación · 19-dic (reporte de Edwin)

Edwin describe que la pantalla se congela un segundo justo al empezar cada animación (mover o atacar). Para medirlo, la nueva herramienta `tools/qa/profile_action_hitch.gd` juega órdenes reales en la vista 3D (movimientos y ataques contra un enemigo colocado en contacto) y registra todos los fotogramas de los 1–3 s siguientes. Mide con OpenGL: el modo headless no sirve aquí.

Medido con `--hq --army 20`, 52 unidades, en Intel Iris Xe.

| Momento | Antes | Ahora |
|---|---|---|
| Confirmar la orden (reconstruye la escena) | 410–540 ms | 320–380 ms |
| Primer fotograma de la escena nueva | 100–200 ms | 100–200 ms |
| Ataques: pico de 1–2 fotogramas | 200–330 ms | 200–330 ms |

- **Caché de shaders en disco (GLES3):** funciona. El primer fotograma de la batalla tarda 8,0 s con la caché vacía y 1,1 s con la caché llena. Los picos por acción no cambian con la caché, así que no son compilación.
- **Coste de dibujo:** con 52 unidades HQ se hacen ~11 800 llamadas de dibujo y ~12 500 objetos por fotograma (~40 ms por fotograma aquí). Este es el siguiente gran objetivo: LOD por distancia en calidad alta y menos piezas.

**Ingeniero: de 117 a 78 ms por ingeniero y reconstrucción, con resultado idéntico bit a bit.**
- La franja del hombro y la placa de rodilla consultaban la superficie de la armadura cientos de veces (5 consultas por muestra en la rodilla). Cada consulta copiaba la malla y transformaba otra vez todos los triángulos: `shoulder_surface_x` 50 ms y `knee_surface_z` 40 ms.
- Ahora los triángulos se transforman una vez por ajuste (`_surface_triangles`) y `_surface_x` ejecuta la misma aritmética. `shoulder_surface_x` conserva su firma porque la usa una prueba.
- **Verificación:** arnés de equivalencia sobre el ingeniero L8 (facciones 0 y 5), L13 (facciones 0 y 2) y L6, comparando hash de geometría de cada malla, materiales, transformaciones y dos renders. Cero diferencias.
- **Pruebas del ingeniero:** 13 de 15 pasan. Los dos fallos (`test_engineer_lod8_index_review` y `test_engineer_index_live_raster`) son de igualdad de raster y ya fallan en la base `d70727d` en esta GPU.

### Por qué cada fotograma de batalla va lento · auditoría de dibujo por unidad (19-dic)

Tras confirmar una orden, todos los fotogramas siguientes tardan 40–60 ms en PC, no solo el primero. Esa lentitud continua es lo que Edwin llama "se alenta".

**Medición:** batalla HQ de 52 unidades en clima templado (`--hq --army 20`), contando las piezas visibles por unidad. Antes había ~6 400 piezas visibles y todas proyectan sombra, de modo que el pase de sombras las vuelve a dibujar: ~12 800 llamadas de dibujo.

Tres vehículos sin fusión de mallas sumaban el 60 % del total:

| Vehículo | Piezas visibles por unidad |
|---|---|
| Helicóptero de ataque A01 | 795 |
| Guerra electrónica G15 (6×6) | 765 |
| Logística G16 (6×6) | 501 |

**Fusión de mallas de los tres:** entran en `BATCHED_ROLES`. Sus piezas móviles (`VEHICLE_DYNAMIC`) son todas las que mueven sus poses de batalla: idle, move, attack y hit, a través de `BattlePublicMotion3D`. Se obtuvieron con `StaticMeshBatcher.discover_dynamic` sobre L13 y L6 y las dos facciones. Fuera de sus fábricas, solo el Estudio las busca por nombre, y el Estudio no usa la caché.

| Variante | L13 | L6 |
|---|---|---|
| Helicóptero A01 | 795 → 146 | 28 → 2 |
| G15 | 765 → 160 | 361 → 138 |
| G16 | 501 → 125 | 99 → 48 |

**Verificación:** `test_r1_unit_static_batching`, con 2605 comprobaciones.
- Posando cada variante, solo cambian las piezas declaradas.
- Cada pose se renderiza como el original. La peor diferencia es del 0,18 % de píxeles (G15), por debajo del umbral del 0,2 %.

**Resultado en la misma batalla HQ:** las piezas visibles bajan de 6 371 a 3 384 (−47 %), y las del pase de sombras bajan igual.

**Lo que más pesa ahora:**
- El ingeniero, con 226 piezas. Queda fuera de la fusión porque sus pruebas de índice comparan contra mallas originales únicas.
- El tanque, con 161.
- El G13, con 138.

**Tiempos con `profile_action_hitch` en la misma batalla (Intel Iris Xe, OpenGL):**

| Medida | Antes | Ahora |
|---|---|---|
| Fotograma típico tras una orden | 40–60 ms | 24–30 ms |
| Fotogramas de más de 33 ms (de los 60 siguientes a cada orden) | 60 | 9–16 |
| Llamadas de dibujo por fotograma | ~11 800 | ~6 300 |
| Confirmar la orden (reconstrucción) | 320–380 ms | ~300 ms |

Sigue pendiente la reconstrucción completa al confirmar (actualización incremental) y el primer fotograma de la escena nueva (80–150 ms).

## R1 · Reutilización de modelos entre reconstrucciones (21-dic)

**Reparto medido** (10x8, 35 unidades visibles, HQ, Iris Xe): de ~650 ms por reconstrucción, ~440 ms eran construir unidades (dos ingenieros: ~305 ms) y ~120 ms liberar las viejas. Terreno, decorado y edificios sumaban ~12 ms.

**Cambio:** los modelos sin animar pasan a la escena nueva. Reglas y límites en `BattleUnitTransfer3D.gd` y en el relevo.

**Órdenes reales** con `profile_action_hitch --hq --army 20 --biome temperate`, dos pasadas alternas y sonidos horneados como en el APK:

| Medida | `fbf3fec4` | Ahora |
|---|---|---|
| Confirmar la orden | 474–676 ms | 111–153 ms |
| Primer fotograma después | 162–234 ms | 108–159 ms |

**Corrección de una medida anterior.** Los picos de 200–330 ms en los fotogramas 1–4 de los ataques, anotados el 19-dic, no eran del juego en el teléfono. En un checkout sin hornear, `SfxBankV1` sintetiza cada sonido en el hilo principal la primera vez que suena. El APK incluye los 67 sonidos ya horneados. Antes de medir en local hay que ejecutar `tools/bake_sfx_bank.gd` (escribe en `assets/generated/sfx_pcm_v32`, ignorado por git); con ellos, los picos desaparecen.

## R1 · Guardia unida y sombras por pieza (23-dic)

**Cambio:** la Guardia terminada (L13) entra en `BATCHED_ROLES` y en la caché de plantillas. Además, `StaticMeshBatcher` une las sombras: una sola malla de sombra por pieza rígida, en lugar de una por material.

| Mapa entero a la vista (PC, Iris Xe) | Antes | Ahora |
|---|---:|---:|
| Llamadas de dibujo, 4 contra 4 en 48 × 36 | 7.019 | 3.347 |
| Llamadas de dibujo, 3 contra 3 en 40 × 30 | 5.335 | 2.581 |
| Fotograma, 4 contra 4 | 50 ms | 35 ms |

De cerca, 16 ms por fotograma. La Guardia se ve igual: 0,016 % de píxeles distintos como máximo. Tiempos tomados con otras pruebas en marcha; falta medir en Android. Siguen sin unir las sombras de cuartel general, planta de blindados y depósito.

**Casillas de alcance sobre montañas:** copian el relieve que ya se calculó para la montaña y se guardan por casilla. Crear las guías con unas 30–50 casillas cuesta 10–19 ms la primera vez en este PC.
