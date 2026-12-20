# Conquista V2: economía de escaramuzas

La referencia es el [manual oficial de Advance Wars 2](https://www.nintendo.com/eu/media/downloads/games_8/emanuals/game_boy_advance_8/Manual_GameBoyAdvance_AdvanceWars2BlackHoleRising_EN_DE_FR_ES_IT.pdf#page=5): conquistar propiedades financia el despliegue, mientras las instalaciones de producción controlan dónde y qué puedes desplegar. TARVOKA conserva sus propios precios, reglas de captura y roles.

## Base implementada para cuatro escenarios fijos de 10 × 8

- Dos infantes, 400 créditos, una ciudad y una fábrica de infantería contigua por facción. Diez ciudades neutrales: suburbios cerca de casa, cruces y un par central. Dos armerías y dos depósitos neutrales amplían la producción al conquistarlos. Las instalaciones productivas no dan renta.
- 100 créditos por ciudad al comienzo de los turnos posteriores al inicial de cada facción; no se adelanta ni se duplica la renta al capturar. Dos órdenes y el mismo presupuesto en ambos turnos iniciales. La captura de una ciudad cubre media infantería de línea por turno.
- Máximo de 18 instalaciones solo para este perfil versionado. Las partidas del piloto previo conservan 125 por ciudad, su cadencia de apertura y el límite de 16; campaña, partidas clásicas y TV1 sin cambios. No se introducen poderes, veteranía, almacenes ni reglas de puertos nuevos.

## Evidencia y decisión (Godot 4.3)

80 aperturas de IA (cuatro mapas × niebla sí/no × ambos iniciadores × cinco configuraciones), hasta diez rondas. Saldo más precio base de unidades vivas, sin pago adelantado del turno siguiente, no equivale a probabilidad de victoria.

| Configuración | Mediana de brecha absoluta R6 | R10 | Neutrales distintas tomadas por partida |
|---|---:|---:|---:|
| Conquista anterior a 125 | 350 | 1.050 | 5,875 |
| Distritos a 100, dos órdenes cada bando | 275 | 725 | 9,75 |
| Distritos a 125 | 325 | 1.474,5 | 9,75 |
| Distritos a 80 | 265 | 1.338 | 9,75 |
| Distritos a 100, primera facción limitada a una orden | 475 | 1.801 | 10 |

La simulación de ingresos alternativos solo sustituye el recibo de renta; la configuración a 100 y su apertura usan el motor real. Ninguna partida terminó al corte. La mediana firmada en R10 a 100 todavía favorece al iniciador (+725), así que se fija como base de Conquista V2, no como certificación competitiva final. El siguiente gate es medir partidas completas, incluir estrategias distintas y verificar Android.

Ejecutar `godot --headless --path . --script tests/test_district_economy_balance.gd`; se puede añadir `-- 0` hasta `-- 3` para un solo mapa. Verificar también el flujo real con `tests/test_conquest_opening_skirmish.gd`.
