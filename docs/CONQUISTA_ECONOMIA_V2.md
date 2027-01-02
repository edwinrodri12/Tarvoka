# Conquista V2: economía de escaramuzas

La referencia es el [manual oficial de Advance Wars 2](https://www.nintendo.com/eu/media/downloads/games_8/emanuals/game_boy_advance_8/Manual_GameBoyAdvance_AdvanceWars2BlackHoleRising_EN_DE_FR_ES_IT.pdf#page=5): conquistar propiedades financia el despliegue, mientras las instalaciones de producción controlan dónde y qué puedes desplegar. TARVOKA conserva sus propios precios, reglas de captura y roles.

## Base implementada para cuatro escenarios fijos de 10 × 8

- Dos infantes, 400 créditos, una ciudad y una fábrica de infantería contigua por facción. Diez ciudades neutrales: suburbios cerca de casa, cruces y un par central. Dos armerías y dos depósitos neutrales amplían la producción al conquistarlos. Las instalaciones productivas no dan renta.
- 80 créditos por ciudad al comienzo de los turnos posteriores al inicial de cada facción; no se adelanta ni se duplica la renta al capturar. Dos órdenes y el mismo presupuesto en ambos turnos iniciales. La captura de una ciudad cubre el 40 % del precio de una infantería de línea (200) por turno. Cinco ciudades dan 400 para sostener producción sin confiar en un solo punto de renta.
- Máximo de 18 instalaciones solo para este perfil versionado. Las partidas del piloto previo conservan 125 por ciudad, su cadencia de apertura y el límite de 16; campaña, partidas clásicas y TV1 sin cambios. No se introducen poderes, veteranía, almacenes ni reglas de puertos nuevos.

## Poblaciones en todos los mapas (23-dic)

Petición de Edwin: tus edificios juntos, como una ciudad, con otras ciudades cerca para conquistar; más instalaciones que den recursos y más ciudades cuanto mayor sea el mapa. `ConquestLayout.gd` crea una ciudad propia por bando (capital, bases de producción mirando al frente y viviendas detrás, con una calle donde forma el ejército) y poblaciones neutrales compactas. Todo queda reflejado izquierda-derecha y es alcanzable por tierra. Funciona en mapas fijos, por semilla y por bioma.

La capital lleva `site["capital"] = true` y se dibuja como cuartel general. Es solo aspecto: misma renta y mismas reglas que otra ciudad. La escaramuza estándar en mapas medianos y grandes también agrupa las instalaciones de cada bando (`ConquestLayout.gather`), sin añadir poblaciones neutrales.

| Mapa | Ciudades | Infantes por bando | Créditos por bando |
|---|---:|---:|---:|
| 10 × 8 | 12 | 2 | 400 |
| 16 × 12 | 18 | 3 | 500 |
| 24 × 18 | 28 | 3 | 600 |
| 32 × 24 | 40 | 4 | 700 |
| 40 × 30 | 52 | 4 | 800 |
| 48 × 36 | 64 | 5 | 900 |

Son las cifras del duelo en mapas fijos. En «Todo al azar» también cambian el número de ciudades y qué bases aparecen.

- Bases neutrales por capturar: armería, depósito, cuartel, centro de drones y base aérea según el tamaño, y base naval solo donde los barcos sirven de algo (abajo).
- Renta de 80 por ciudad. Las bases de producción no pagan renta.
- Los cuatro escenarios fijos de 10 × 8 conservan la apertura equilibrada de abajo y sus partidas guardadas. Las demás usan el perfil `towns_v3`, con un máximo de 128 instalaciones.
- Se elige en Escaramuza → Comienzo → «Conquista». Prueba: `tests/test_conquest_towns.gd`. El equilibrio solo se ha observado en partidas IA contra IA; falta juego humano.

## Varios mandos por bando (23-dic)

Petición de Edwin: más jugadores y más IA, alianzas de cualquier tamaño y mapas a la medida de cuántos pelean. En Escaramuza se elige «Equipos y alianzas» (tu equipo de 1 a 4, rivales de 1 a 4, una o dos personas en el mismo móvil) o «Todos contra todos» (4, 6 u 8 mandos).

| Formato | Quién juega |
|---|---|
| `NvM` | tú y tus aliados IA contra M rivales IA aliados entre sí, con N y M de 1 a 4 |
| `NvM+` (`coop` es el 2 contra 2) | igual, con dos personas del mismo bando en el mismo dispositivo |
| `ffa`, `ffa6`, `ffa8` | tú contra 3, 5 o 7 IA, sin alianzas |

| Mapa | Máximo por lado | Pensado para |
|---|---:|---|
| 10 × 8 y 16 × 12 | 1 | duelo |
| 24 × 18 | 2 | duelo largo, 1 contra 2 |
| 32 × 24 | 3 | cuatro mandos |
| 40 × 30 | 4 | cinco o seis mandos |
| 48 × 36 | 4 | siete u ocho mandos |

Al elegir la modalidad se propone ese tamaño; los que no tienen sitio quedan desactivados.

- El motor sigue teniendo dos bandos. Cada **mando** (`MatchCommands.gd`) tiene su ciudad, ejército, tesorería y nación, y su propio turno. Los aliados comparten visión y no se atacan.
- El estado vive en `economy["commands"]`; unidades e instalaciones llevan `command`. Una partida normal no lleva ese campo y sigue el camino de siempre.
- Quien juega solo contra varios empieza con una ciudad mayor, cinco infantes y más créditos (`ALONE`).
- Un mando cae cuando pierde todas sus unidades: deja de tener turnos y sus edificios quedan neutrales. Un bando pierde al quedarse sin unidades o cuando han caído todos sus jugadores humanos, aunque su aliado IA siga en pie.
- La nación del aliado y de los rivales extra se elige en la misma pantalla; sin elegir, se asigna la que más contrasta. Ninguna se repite. Se guarda en `economy["commands"]["nations"]`, que es opcional.
- **Todos contra todos.** El motor conserva sus dos lados: el mando que actúa y todos los demás. `MatchCommands.look_owned` reparte los lados de nuevo para cada mando y, entre acciones, el tablero siempre queda visto por la persona (`viewer`). Así movimiento, combate, niebla e IA usan las reglas de siempre. Cada mando guarda aparte su dinero, lo que ha explorado (`memory`) y las capturas entre dos rivales (`sieges`); la IA no recibe nada de los otros. Las cuatro salidas son simétricas y con los mismos recursos. Gana el último en pie; si cae la persona, la partida termina. Prueba: `test_match_free_for_all`.
- En las partidas con varios mandos, el número de vida de cada unidad lleva el color de su nación.
- **No incluido:** todos contra todos con tres mandos (el solitario de un lado tendría ventaja), varias personas contra IA sin alianzas, ni partidas de varios mandos por red. Solo en Conquista.
- Pruebas: `test_match_commands` (91 mapas y partidas completas de IA) y `test_match_formats` (turnos encadenados, naciones y pantalla de configuración). Además, 1.800 despliegues con semillas al azar en todos los biomas, sin ningún fallo.
- Equilibrio observado solo en IA contra IA, 16 rondas. Edificios al final: 1v2 mediano, 20 contra 10 + 12; 2v2, 11 y 11 contra 10 y 12; 1v3, 24 contra 19 + 12 + 16. Ninguna partida terminó en 16 rondas. Falta juego humano.

## Todo al azar (23-dic)

Petición de Edwin: que en el generador de mapas todos los parámetros sean aleatorios y pueda tocar cualquier tipo de mapa, con opción de fijar bioma o tamaño.

- `RandomWorld.gd` crea relieve, agua (seco, río, arroyos, lagos, costa, golfo, pantano o islas), bosques, caminos, cruces y, en el bioma urbano, calles. Solo usa enteros: la misma semilla da el mismo mapa en cualquier dispositivo.
- **Carreteras de un carril (26-dic).** Desde la versión 3 del generador, los caminos que corren juntos se unen en uno y las casillas sobrantes recuperan su terreno. La versión va en la partida guardada: las anteriores conservan su mapa.
- **Carreteras enteras (2-ene).** En la versión 3, uno de cada cinco mapas tenía trozos de carretera que no llevaban a ningún sitio. Desde la versión 4 cada trozo se une a la red más cercana o vuelve a ser terreno: 0 de 4.320 mapas probados, en los seis tamaños y los nueve biomas. Tampoco quedan ya los mapas que conservaban todo el asfalto ancho (un 3 %); solo las ciudades tienen avenida central.
- Las dos mitades son iguales, en espejo o giradas 180°. Todas las ciudades de salida quedan unidas por tierra.
- «Mapa al azar» sortea semilla, tamaño (entre los que admiten la modalidad), bioma y clima, y también cuántas poblaciones hay y qué producen. «Fijar» conserva tamaño, bioma o clima; se marca solo al elegir uno a mano.
- Es el escenario 6 (`WORLD_SCENARIO_ID`). Se guarda con `map_geography_version` 2, la semilla y el bioma, y tiene código de mapa. Los mapas por semilla y por bioma de antes no cambian. El editor de comunidad conserva sus tres tamaños.
- Prueba: `test_random_world` (108 mapas, todos los formatos en todos los tamaños donde caben, guardados y sorteos). Además, 162 mapas revisados aparte sin ningún despliegue fallido.
- IA contra IA en este PC, 12 turnos por mando: peor acción 286 ms y peor turno 1,7 s (3 contra 3 y 4 contra 4). Ninguna partida terminó en esos 12 turnos. En 3D, con el 4 contra 4 en 48 × 36: 16 ms por fotograma de cerca y 35 ms con el mapa entero a la vista (50 antes de unir las sombras). Falta medir en Android y juego humano.

## Partida completa por defecto (23-dic)

Petición de Edwin: siempre el juego completo con todas las unidades, poder quitar edificios, clima cambiante y bases navales solo donde tengan sentido.

- **Ejército.** Desaparecen los estilos (CLÁSICA, MODERNA…) y el selector de ejército. «Comienzo» ofrece dos salidas, las dos con las 32 clases: con ejército y todas las bases, o Conquista. El motor conserva los ejércitos antiguos para guardados, campaña y pruebas.
- **Por defecto:** mapa «Todo al azar», ejército completo, niebla, todos los edificios y clima cambiante. Si la partida actual es moderna, la pantalla conserva sus opciones.
- **Edificios.** Cinco casillas: plantas de blindados, depósitos, centros de drones, bases aéreas y bases navales. Sin marcar, no aparecen en el mapa (`without`), y nadie empieza con unidades que dependan de ellas. En Conquista, el pueblo que perdería su base conserva una ciudad. Ciudades y fábricas están siempre.
- **Bases navales.** `ConquestLayout.seas` solo cuenta el agua que mide al menos un 5 % del mapa (mínimo 18 casillas), abarca un tercio del ancho, llega a los dos lados y tiene al menos la mitad de sus casillas en zonas de 2 × 2 o más. En un mapa girado con dos mares hay una base por bando en cada uno. Se aplica a Conquista y a los mapas «Todo al azar» y por bioma; los fijos y el catálogo por semilla conservan las suyas en la salida con ejército. En 150 mapas por bioma aparecen en 96 de Archipiélagos, 78 de Delta costero y 9 de Desierto. La pantalla avisa de si habrá o no.
- **Clima.** `Weather.random_cycle` guarda sus propios dados en la partida (`weather_cycle` con `next` y `roll`), así que un guardado continúa igual. Cambia cada 4 a 10 turnos, respeta el bioma (nunca nieva en el desierto) y el pronóstico sigue siendo público. Las partidas anteriores mantienen su secuencia fija. La opción de no cambiar se recuerda mientras la app siga abierta.
- Prueba: `test_complete_match_setup`. Falta validar en Android y jugar partidas largas sin algunos edificios.

## Evidencia y decisión (Godot 4.3)

80 aperturas de IA (cuatro mapas × niebla sí/no × ambos iniciadores × cinco configuraciones), hasta diez rondas. Saldo más precio base de unidades vivas, sin pago adelantado del turno siguiente, no equivale a probabilidad de victoria.

| Configuración | Mediana de brecha absoluta R6 | R10 | Neutrales distintas tomadas por partida |
|---|---:|---:|---:|
| Conquista anterior a 125 | 350 | 1.050 | 5,875 |
| Distritos a 100, dos órdenes cada bando | 275 | 725 | 9,75 |
| Distritos a 125 | 325 | 1.474,5 | 9,75 |
| Distritos a 80 | 265 | 1.338 | 9,75 |
| Distritos a 100, primera facción limitada a una orden | 475 | 1.801 | 10 |

La primera comparación de ingresos alternativos sustituía solo la renta depositada. El piloto a 90 parecía repartir victorias con ese método. No basta: la IA también lee el ingreso anunciado para reservar dinero, así que variamos la tarifa en el motor y repetimos 80 partidas. Se probaron cuatro mapas, niebla sí/no y ambos iniciadores por tarifa, hasta 20 rondas.

| Renta real | Ganó quien abrió | Ganó quien respondió | Sin ganador al corte | Mediana firmada de diferencia final |
|---|---:|---:|---:|---:|
| **80** | **4** | **5** | **7** | **−818** |
| 90 | 4 | 8 | 4 | −3.895 |
| 100 | 0 | 8 | 8 | −1.696 |
| 110 | 0 | 6 | 10 | −5.042 |
| 125 | 4 | 4 | 8 | +2.745 |

La renta de 80 se eligió como base del piloto: menor ventaja residual medida en recursos, con cuatro y cinco victorias entre los resultados resueltos. La renta de 125 empató en victorias pero amplió la diferencia económica típica (8.328 absolutos, frente a 5.853 a 80). No certifica balance competitivo. El siguiente gate es comparar estrategias distintas y verificar Android.

Repetir el perfil real de producción: `godot --headless --path . --script tests/test_district_economy_balance.gd -- all 20 district80`. Los otros perfiles de ese script son aproximaciones que cambian el depósito, no el pronóstico de ingresos que usa la IA; no usar sus resultados como sustituto de la tabla real. Verificar la interfaz con `tests/test_conquest_opening_skirmish.gd`.
