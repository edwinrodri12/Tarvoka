# Dificultad — Recluta, Soldado, Veterano y Estratega

Medido en ordenador el 24 y 25 de diciembre de 2026, siempre con jugadores simulados. Falta probarlo con personas y en un teléfono.

Hay una sola preferencia para todo el juego (`Difficulty.gd`). Se elige en la escaramuza, en la sala Wi-Fi, en el mapa de la historia y dentro de cada misión. El nivel de una partida se guarda con ella y se ve en los objetivos, en los resultados y en la lista de partidas. Las partidas anteriores se abren como Soldado, que es el nivel de siempre.

## Escaramuza, mapas propios y Wi-Fi

Solo cambia cómo decide el rival. No recibe dinero, unidades ni visión de más. Los aliados del jugador juegan siempre igual.

| Nivel | Qué hace el rival |
| --- | --- |
| Recluta | Dispara a lo primero que ve, gasta sin plan y no retira a sus heridos |
| Soldado | Remata, retira a sus heridos y ahorra para los blindados. Decide exactamente igual que antes de haber niveles |
| Veterano | Refuerza sin parar y elige unidades y blancos según el ejército que ve |
| Estratega | Gasta todo, mejora ciudades, abre talleres, suma los disparos de varias unidades y no expone las caras |

### Duelos entre niveles

El ordenador juega los dos bandos y cada mapa se juega dos veces, cambiando de lado. La puntuación es del nivel superior. Una partida sin decidir vale 0,75 si su ejército vale al menos un 15 % más que el otro, 0,25 en el caso contrario y 0,5 si están igualados.

| Partida | Partidas | Veterano contra Soldado | Estratega contra Veterano |
| --- | --- | --- | --- |
| Conquista 16 × 12 | 56 | 81 % | 79 % |
| Ejército completo 16 × 12, mundos al azar | 40 | 100 % | 78 % |
| Mundos con mar 24 × 18 | 20 | 99 % | 89 % |
| Conquista 16 × 12 con niebla | 48 | 85 % | 79 % |
| 2 contra 2, 24 × 18 | 16 | 97 % | 75 % (las 16 sin decidir en 20 rondas, siempre por delante) |

Soldado contra Recluta: 95 % en 112 partidas.

- **Lo que marcó la diferencia fue gastar el dinero.** Un herido pega igual que uno sano y el dinero guardado no combate.
- **Probado y descartado:** dar más valor a los edificios enemigos (50 %), preferir unidades caras (40 %) y guardar siempre 800 créditos (36 %).
- **Velocidad:** entre 29 y 39 ms por orden en un 4 contra 4 avanzado, según el nivel. La orden más lenta en 24 × 18 tardó 0,65 s; la calcula otro hilo.

## Historia

En una misión el rival sigue un plan propio, así que decidir mejor cambia poco. Aquí el nivel cambia dos cosas, y la misión las dice antes de empezar.

| Nivel | Rondas | Ataque del rival |
| --- | --- | --- |
| Recluta | 4 más | 2 puntos menos |
| Soldado | Las previstas | El normal |
| Veterano | 80 %, y al menos 2 más que la ruta más corta conocida | 1 punto más |
| Estratega | 60 %, y al menos 1 más que la ruta más corta conocida | 2 puntos más, y remata a quien pueda |

Excepciones:

- **C08, C09, C12 y C16** piden resistir: conservan sus rondas en todos los niveles y en Recluta el rival pega solo 1 punto menos. Con 2 menos, C12 y C16 se ganaban sin hacer nada.
- **C20** se queda en 1 punto más. Con 2 no apareció ninguna victoria en unos 184 000 intentos.
- **C02, C03, C05 y C47**: nadie dispara al jugador, solo cambian las rondas.

**Todas las misiones se pueden ganar en los cuatro niveles.** `test_campaign_levels` juega una ruta ganadora de cada una dentro de sus rondas, la guarda y la repite.

### Cuánto cambia

| Jugador simulado | Recluta | Soldado | Veterano | Estratega |
| --- | --- | --- | --- | --- |
| Mira una ronda por delante y se adapta (704 partidas por nivel) | 65 % | 53 % | 44 % | 34 % |
| Sigue un plan ganador y se equivoca en el 12 % de las órdenes (3 440 por nivel) | 38,8 % | 37,4 % | 35,9 % | 35,4 % |

Criterio fijado antes de medir: cada escalón debe quitar al menos 5 puntos al primer jugador y ninguno puede subir los del segundo. Se cumple, con partidas distintas de las usadas para elegir los valores.

**La primera versión no servía.** Cambiaba solo las rondas y poco más: 38,6 / 37,6 / 36,2 / 36,1 % con el segundo jugador. Se rehízo por eso. También se probó recortar las rondas a la mitad o dar blindaje al rival en Estratega: apenas cambiaban nada.

Los porcentajes sirven para comparar niveles. No dicen cuánto ganará una persona. Por capítulos la muestra es pequeña (16 partidas) y hay diferencias grandes: C25, C27, C28 y C44 no los ganó nunca el primer jugador, y C19 casi siempre.

Esa tabla es anterior a la edición nueva de C11, C18 y C41, que se ganaban en el primer turno. Victorias del primer jugador en 24 partidas por nivel, antes y después del cambio:

| Misión | Recluta | Soldado | Veterano | Estratega | Ronda media en Soldado |
| --- | --- | --- | --- | --- | --- |
| C11 | 19 → 6 | 20 → 1 | 20 → 0 | 20 → 0 | 2,0 → 5,0 |
| C18 | 16 → 15 | 6 → 4 | 5 → 2 | 4 → 0 | 1,8 → 4,5 |
| C41 | 19 → 14 | 19 → 11 | 17 → 10 | 17 → 9 | 2,2 → 4,1 |

C11 parece más dura de lo que es. Ese jugador apenas usa el lanzador y manda al explorador solo; varias partidas se perdieron con la ambulancia a una casilla del pueblo. Con uno más atento (140 órdenes pensadas en vez de 40 y 2 % de despistes en vez de 6 %) y 24 partidas por nivel, comparada con las misiones vecinas:

| Misión | Recluta | Soldado | Veterano | Estratega |
| --- | --- | --- | --- | --- |
| C09 | 17 | 14 | 12 | 10 |
| C10 | 20 | 4 | 4 | 4 |
| C11 | 20 | 6 | 1 | 0 |
| C18 | 18 | 18 | 19 | 1 |

En Soldado queda a la altura de C10, la anterior. Además se puede ganar por la vía corta, inutilizando el puente, con su consecuencia en C12.

## Para cambiar los niveles

- Escaramuza: `AIStrategist.gd` (`VETERAN`, `STRATEGIST`) y `BasicAI.gd`. Pruebas: `test_computer_levels`, `test_shared_tables`.
- Historia: `CampaignLevel.gd`. Rutas ganadoras en `tests/campaign_level_routes.gd`. Pruebas: `test_campaign_levels`, `test_campaign_level_picker`.
- Soldado no se toca: las partidas y misiones guardadas dependen de que decida igual.
- Ninguna lista `const` en esos archivos: la IA los lee desde otro hilo.