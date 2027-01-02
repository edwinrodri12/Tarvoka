# Auditoría comercial de TARVOKA — 26 de diciembre de 2026

Qué falta para poder vender el juego. Parte de la rama `claude/f1-f2-fog-mobility`.

- **Estado** es una estimación propia: compara lo hecho con lo que pide una versión de venta. No es una medición.
- **Comprobado** quiere decir en ordenador (Godot 4.3, OpenGL) o en la integración continua. Nada de los últimos lotes se ha probado en un teléfono.

## Resumen por área

| Área | Estado | Qué falta |
| --- | --- | --- |
| Reglas de combate | 95 % | Rondas de prueba con personas |
| IA y dificultad | 94 % | Probar los niveles con personas y medir el turno del rival en el S23 |
| Economía, evolución y poderes | 92 % | Confirmar el equilibrio jugando |
| Historia (50 capítulos) | 91 % | Aprobación del nuevo final, escenas animadas y partida completa de una persona. Las misiones 25, 27, 28 y 44 tienen solución comprobada, pero el jugador automático no las gana solo |
| Escaramuza y mapas | 95 % | Prueba en teléfono de los tamaños grandes |
| Editor de mapas 3D | 93 % | Prueba táctil en teléfono. Los mapas ya se comparten con un código, también por chat o correo |
| Multijugador por Wi-Fi | 80 % | Prueba con dos o más teléfonos |
| Juego por internet | 10 % | Servidor, cuentas, coste y privacidad; necesita decisión |
| Unidades, edificios y biomas | 95 % | Revisión visual final en el S23 |
| Interfaz y accesibilidad | 93 % | Lector de pantalla. La bandera ya avisa de las unidades en peligro a pantalla completa. Los tres tamaños de texto ya funcionan en todas las pantallas |
| Idiomas | 5 % | Solo hay español; los textos no están preparados para traducirse |
| Música y efectos | 90 % | Música nueva de Codex incorporada (Pulso táctico, 43 pistas). Falta que Edwin la escuche y la apruebe, y confirmar los derechos de las tomas generadas con Sound |
| Rendimiento y memoria | 90 % | Medir en el S23; tamaño del APK (156 MB). En ordenador no hay pausas al mover, disparar ni ver una unidad por primera vez, y la memoria no crece tras 30 rondas y 16 aperturas |
| Guardado | 97 % | Probar en teléfonos reales la copia de uno a otro. Ya hay una ranura automática, cinco a mano y copia del progreso |
| Originalidad y derechos | 70 % | Ver «Derechos» |
| Google Play | 25 % | Ver «Google Play» |

El juego se puede jugar de principio a fin. Lo que lo separa de la venta son sobre todo cuatro cosas: probarlo en teléfonos, cumplir los requisitos de Google Play, cerrar los derechos y decidir idiomas e internet.

Media de las doce áreas del juego: 92 %. Con idiomas, derechos y Google Play: 80 %. El juego por internet no entra en ninguna de las dos.

## Cuánto falta

Horas de trabajo del asistente, calculadas por los bloques de esta rama (de 1 a 3 horas cada uno). No incluyen lo que depende de otras personas.

| Trabajo | Horas |
| --- | --- |
| Terminar la revisión minuciosa | 3–5 |
| Android 16, 16 KB y AAB sobre la versión actual | 4–8 |
| Corregir lo que salga en el S23 | 4–8 |
| Ficha de la tienda y política de privacidad | 2–3 |
| **Total** | **13–24** |
| Aparte, si se decide: inglés (más de 2.200 líneas) | 8–14 |
| Aparte: escenas animadas de la historia | 6–10 |
| Aparte: anuncios reales, con la cuenta de Edwin | 3–5 |

Google Play añade tiempo que no se puede acortar: una cuenta personal nueva necesita 12 probadores durante 14 días seguidos antes de pedir la publicación ([norma](https://support.google.com/googleplay/android-developer/answer/14151465)).

## Críticas a la saga Advance Wars

Lista AW-01 a AW-30 de `GAME_DESIGN.md`. ✔ resuelta y con prueba automática; ◐ parcial; ✖ pendiente.

| Crítica | | Situación |
| --- | --- | --- |
| 01 IA que solo persigue | ✔ | Captura, defiende, se retira, reabastece y transporta. En 40 × 30 y 48 × 36 también busca el contacto y conquista: Veterano gana 11 de 16 duelos a Soldado y va por delante en los otros 5 |
| 02 IA tramposa con niebla | ✔ | Decide con lo que ve su bando |
| 03 Dificultad por ventajas | ✔ | Cuatro niveles. En escaramuza solo cambia cómo decide el rival. En la historia cambian las rondas y su ataque, y la misión lo dice antes de empezar. Medido en [DIFICULTAD_43.md](DIFICULTAD_43.md) |
| 04 Perder una misión larga | ✔ | Autoguardado, puntos de control y deshacer el último movimiento |
| 05 Una sola solución | ◐ | Varias rutas en la mayoría de capítulos; falta verlo con personas |
| 06 Combates eternos | ✔ | Duración opcional de 15, 25 o 40 rondas, decidida por puntos |
| 07 Unidades inútiles | ✔ | Tres infanterías retiradas; tabla de fuerte y débil al comprar |
| 08 Una estrategia domina | ◐ | La IA ya guarda para tanques. Falta medir con personas |
| 09 Comandantes rotos | ◐ | Los ocho entre 45 % y 56 % de puntos en 448 partidas entre ordenadores. Falta medir con personas |
| 10 Ventaja del que empieza | ✔ | En duelo: 3 órdenes al empezar y 300 créditos a quien responde; 50 % en 90 duelos. Por equipos (24 puntos en juego) empezar no da ventaja: 9 de 24 puntos. Todos contra todos: entre 22 % y 26 % por puesto en 18 partidas |
| 11 Bola de nieve | ◐ | Los poderes y la captura por turnos la frenan; sin medir aparte |
| 12 Puntuación explotable | ✔ | Las misiones no se puntúan: se ganan o no |
| 13 Tutorial restrictivo | ✔ | Academia de ocho lecciones en 3D, optativa |
| 14 Misiones repetitivas | ✔ | Rescate, escolta, defensa, sabotaje, evacuación… en 50 mapas propios |
| 15 Refuerzos sorpresa | ✔ | Ninguna misión hace aparecer enemigos a mitad de la batalla. Los que tardan en moverse están en el mapa desde el principio y se avisan |
| 16 Una misión bloquea todo | ✔ | Tras dos derrotas se puede seguir y volver después |
| 17 Órdenes por error | ✔ | Vista previa, segundo toque, cancelar y deshacer |
| 18 Datos escondidos | ✔ | Alcances, daño previsto, respuesta y ficha de cada unidad |
| 19 Turnos lentos | ◐ | Turno rápido o detallado. La IA piensa en segundo plano: la pantalla ya no se congela en el turno rival. Falta medir en el teléfono |
| 20 Poco legible | ✔ | Siluetas distintas, vida con número, niebla en lugar de negro |
| 21 Música repetitiva | ◐ | 43 pistas y cuatro controles; falta aprobarlas |
| 22 Accesibilidad | ◐ | Tamaño de texto y forma distinta para el rival; sin lector de pantalla |
| 23 Multijugador | ◐ | Wi-Fi hasta 8 puestos; sin internet |
| 24 Editor limitado | ✔ | Editor 3D, simetría, reglas y código para compartir |
| 25 Modos eliminados | ✔ | Se abren las partidas antiguas |
| 26 Demasiado a la vez | ✔ | Las unidades entran poco a poco en la historia |
| 27 Historia superficial | ◐ | 50 capítulos con decisiones; presentación aún sencilla |
| 28 Exigir conexión | ✔ | Todo funciona sin internet |
| 29 Valor dudoso | ✔ | Sin compras dentro del juego |
| 30 Copia | ◐ | Ver «Derechos» |

## Derechos

Comprobado en el repositorio:

- Ningún texto del jugador usa marcas ni nombres reales de armas. Advance Wars solo aparece en documentos internos.
- Los modelos, los efectos y la música salen de código y partituras del proyecto. No se han encontrado recursos ni fuentes ajenos sin declarar.
- Los créditos incluyen las licencias del motor.

Falta, y no lo puedo resolver yo:

- Confirmar el origen y los derechos de los ocho retratos y de los emblemas (`assets/factions/ART_SOURCES.md`).
- Una búsqueda de marca de «TARVOKA». Una búsqueda en la web solo encontró este repositorio, pero eso no equivale a un registro de marcas.
- El nombre del autor o estudio para los créditos.
- El repositorio es público y no tiene licencia: cualquiera puede ver el código y los recursos.

Esta revisión no es asesoría legal. Antes de vender conviene que la vea un profesional.

## Google Play

| Requisito | Situación |
| --- | --- |
| Android 16 (API 36) para juegos nuevos | El APK actual no lo cumple. Hay un laboratorio con Godot 4.3 en `qa/audit-converged-3d-api36-build-20261215` |
| Páginas de memoria de 16 KB | El APK actual no lo cumple. Hay bibliotecas de laboratorio recompiladas (`tools/prepare_godot43_16k.py`) |
| Formato AAB firmado con clave propia | Laboratorio hecho; falta la clave definitiva, que debe crear y guardar Edwin |
| Versión | Sigue en 0.1.0, código 1 |
| Política de privacidad, seguridad de los datos y edad | Sin hacer. El juego no recoge datos, pero pide el permiso de internet para el Wi-Fi |
| Prueba cerrada | Las cuentas personales nuevas necesitan 12 probadores durante 14 días |
| Ficha | Faltan capturas, imagen de cabecera y textos |

Los laboratorios indican que podría no hacer falta cambiar de motor. Hay que unirlos con la versión actual y volver a probarla.

## Decisiones que necesita Edwin

1. Requisitos de Google Play: terminar los laboratorios de Godot 4.3 o probar un Godot más nuevo en una copia aparte. Recomiendo lo primero: no cambia el motor.
2. Traducir al inglés antes o después de salir.
3. Juego por internet: salir solo con Wi-Fi o contratar servidor. Recomiendo salir con Wi-Fi.
4. Derechos de los retratos, emblemas y nombre.
5. Escuchar y aprobar las 43 pistas nuevas; la aprobación de las dos anteriores no vale para estas.
6. Teléfonos antiguos con OpenGL ES 3.0: la batalla sale en negro en el emulador. Puede ser un límite propio de ese emulador; hace falta un teléfono antiguo para saberlo. Otra salida es exigir ES 3.1.
7. Unir el PR 1867.
8. Anuncios: cada 2 o cada 3 misiones (ahora 3), si también salen en Wi-Fi (ahora no) y con qué cuenta. Ver [VENTA_43.md](VENTA_43.md).
9. Aprobar el final del capítulo 50 y elegir qué es Nudo Ocho: «El relevo», «La reserva» o «La copia» (`CAMPAIGN_STORY_50.md`, 5.1).
10. Si la letra GRANDE debe venir puesta en los teléfonos.
11. Nombre del autor o estudio, y si el repositorio sigue siendo público.

## Orden de trabajo recomendado

1. Prueba en el S23: pausas al mover, batería, memoria, tamaños grandes y Wi-Fi entre dos teléfonos.
2. Corregir lo que aparezca y repetir la medición.
3. Android 16 y 16 KB sobre la versión actual.
4. Textos preparados para traducir, si se decide.
5. Escenas de la historia.
6. Ficha, política de privacidad y prueba cerrada.