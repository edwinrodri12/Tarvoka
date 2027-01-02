# Auditoría comercial de TARVOKA — 2 de enero de 2027

Qué falta para poder vender el juego. Parte de la rama `claude/f1-f2-fog-mobility`.

- **Estado** es una estimación propia: compara lo hecho con lo que pide una versión de venta. No es una medición.
- **Comprobado** quiere decir en ordenador (Godot 4.3, OpenGL) o en la integración continua. Nada de los últimos lotes se ha probado en un teléfono.

## Resumen por área

| Área | Estado | Qué falta |
| --- | --- | --- |
| Reglas de combate | 95 % | Rondas de prueba con personas |
| IA y dificultad | 94 % | Probar los niveles con personas y medir el turno del rival en el S23 |
| Economía, evolución y poderes | 92 % | Confirmar el equilibrio jugando |
| Historia (50 capítulos) | 95 % | Cada misión empieza con una escena animada sobre su mapa y el prólogo pasa sobre vistas del juego. Falta la aprobación del nuevo final y una partida completa de una persona. Las misiones 25, 27, 28 y 44 tienen solución comprobada, pero el jugador automático no las gana solo |
| Escaramuza y mapas | 95 % | Prueba en teléfono de los tamaños grandes |
| Editor de mapas 3D | 93 % | Prueba táctil en teléfono. Los mapas ya se comparten con un código, también por chat o correo |
| Multijugador por Wi-Fi | 80 % | Prueba con dos o más teléfonos |
| Juego por internet | 10 % | Servidor, cuentas, coste y privacidad; necesita decisión |
| Unidades, edificios y biomas | 95 % | Revisión visual final en el S23 |
| Interfaz y accesibilidad | 93 % | Lector de pantalla. La bandera ya avisa de las unidades en peligro a pantalla completa. Los tres tamaños de texto ya funcionan en todas las pantallas |
| Idiomas | 95 % | Español e inglés: 4.027 textos y una prueba que avisa si falta alguno. Conviene que lo repase un lector nativo |
| Música y efectos | 90 % | Música nueva de Codex incorporada (Pulso táctico, 43 pistas). Falta que Edwin la escuche y la apruebe, y confirmar los derechos de las tomas generadas con Sound |
| Rendimiento y memoria | 91 % | Medir en el S23, también batería y calor: el juego dibuja ahora 60 cuadros por segundo como máximo en pantallas de 120 Hz, y 30 mientras se piensa; tamaño del APK (133 MB). En ordenador no hay pausas al mover, disparar ni ver una unidad por primera vez, y la memoria no crece tras 30 rondas y 16 aperturas |
| Guardado | 97 % | Probar en teléfonos reales la copia de uno a otro. Ya hay una ranura automática, cinco a mano y copia del progreso |
| Originalidad y derechos | 70 % | Ver «Derechos» |
| Google Play | 55 % | Ver «Google Play» |

El juego se puede jugar de principio a fin. Lo que lo separa de la venta son sobre todo cuatro cosas: probarlo en teléfonos, completar lo que pide Google Play, cerrar los derechos y decidir el juego por internet.

Media de las doce áreas del juego: 92 %. Con idiomas, derechos y Google Play: 88 %. El juego por internet no entra en ninguna de las dos.

## Cuánto falta

Horas de trabajo del asistente, calculadas por los bloques de esta rama (de 1 a 3 horas cada uno). No incluyen lo que depende de otras personas.

| Trabajo | Horas |
| --- | --- |
| Revisión minuciosa en el ordenador | Hecha |
| Repetir la prueba de Android 16 con cada versión definitiva | 1–2 |
| Corregir lo que salga en el S23 | 4–8 |
| Imágenes de la ficha y últimos datos | 1–2 |
| **Total** | **6–12** |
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
| 10 Ventaja del que empieza | ◐ | En duelo: 3 órdenes al empezar y 300 créditos a quien responde; 50 % en 90 duelos. En 2 contra 2, quien empieza obtiene el 51 % en 64 partidas. En 3 contra 3 y 4 contra 4, 51 % y 50 % en 60 partidas de cada uno. Todos contra todos con cuatro: entre 24 % y 25 % de la riqueza por puesto en 40 partidas. Con 6 y 8 mandos las bases forman ahora un anillo: de 14,8 a 18,3 % y de 11 a 14,3 % por puesto. Fuera de Conquista, con relés en 10 × 8, quien empieza ganaba el 73 %; quien responde parte ahora con algo de señal y queda entre el 43 % y el 63 % según nivel y meta. Conquista con relés, sin corregir: el resultado cambia mucho con ajustes mínimos y hace falta verlo con personas |
| 11 Bola de nieve | ◐ | Quien se adelanta no tiene la partida ganada: en 107 duelos acabados entre ordenadores, quien iba delante en la ronda 12 ganó 71 de 100 y en la 16, 75 de 97. Con más de 10 puntos de ventaja en la ronda 20 ganó 30 de 31: para entonces suele estar decidida. Falta verlo con personas |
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
| 27 Historia superficial | ✔ | 50 capítulos con decisiones. Cada misión se presenta con una escena animada sobre su propio mapa |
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
| Android 16 (API 36) para juegos nuevos | Compilado con la versión actual y Godot 4.3, sin cambiar de motor ([compilación](https://github.com/edwinrodri12/Tarvoka/actions/runs/53272725048)). En un emulador de Android 16 se abre, responde al toque y dibuja una batalla, también al salir y volver ([ejecución](https://github.com/edwinrodri12/Tarvoka/actions/runs/53345072372)). Falta probarlo en un teléfono |
| Salir del juego y volver | Corregida la pantalla negra que aparecía a veces: ninguna en 471 regresos en emulador, frente a 6 en 222 antes. Falta verlo en un teléfono |
| Páginas de memoria de 16 KB | Bibliotecas recompiladas e incluidas en esa misma compilación. Falta probarlas en un equipo con páginas de 16 KB |
| Formato AAB firmado con clave propia | El AAB ya se genera, con una clave de usar y tirar. Falta la clave definitiva, que debe crear y guardar Edwin |
| Versión | Sigue en 0.1.0, código 1 |
| Política de privacidad, seguridad de los datos y edad | Borradores en [FICHA_TIENDA_43.md](FICHA_TIENDA_43.md). El juego no recoge datos, pero pide el permiso de internet para el Wi-Fi |
| Prueba cerrada | Las cuentas personales nuevas necesitan 12 probadores durante 14 días |
| Ficha | Textos en español e inglés en [FICHA_TIENDA_43.md](FICHA_TIENDA_43.md). Hay borradores del icono, de la cabecera y de siete capturas por idioma |

No ha hecho falta cambiar de motor. El APK normal que se entrega para probar sigue siendo el de siempre; el de Android 16 se instala aparte, al lado.

## Decisiones que necesita Edwin

1. Probar en el S23 el APK de Android 16. Si va bien, será la base de la versión de la tienda.
2. Si alguien que hable inglés de nacimiento repasa la traducción.
3. Juego por internet: salir solo con Wi-Fi o contratar servidor. Recomiendo salir con Wi-Fi.
4. Derechos de los retratos, emblemas y nombre.
5. Escuchar y aprobar las 43 pistas nuevas; la aprobación de las dos anteriores no vale para estas.
6. Teléfonos antiguos con OpenGL ES 3.0: la batalla sale en negro en el emulador, pero ahí tampoco se ve un proyecto vacío de Godot, así que no lo causa el juego. Hace falta un teléfono antiguo para saber si funciona. Otra salida es exigir ES 3.1.
7. PR 1867: unido a la rama de integración el 2-ene. Falta decidir cuándo pasa a `main`.
8. Anuncios: cada 2 o cada 3 misiones (ahora 3), si también salen en Wi-Fi (ahora no) y con qué cuenta. Ver [VENTA_43.md](VENTA_43.md).
9. Aprobar el final del capítulo 50 y elegir qué es Nudo Ocho: «El relevo», «La reserva» o «La copia» (`CAMPAIGN_STORY_50.md`, 5.1).
10. Si la letra GRANDE debe venir puesta en los teléfonos.
11. Nombre del autor o estudio, y si el repositorio sigue siendo público.

## Orden de trabajo recomendado

1. Prueba en el S23: pausas al mover, batería, memoria, tamaños grandes y Wi-Fi entre dos teléfonos.
2. Corregir lo que aparezca y repetir la medición.
3. Pasar a la versión de Android 16.
4. Política de privacidad y prueba cerrada.