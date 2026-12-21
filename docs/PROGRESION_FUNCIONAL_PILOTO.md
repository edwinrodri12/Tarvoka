# Progresión funcional antes del cierre económico

La renta de 80 y los 400 iniciales de Conquista son una referencia de prueba, no una economía aprobada. No modificar la economía estándar mientras cambien los usos del crédito y de las fases de producción.

## Primera cadena jugable en el motor: depósito

Perfil moderno optativo; no se activa en ningún menú ni en campaña. Usa la misma autoridad que producción y captura, no un saldo o turno simulado aparte.

| Nivel | Permiso incremental que funciona | Coste de prueba |
| --- | --- | --- |
| I | Artillería remolcada y antiaéreo móvil; no se cambian sus precios ni ataques | Incluido |
| II | Artillería autopropulsada y batería antiaérea de largo alcance | 550 |
| III | Lanzacohetes múltiple | 950 |

Cada mejora ocupa la fase de producción del edificio y, si aplica, una orden de apertura. No se puede mejorar un depósito ajeno, neutral o ya usado ese turno. Cambiar de dueño reinicia a I; recapturar no devuelve el nivel anterior. Los guardados normales sin el perfil mantienen las reglas previas y la importación rechaza niveles ilegales. La guerra electrónica no gana capacidades nuevas con este corte; sus reglas y disponibilidad no se redefinen en este piloto.

## Segundo corte: cuartel de infantería

- I: el Rompedor se recluta en el cuartel por 300 (8 PV, ataque 4 intactos); fuera del perfil conserva su productor habitual. Guardia y Rastreador no se sustituyen.
- II: el Ingeniero se desbloquea y puede levantar su campamento defensivo bajo las reglas existentes. Mejorar usa la fase, a 400 créditos solo como valor de prueba.
- III no se ofrece todavía: faltan los roles y efectos verificables de los otros especialistas. No se cobra por un nivel visual.
- La prueba con un saldo inicial de 400 comprueba una disyuntiva concreta: comprar un Rompedor deja 100 o subir el cuartel deja 0 y no permite reclutar en la misma fase. No es una medición en el mapa de Conquista a renta 80 ni un nuevo cierre económico.

Referencia: [prototipo de compra y pruebas espejo](https://github.com/edwinrodri12/Tarvoka/pull/517). Se trasladó la regla a la autoridad actual de compra, no la rama antigua.

## Orden de integración

1. Cerrar permisos por tipo de instalación: cuartel, blindados, artillería, centro de drones, base aérea y puerto. No ofrecer niveles que solo sean visuales. Resolver captura, producción, ocupación y guardados antes de extenderlos a escaramuzas.
2. Cerrar **veteranía personal** y **mejoras tecnológicas** como mecanismos separados del edificio. Los ascensos no se tratan como variantes del modelo 3D. Definir cómo se ganan, qué cambian, qué conservan al guardar y cómo los ve el rival. No importar porcentajes ni costes del laboratorio sin probarlos.
3. Habilitar fichas y botones de mejora/producción con requisitos visibles, elección de IA y pruebas sobre el juego real. Conectar especialistas y campamentos con sus roles autorizados; no asignar campamentos nuevos a infantería ordinaria.
4. Hacer partidas con estrategias distintas usando las mecánicas ya activas. Medir brecha de iniciativa, ritmo de producción y coste de oportunidad de mejorar frente a reclutar. Solo entonces cerrar renta, tesorería y precios.

Referencia de costes candidatos: [laboratorio de progresión previa](https://github.com/edwinrodri12/Tarvoka/blob/fcfb1e40ba7a317ff00b2ceae7c99b383c831554/scripts/experiments/BuildingProgressionV12.gd). La tabla actual no sustituye el diseño de especialistas ni certifica balance competitivo.

### IA del piloto (21 de diciembre, Faro)
La IA usa la misma orden pagada que el jugador. Ante blindados visibles, prioriza el Rompedor en el cuartel antes de invertir en su mejora. Con dos unidades listas y los fondos para cubrir la mejora, su primer recluta y la reserva logística, el depósito puede subir a II ante amenaza aérea visible; el cuartel puede subir a II cuando el escenario habilita campamentos y falta un ingeniero. Sin contacto visible no hay inversión antiaérea. Nivel III sigue disponible por orden manual del piloto, sin estrategia de IA todavía.

Pruebas locales en Godot 4.3: `test_ai_facility_progression.gd` (ambos bandos, con/sin niebla, mejora y compra real, falta de saldo, amenaza oculta, modo normal); siete regresiones de IA, niebla, campamentos y progresión. No se habilita la opción en Conquista ni en el menú estándar. El próximo paso es ofrecer los niveles al jugador dentro de una partida optativa antes de simular una economía nueva.
