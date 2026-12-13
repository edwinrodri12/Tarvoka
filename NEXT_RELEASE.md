# TARVOKA — Próxima entrega agrupada para Android
**Estado:** preparación interna · **Fecha:** 2026-11-10 · No es una APK publicada al usuario.
**Política acordada:** no ofrecer ni descargar APK por cada PR; compilar mediante CI para asegurar que el proyecto sigue exportando correctamente. Entregar un APK agrupado cuando se necesite una validación real del conjunto o el usuario lo solicite.

## Cambios incluidos desde el gameplay anterior
- PR #45–#47: interfaz horizontal adaptable, resultado VICTORIA/DERROTA y aviso de error de autoguardado.
- PR #48–#51: recuperación desde respaldo validado, confirmación de movimiento/ataque, resumen enemigo y prueba real de victoria/derrota.
- PR #53: IA con prioridad de eliminaciones y persecución que rodea terrenos impasables.
- PR #54: tres campos originales (abierto, bosque y puentes) con aspectos/costos de movimiento distintos, selector antes de Nueva partida.
- PR #55: caché de información táctica; evita repetición de cálculo de rutas con pantalla inactiva.
- PR #56: siluetas aliadas circulares y enemigas cuadradas, HP numérico y bajas/supervivientes.
- PR #57: bloqueo de guardados malformados y victorias incoherentes.
- PR #58–#59: 12 batallas simuladas IA×IA, modo Entrenamiento vs Simétrico, elección de fuerza inicial transparente.
- PR #52: integrado en main, comprueba biblioteca nativa ARM64 y registra huella pública de certificado en pipeline. La firma de depuración sigue siendo efímera.

## Verificaciones automáticas
Cada PR integrado tuvo su Godot 4.3 headless SUCCESS y Android debug APK export SUCCESS. TESTS.md contiene IDs y alcance. Las 12 simulaciones terminan sin deadlocks; Entrenamiento azul 6–0, Simétrico 3–3. Esto no demuestra funcionamiento del nuevo conjunto en hardware Android, ni balance competitivo general.

## Pruebas imprescindibles al entregar una APK consolidada
1. Instalar en móvil Android ARM64; la firma debug CI puede variar entre compilaciones y obligar a desinstalar (se perderían archivos user://).
2. Confirmar diseño horizontal, legibilidad de casillas, diferencias de terreno, cuadros de selección y HP/unidades por forma.
3. Elegir Bosque o Puentes y confirmar Nueva partida; observar agua bloqueada, costos de terreno y que las unidades no crucen zonas impasables.
4. Seleccionar una unidad, tocar destino una vez (solo previsualiza), tocar segunda vez o Confirmar orden (ejecuta), probar Cancelar selección sin gastar acción.
5. Probar Entrenamiento y Simétrico. En Simétrico, ambos bandos inician HP10/ATQ5; en entrenamiento X/Y HP8/ATQ4.
6. Terminar turno, verificar movimientos/ataques IA, informe del turno, estados de victoria/derrota y bloqueo de acciones posteriores.
7. Guardar manualmente y autoguardar, cerrar completamente aplicación, volver a abrir y comprobar posiciones/vidas/facción/terreno. **No declarar PASS antes del ensayo físico.**
8. Rotar dispositivo, revisar barras laterales/scroll y que los botones conserven áreas táctiles cómodas.
9. Registrar rendimiento percibido, congelamientos, temperatura y errores al cargar.
10. No describir la nueva firma como estable mientras las claves sigan siendo efímeras.

## Condiciones de salida
- PR y GitHub CI de la fuente consolidada en verde.
- Comprobación de certificado APK y arquitectura por pipeline; no confundir export exitosa con instalación real.
- Ninguna nueva fuente de pagos, anuncios o cuenta obligatoria.
- Reportar bugs de gameplay con commit/run y evidencia; corregirlos antes de declarar P0 cerrado.

## Cambios nuevos 2026-11-10 — niebla y reconocimiento
- PR #61–#65 integrados en main: visión por facción y exploración persistente, observación restringida de IA, modo Niebla y reconocimiento opcional, exploradores S/Z con visión5 frente a soldados3, casillas desconocidas oscuras y conocidas pero fuera de visión atenuadas, filtros de unidades ocultas para interfaz, ayudas y motor; IA tampoco conoce obstáculos de casillas no exploradas.
- La versión inicial usa distancia Manhattan; no simula sombras visuales de montañas/bosques ni posiciones enemigas recordadas.
- CI 42915400561/554, 42916085450/399, 42916908716/658, 42917319561/443, 42917859860/845 SUCCESS. 12 partidas fog automáticas sin bloqueos ni trampas observadas.
**Agregar al plan de pruebas físicas agrupadas:** iniciar niebla con ambos modos de fuerza; comprobar scouts S/Z (HP6/ATQ2/MOV4/visión5), limitar destinos a celdas visibles; confirmar que enemigo fuera de visión no se dibuja ni aparece en previews; acercarse y descubrir enemigo; retirarse y ver terreno atenuado sin enemigo visible; guardar, cerrar completamente y reanudar manteniendo casillas exploradas y modo elegido; alternar a partida clásica confirmada y comprobar que no queda niebla. Registrar capturas de comportamiento y FPS/legibilidad real. No afirmar visibilidad física verificada hasta recibir evidencia de teléfono. Sin APK por cada PR.

## Siguientes validaciones tras PR #66–#67
La nueva versión agrupada también incorpora montañas que ocultan casillas detrás de ellas y niebla totalmente opaca para terreno nunca explorado. Probar en mapa con montañas: esconder un enemigo detrás, comprobar que no aparece en el mapa ni en ataque/previa, trasladar explorador por otro lado y confirmar que aparece al estar a la vista; comprobar que la montaña en sí es visible. Revisar esquinas diagonales y terreno forestal (bosques no bloquean visión todavía). Godot 42918936432/42919298522 SUCCESS, Android 42918936216/42919298370 SUCCESS. No hay validación real de pantalla ni firma debug persistente todavía.

## 2026-11-10 — Aceptación agrupada adicional #68–#71
- Visión diagonal bloqueada coherentemente en ambos sentidos por montañas (#68); probar con exploradores en flancos opuestos.
- Avistamientos históricos no atacables con símbolo `?`, por bando, y eliminación al comprobar terreno vacío (#69); probar en pantalla pequeña sin confundir el símbolo con unidad enemiga real.
- IA se retira con vida críticamente baja solo hacia otros aliados bajo amenaza letal visible (#70); verificar que no huya indefinidamente ni bloquee el turno.
- IA investiga última posición observada sin conocer ubicación actual oculta (#71); probar con enemigo moviéndose tras perder visión.
- Test CI de 12 batallas detectó y corrigió un bloqueo de la primera versión de retirada (42935578821 FAIL, versión corregida Godot 42936080460 PASS). Códigos y compilaciones Android finales de los cuatro PR aprobados (ver TESTS.md).
- El usuario prefiere acumular mejoras antes de recibir APK; todavía **NO ENTREGADA NI VALIDADA EN TELÉFONO** esta ronda.

## 2026-11-10 — Novedad acumulada: victoria por relés (#72–#76)
El siguiente paquete de prueba incluye **Controlar relés y acumular señal** opcional en Nueva partida; predeterminado Eliminación clásica. Dos nodos situados en (4,2)/(5,5), marcar capturas al finalizar turno propio, +1 señal por relé propiedad por turno de esa facción, meta 5 puntos y victoria alternativa con enemigos supervivientes. UI incorpora marcadores, barra/etiqueta de puntos y reporte de capturas; la IA se dirige a relés según terreno conocido y visibilidad legal; sin revelar dueño de nodo fuera de visión.
**Validación Android solicitada para próximo paquete agrupado:** comprobar que elegir modo sin confirmar NO reinicie; jugar ambas condiciones de victoria; capturar/reconquistar relés; contrastar y leer iconos en mapa pequeño/con niebla; verificar señal Azul/Rojo, mensajes de fin de turno y pérdida, no recibir turno después de perder por puntuación, guardar manual/autosave, cerrar y reabrir y regresar a eliminación clásica sin objetivos residuales. Probar en mapa Puentes y Bosque. No se ha probado en Android físico en esta ronda; compilaciones CI aprobadas, IDs en TESTS.md. No enviar APK tras cada pequeño ajuste.

## 2026-11-11 — Interfaz y resultado de batalla consolidados (#81)
- Integrado en `main` por squash `f2db0ba6`: nuevo resumen táctico del ejército azul (unidades, unidades sin actuar y HP), visibilidad de contactos enemigos ajustada al estado de niebla; no revela enemigos ocultos.
- Los movimientos y ataques pendientes muestran resumen específico antes de confirmar, con costo de desplazamiento o daño previsto derivado de reglas autorizadas. Confirmar/Cancelar preceden a Terminar turno y a la leyenda en dispositivos pequeños.
- La pantalla de final de batalla conserva VICTORIA/DERROTA, distingue fondo verde/rojo y amplía pérdidas/supervivientes, HP restante de ambos ejércitos y puntaje de relés cuando aplique.
- CI verde sobre rama final de #81: Godot headless `42986650505`; Android debug export `42986650474`. **Prueba Android física: NO EJECUTADA.** No hay APK independiente entregada por este PR.
- Para la próxima APK agrupada, comprobar: botones en pantalla vertical y horizontal, vista previa sin consumo de acción hasta confirmar, daño coherente, resumen actualizado al mover/atacar, no revelar enemigos fuera de visión con niebla, reportes finales por eliminación y relés (incluyendo aliados y enemigos supervivientes), colores correctos de VICTORIA/DERROTA, cierre/recuperación y ausencia de acciones después del final. Un export CI correcto no equivale a instalación probada.

## 2026-11-11 — Mejora acumulada #83–#86
- IA puede priorizar **defensa puntual de relés propios vacíos** si un rival visible dispone de ruta legal de captura; conserva ataques letales y no usa unidades enemigas invisibles. Nuevo código #83, Godot/Android PASS.
- Panel de unidad amplía información del rol, costo real de terreno y cobertura de unidad; nunca promete bonus defensivo inexistente. Evita mostrar estadísticas de unidades enemigas ocultas (#84, CI PASS).
- Al preparar movimiento o ataque, Terminar turno queda deshabilitado hasta confirmar/cancelar; incluso llamada directa al handler no descarta órdenes (#85, CI PASS).
- Pipeline con capacidad opcional de firma de debug estable en `workflow_dispatch` en `main` tras configuración privada de tres secretos; PR sigue usando firma efímera (#86, CI fallback PASS). Ver `ANDROID_SIGNING.md`. No marcar firma persistente como activa.
- **QA próximo paquete Android:** verificar en móvil defensa IA sin estancarse ni revelar niebla, panel rol/terreno en landscape y portrait, acciones pendientes y terminos, guardado tras salida, resultados completos, rendimiento y contraste. Probar dos APK con firma estable solo cuando secretos estén configurados, **no desinstalar la APK con partidas sin estrategia de respaldo**.

## 2026-11-11 — Regla de turno corregida #92
La próxima APK agrupada incluirá **mover y atacar en el mismo turno** (sin movimientos ni ataques repetidos), alcances separados (soldados actuales ataque 1–1), selección persistente tras movimiento cuando existe enemigo visible atacable y capacidad equivalente de la IA. Para probar en móvil: seleccionar A, mover hasta quedar adyacente a X, confirmar movimiento, comprobar resaltado rojo y botón Confirmar ataque, atacar sin terminar turno, revisar HP; intentar segundo movimiento y segundo ataque; revisar variante niebla donde el enemigo aparece al mover; guardar tras mover y recuperar sin perder posibilidad de atacar. En modo clásico el resto del combate, los relés y guardados v1 siguen compatibles según CI. #92 Godot `43100988560` / Android `43100988685` SUCCESS; **QA Android físico pendiente**. Nuevo balance IA×IA cambió respecto al juego previo: no comparar cifras históricas sin aclarar la diferencia de reglas.

## 2026-11-11 — Próxima entrega acumulada también incluye #94–#95
- El resumen AZUL desglosa cuántas unidades **pueden mover** y cuántas **pueden atacar**, incluso después de un desplazamiento.
- La IA buscará un avance legal para rematar a un adversario **ya visible** en ese turno. Respeta mapa conocido, niebla y un solo movimiento por unidad. Si los bandos pierden contacto después de descubrir todo el mapa, continuará inspeccionando terreno conocido fuera de su campo visual para evitar estancamiento.
- Godot 4.3 final #94 `43109528938` PASS, Android `43109528977` PASS; #95 `43108759652`/`43108759673` PASS. **Sin APK individual**.
- QA físico: comprobar que los contadores cambian tras mover, atacar y al comenzar nuevo turno; la IA puede mover+rematar sin ventajas secretas; niebla oculta enemigos y al perderlos la IA patrulla; comprobar batalla/guardado después de cerrar y reabrir, pantalla vertical/horizontal, FPS y continuidad de partidas. La firma debug persistente requiere configuración privada, NO verificada.

## 2026-11-11 — Infraestructura táctica adicional #97
La IA contempla posiciones de tiro dentro de un **alcance mínimo/máximo propio** y calcula retiradas fuera de amenazas observadas de mayor distancia. No modifica todavía el conjunto de soldados de prueba (alcance 1–1) ni introduce artillería. Godot `43110595866` PASS, Android `43110595813` PASS; pruebas físicas y firma persistente siguen pendientes. La futura introducción de roles a distancia exigirá contramedidas, IA equilibrada y prueba de claridad visual/táctil.

## 2026-11-11 — Nueva fase incluida en próxima APK agrupada (#99–#101)
- **Nueva partida → Formación de unidades → Experimental** para jugar con 5 clases distintas por bando. Predeterminado sigue siendo **Clásico**. La selección solo se aplica tras confirmación de nueva partida.
- Guardia (equilibrado), Rastreador (visión 5, movilidad 4, +3 contra Lanzador), Baluarte (HP12/DEF2), Rompedor (+4 contra Baluarte) y Lanzador (ataque solo a distancia exacta de 2 casillas). El panel de unidad explica los roles/bonificaciones; el tablero marca su distintivo sin depender solo del color.
- Todas las clases funcionan con mover+atacar en un turno, niebla opcional, relés o eliminación y guardado JSON v1. **Entrenamiento** reduce HP/ataque del enemigo, **Simétrico** los iguala.
- **QA físico solicitado:** seleccionar experimental, probar contramedidas con previsualización, el Lanzador no puede disparar adyacente, conservar ataque después de mover, comprobar IA rival, fog, ambas condiciones de victoria, guardado manual y recuperación tras cerrar app; cambiar a clásico. Probar legibilidad en horizontal/vertical, lentitud y temperatura.
- **No prometer equilibrio:** 12 IA×IA completadas, ganó primer jugador en las 12; tarea de balance prioritaria. No confundir Godot/Android CI PASS con QA en el teléfono. Firma persistente requiere configuración externa segura.

## 2026-11-11 — En la próxima APK agrupada: economía urbana
Nuevo modo optativo desde **Nueva partida → Formación Experimental → Economía: Ciudades conquistables y talleres**. Cuatro ciudades (1 inicial por bando, 2 neutrales), dos fábricas propias, 300 créditos iniciales cada lado, +100 créditos por ciudad propia **al comienzo del siguiente turno propio**. Para capturar: llevar Guardia o Rastreador a ciudad o fábrica y **terminar turno** allí. La propiedad persiste. Para producir: tocar un **taller F propio desocupado**, elegir uno de los cinco roles en el menú y pulsar **Producir unidad**. Una sola compra por taller por turno; nueva tropa espera al turno siguiente. Costos: Guardia 200, Rastreador 150, Baluarte 350, Rompedor 300, Lanzador 400.
El rival también compra y captura respetando recursos y visibilidad legales. En el mapa los marcadores C/F se colorean por dueño conocido; tocar ciudad muestra su información y los avisos describen capturas e ingresos. El modo clásico, guardado manual y autoguardado anterior se conservan. Ambos objetivos de batalla (eliminación/relés) siguen optativos y pueden coexistir con la economía.
**QA Android para el usuario (NO EJECUTADO):** confirmar selección y no sobrescritura antes de aceptar; comprobar dinero 300 y primera compra; tratar de producir desde fábrica ocupada/ajena o sin dinero; capturar ciudad con Guardia/Rastreador y observar +100 adicional al próximo turno propio; no capturar con artillería; observar IA comprando/reforzando y capturas; activar niebla y comprobar que tocar oscuridad no revele instalaciones; guardar manualmente, cerrar/reabrir y confirmar edificios, tesorería y unidades; probar portrait/landscape y rendimiento. No reinstalar sobre una APK firmada con otra clave sin copia de seguridad de partidas.
**Señal de balance:** 6/6 simulaciones económicas ganadas por primer jugador; economía **experimental**, cifras no representativas de personas, pendiente corrección de iniciativa sin trampas.

## 2026-11-11 — Motor aéreo/naval preparado, contenido pendiente
La próxima APK agrupada **conserva las cinco clases terrestres** y la economía de ciudades/talleres. Internamente ya distingue objetivos terrestres/aéreos/navales (#111), movilidad aérea y marítima y capas de colisión (#112), rutas de IA por tipo (#113) y glifos/selección de unidades amigas superpuestas para posteriores pruebas (#115). **No se anuncian nuevas aeronaves/navíos seleccionables todavía**.
En futura primera demo de drones y AA, verificar en Android que un soldado no pueda disparar a un dron, que la antiaérea pueda, que dron sobre vado/tanque tenga selector usable, que el mar no sea transitable por tierra y que un navío no atraviese puentes. Validar guardar/cerrar/reabrir y los dos modos con niebla; examinar tamaño y legibilidad de los glifos en vertical/horizontal.
Pendiente UI si arma multimisión debe **escoger entre dos enemigos superpuestos atacables**, antiaéreo/sonar, bases específicas y materiales finales. No confundir el pase de Godot CI y Android export con QA humano en teléfono.

## 2026-12-07 — Puerta de aceptación Android agrupada: HUD, propiedad de órdenes y niebla

**Alcance vigente:** la decisión de producto [horizontal exclusivamente](LANDSCAPE_ONLY_UI.md) sustituye las instrucciones históricas de diseñar o probar menús en portrait de los apartados anteriores. Girar el dispositivo debe mantener el modo horizontal; no se exige una UI vertical. Las cifras de resolución de Godot son dimensiones lógicas, no dp físicos. No se requiere al usuario instalar APK intermedias.

Evidencia automatizada integrada:
- [#1433](https://github.com/edwinrodri12/Tarvoka/pull/1433) `2885f25f`: ocho recibos GL exactos, job `146369358794`.
- [#1434](https://github.com/edwinrodri12/Tarvoka/pull/1434) `1cf894d5`: 4/4 CI; P0-07 job `146380699030`, P0-08 job `146380700008`, diez asignaciones de geometría y controles de 44 px, sin fugas CanvasItem/ObjectDB.
- [#1437](https://github.com/edwinrodri12/Tarvoka/pull/1437) `58b49ef2`: 4/4 CI; job `146381624028`, diez cambios reales de tamaño del contenedor y retorno a 560×280, sin aviso de anclajes; APK CI `47744037987`.
- [#1439](https://github.com/edwinrodri12/Tarvoka/pull/1439) `cf5eb038`: 9/9 CI, GL job `146383752161`, 76 proyecciones entre HUD 2D/3D. Conserva autoridad, estado y privacidad; sólo advertencias VSync del driver de software.
- [#1395](https://github.com/edwinrodri12/Tarvoka/pull/1395) `58efe42a` y [#1415](https://github.com/edwinrodri12/Tarvoka/pull/1415) `08f5d9b5`: revisión terminal y radar con frontera compartida, jobs `146310995791` y `146347961168`.

### Matriz mínima de aceptación física (TODAS pendientes)

| Caso | Procedimiento en una única entrega agrupada | Criterio / evidencia |
| --- | --- | --- |
| A01 orientación y área útil | Teléfono panorámico con recorte si disponible; segundo tamaño/tablet si disponible. Girar y volver; abrir Inicio, combate, menú y resultados. | Sigue horizontal; texto y botones accesibles, sin recorte por barras/notch. Capturas del área útil y modelo/OS. |
| A02 toque y previsión | Con una unidad propia, seleccionar, preparar movimiento/ataque, cancelar y repetir; intentar terminar turno durante la previsión. Repetir en 2D y 3D. | Cancelación no consume movimiento, acción, créditos o munición; confirmación produce exactamente una acción; fin de turno bloqueado. Vídeo corto y estado antes/después. |
| A03 objetivos superpuestos | Usar unidad capaz de atacar superficie y aire en la misma celda; elegir otro objetivo, cancelar, luego repetir y confirmar el ID elegido. | Selección no causa daño, confirmación sólo afecta al objetivo elegido y conserva cámara. Registrar HP antes/después. |
| A04 navegación y carga | Alternar 2D/3D, menú y objetivos; guardar y recuperar en una partida activa. Verificar orden pendiente antes de cambiar de vista y recuperación tras cancelarla. | Sin acciones involuntarias ni selección obsoleta. Guardado conserva turno, posiciones, HP, recursos y niebla. No desinstalar para ejecutar este caso. |
| A05 privacidad y terminal | Jugar con niebla, observar antes y después de eliminación y victoria por relés; repetir con ganador contrario en hotseat. | En activo no aparecen enemigos ocultos; tras fin, revisión clara, sin órdenes activas, y regreso/nueva partida accesibles. Captura antes/después; restaurar partida activa y comprobar que vuelve niebla. |
| A06 rendimiento | Medir en mapa pequeño y grande representativo con 2D/3D; alternar cámara/zoom y turnos IA, registrar condiciones y duración. | Registrar FPS/frame time si se dispone de medición, memoria, pausas, temperatura y batería sin extrapolar desde Mesa CI. No fijar objetivos nuevos sin referencia aprobada. |
| A07 actualización | Sólo con certificado persistente verificado en dos exportaciones de main; conservar respaldo y comparar SHA-256 públicas antes de instalar. | Actualización sin desinstalar ni perder manual/autosave. Si firma no coincide, detener y dejar pendiente; no destruir partidas. |

Registro por caso: commit completo, run y huella APK, dispositivo/Android/dimensiones reales, resultado PASS/FAIL/BLOCKED, pasos, evidencia y defecto vinculado. Un caso no ejecutado nunca cuenta como aprobado. Los casos A01–A04 respaldan #79 y A05 respalda #80; mantener ambos abiertos hasta evidencia física. No declarar firma persistente, rendimiento Android o lanzamiento comercial basándose en CI. [#1441](https://github.com/edwinrodri12/Tarvoka/pull/1441) integrado después de este corte, `2bcbd0f6` (9/9 CI; GL `146394287594` PASS 20 casos de órdenes caducadas más 76 previos y P0-08 `146394288468` PASS anclajes sin aviso). A02 incluye explícitamente cancelar una previsión que dejó de ser válida. [#1443](https://github.com/edwinrodri12/Tarvoka/pull/1443) integrado `da8d241c` (24/24 CI; GL `146395695585` PASS cuatro tickets exactos, ambos bandos, regreso seguro a 2D; APK `47748499571`, cuatro biomas `47748499607`, G11 `146395696026`). A04 conserva orden de la vista de origen y vuelve a 2D para resolverla cuando corresponda. Los escenarios de sustitución de tickets y órdenes artificialmente invalidadas son regresiones automatizadas; no exigir a QA física inyectar estados internos. [#1447](https://github.com/edwinrodri12/Tarvoka/pull/1447) integrado `132fba2b` tras 35/35 CI del head `477f7f34`: V16 `146412262351` 12 recibos GL exactos, rules `146412261111` 127/127 etapas (compra, suministro y caché), ocho blobs cotejados. El head anterior falló una prueba con clave manual obsoleta, corregida y recertificada. A02/A04 incluyen bloqueos de campaña/IA y recuperación de controles. [#1453](https://github.com/edwinrodri12/Tarvoka/pull/1453) integrado `8db489b9` tras 25/25 CI del head `eb903439`, 14 blobs exactos cotejados. Rules `146437691217` PASS 127/127 etapas: orden pendiente conserva identidad, cancelación explícita y transición legal; APK `146437691159` PASS 19/19 etapas, 22 fixtures, 12 PNG exactos/seis densidades, manifiesto fijo landscape, ARM64/versión/huellas y firma efímera. A02 exige resolver orden antes de terminar turno; A04 incluye confirmar producción en fábrica original. Icono interno provisional aprobado para debug, no arte adaptativo comercial. Advertencia de lectura original WebP permanece en comprobador de #1453; [#1466](https://github.com/edwinrodri12/Tarvoka/pull/1466) integrado `3b1ec2a3` tras 25/25 CI del head `cd5921dd`, 12 blobs exactos. UI `146446365771` PASS 73 recibos sin avisos, GL `146446365089` PASS 12 recibos (sólo VSync driver), rules `146446365728` PASS 127/127, APK `146446365292` PASS 19/19 y 12 PNG exactos sin warning WebP; firma efímera. A04 incluye menú abierto durante cambios de contexto y conservación de previsiones autorizadas; A02 comprueba que una orden inválida sólo permite cancelación. [#1475](https://github.com/edwinrodri12/Tarvoka/pull/1475) candidato `310ffbde` añade identidad de botones/selector/fichas, confirmación de salida de partida, caducidad de comparación y preservación de scroll; no contabilizar integrado hasta CI. La exportación real aprobada no sustituye QA física ni dos exportaciones con certificado persistente.

## 2026-12-11 — Aceptación adicional de persistencia y reanudación

**Alcance:** suplemento de la matriz A01–A07 de 7 dic, no una entrega de
APK ni aprobación en teléfono. Se mantiene landscape exclusivo. En
emulador se certificó migración #1650 entre revisiones exactas; los ensayos
de resume gráfico intermitente de Faro siguen abiertos, consultar
[ANDROID_SIGNING.md](ANDROID_SIGNING.md). No extrapolar los resultados de
Mesa ni de emulador a un dispositivo físico.

| Caso | Evidencia automática integrada | Criterio para entrega agrupada |
| --- | --- | --- |
| A08 guardado y retorno | #1644 (18/18), #1652 (4/4), main rules 48919645809 job 150455329326 | Guardar manual, continuar, salir y volver; verificar turno, unidades, clima, recursos, niebla y estado recuperado. |
| A09 reemplazo deliberado | #1650 8/8, 11 casos de permisos reales y matriz 40; #1652 dos bloqueos reales | Confirmar Nueva partida, avanzar, reabrir; comprobar que se recupera la nueva batalla. Guardado manual anterior disponible por su ranura, no como recuperación automática de una campaña abandonada. |
| A10 aviso de persistencia | #1656 9/9, [GL V16 job 150458266360](https://github.com/edwinrodri12/Tarvoka/actions/runs/48920508522/job/150458266360) | Si aparece un fallo real de guardado, verificar aviso legible en compacto y 3D, sin impedir acciones; guardar por la ruta manual y comprobar reintento. Si no ocurre, registrar no ejercitado, no simular fallo en datos reales. |
| A11 actualización y reanudación | [Migración #1650](https://github.com/edwinrodri12/Tarvoka/actions/runs/48917986835/job/150449726794), cuatro archivos prelaunch intactos y rechazos seguros | Dos paquetes con identidad compatible verificada, actualización sin desinstalar; volver de fondo varias veces y reabrir en frío, comprobar imagen, controles y partidas. |

Todos los casos físicos siguen pendientes. No corromper archivos reales ni
alterar permisos del teléfono para provocar fallos. Los fixtures
adversariales de #1650/#1652 se ejecutan en perfiles temporales de CI; se
validan seis rechazos y cinco resets válidos, no la resistencia ante un
corte de alimentación. No ofrecer una APK intermedia para completar este
registro. Registrar SHA completo, firma/huella, dispositivo, resultado
y evidencia en la entrega agrupada.

