# Conquista V2: economía de escaramuzas

La referencia es el [manual oficial de Advance Wars 2](https://www.nintendo.com/eu/media/downloads/games_8/emanuals/game_boy_advance_8/Manual_GameBoyAdvance_AdvanceWars2BlackHoleRising_EN_DE_FR_ES_IT.pdf#page=5): conquistar propiedades financia el despliegue, mientras las instalaciones de producción controlan dónde y qué puedes desplegar. TARVOKA conserva sus propios precios, reglas de captura y roles.

## Base implementada para cuatro escenarios fijos de 10 × 8

- Dos infantes, 400 créditos, una ciudad y una fábrica de infantería contigua por facción. Diez ciudades neutrales: suburbios cerca de casa, cruces y un par central. Dos armerías y dos depósitos neutrales amplían la producción al conquistarlos. Las instalaciones productivas no dan renta.
- 80 créditos por ciudad al comienzo de los turnos posteriores al inicial de cada facción; no se adelanta ni se duplica la renta al capturar. Dos órdenes y el mismo presupuesto en ambos turnos iniciales. La captura de una ciudad cubre el 40 % del precio de una infantería de línea (200) por turno. Cinco ciudades dan 400 para sostener producción sin confiar en un solo punto de renta.
- Máximo de 18 instalaciones solo para este perfil versionado. Las partidas del piloto previo conservan 125 por ciudad, su cadencia de apertura y el límite de 16; campaña, partidas clásicas y TV1 sin cambios. No se introducen poderes, veteranía, almacenes ni reglas de puertos nuevos.

## Poblaciones en todos los mapas (23-dic)

Petición de Edwin: edificios repartidos como en Advance Wars, más instalaciones que den recursos y más ciudades cuanto mayor sea el mapa. `ConquestLayout.gd` agrupa ciudades y bases neutrales en poblaciones por todo el campo, reflejadas izquierda-derecha y todas alcanzables por tierra. Funciona en mapas fijos, por semilla y por bioma.

| Mapa | Ciudades | Infantes por bando | Créditos por bando |
|---|---:|---:|---:|
| 10 × 8 | 12 | 2 | 400 |
| 24 × 18 | 28 | 3 | 600 |
| 40 × 30 | 52 | 4 | 800 |

- Bases neutrales por capturar: armería, depósito, cuartel, centro de drones y base aérea según el tamaño, y astillero donde haya costa suficiente.
- Renta de 80 por ciudad. Las bases de producción no pagan renta.
- Los cuatro escenarios fijos de 10 × 8 conservan la apertura equilibrada de abajo y sus partidas guardadas. Las demás usan el perfil `towns_v3`, con un máximo de 96 instalaciones.
- Se elige en Escaramuza → CONQUISTA. Prueba: `tests/test_conquest_towns.gd`. El equilibrio solo se ha observado en partidas IA contra IA; falta juego humano.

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
