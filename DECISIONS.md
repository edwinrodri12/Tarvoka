# Decisions
- Godot 4 + modular GDScript; offline-first Android strategy.
- Board 10x8; terrain-dependent movement, impassable cells.
- Keep TARVOKA independent and original; commercial name pending trademark clearance.
- Test engine rules headlessly in GitHub Actions with official Godot 4.3 Linux binary; no Android builds or deployment in CI yet.
- Avoid merging pending overlapping movement PRs before comparing their diffs and tests.

- Treat successful CI on a draft PR as evidence for that exact head commit only; never infer other PRs or Android work passed. Keep PR #5 draft until integration review.

- Combat calculations are deterministic, bounded by remaining HP, with minimum 1 damage for positive attacks; invalid dead-unit attacks are rejected. This is an initial ruleset, not final balancing.

- Turn state is a pure data transformation; faction owns actions, dead units cannot act, and victory requires exactly one surviving faction.

- Initial attack integration permits only orthogonally adjacent enemy units and consumes the attacker's action; damage is deterministic. Ranged attacks and counterattacks are future work.

- Reject battle actions when unit identifiers are duplicated, empty or missing to avoid targeting an ambiguous combatant.
- Reject attacks with either combatant outside the 10x8 battlefield, even when adjacent.

2026-11-09: Moving consumes the unit's single action for its turn in the initial playable prototype. No move-and-attack in one turn until explicitly redesigned. Living units cannot share cells.

- Reject the entire movement query if any terrain cell has an unknown or non-string type, or if the origin is impassable; avoid silently interpreting corrupted maps.

2026-11-09: BattleSession is a pure RefCounted rules coordinator for two factions (0/1), independent of scene nodes and offline-capable. Each unit has one action per turn; movement consumes that action. No post-victory actions.

2026-11-09: Use lightweight Control._draw() board and _gui_input() for initial Android touch prototype, no art assets or external dependencies. Each successful move/attack consumes the unit action according to BattleSession. Defer animations and gestures until core behavior is verified.

- UI selection is restricted to living, active-faction units with unused actions; tapping an already selected unit cancels selection. Keep rule enforcement in BattleSession as the source of truth.

2026-11-09: Disable Godot's touch-to-mouse emulation for TARVOKA because TouchBoard.gd handles InputEventScreenTouch and InputEventMouseButton independently; processing both can turn one physical tap into two board actions. Preserve direct mouse input for desktop debugging.

2026-11-09: Show a victory message immediately after a decisive attack; preserve immutable BattleSession as the winner authority and block further turn changes.

2026-11-09: Preserve Rules.reachable typed Array[Vector2i] contract. Regression tests must supply explicitly typed empty blocked-cell arrays rather than untyped [] literals. Keep this fix isolated and do not merge stacked PRs without green CI.

2026-11-09: Invalid first_faction on BattleSession.start normalizes to faction 0 rather than creating a permanently inactive match. Keep faction 0/1 invariant for offline two-player prototype; add headless regression.

2026-11-09: Initial offline AI is deterministic, pure, one legal action per call, prioritizes adjacent attacks, then legal moves toward nearest living enemy; caller remains responsible for ending AI turns. No randomness, network or scene dependencies. Avoid conflating a tested planner with a playable AI opponent until connected to UI.

2026-11-09: Faction 0 is the human player by default, faction 1 runs bounded deterministic BasicAI when human ends turn. ai_enabled=false preserves two-human local testing. Stop AI on victory; no further end-turn after a win.

2026-11-09: Optimize deterministic AI planning by computing Rules.reachable once per acting unit, then validating only the selected candidate with Session.move. Preserve authoritative legality and deterministic row-major tie-breaking.

- Save format v1: JSON with explicit [x,y] positions, fixed 10x8 terrain and strict validation. Decode rejects malformed/version-incompatible payloads; filesystem save/load deferred.

2026-11-09: Store saves in user://tarvoka_battle_v1.json, limit 256 KiB, reject non-user paths and invalid codec states; use temporary write and rollback of previous file on rename failure. No encryption or cloud dependency.

2026-11-09: Expose offline save/load via explicit UI buttons; delegate serialization and filesystem validation to SaveStore, clear stale selection after restore, preserve live state when loading fails.

2026-11-10: Explicitly annotate the bounded AI action count as `int` after casting units to `Array` to satisfy Godot 4.3 static inference. Keep original unit-count action cap and gameplay semantics unchanged.

2026-11-10: CI runs each Godot headless test with GNU timeout (TERM at 90s, KILL 5s later), preserving nonzero exit status to expose hangs rather than waiting for the 10-minute job deadline.

2026-11-10: In AI-enabled games, human board taps are accepted only on faction 0 turns; manual two-player mode retains faction 1 input. This also protects restored AI-turn saves.

2026-11-10: Preserve manual two-player selection of faction 1 while denying all board taps during computer-controlled turns; test both sides of this mode boundary.

2026-11-10: A loaded save on computer faction 1 automatically executes the bounded offline AI turn, rather than leaving the input lock permanent. Terminal victory states remain untouched. Pending CI.

2026-11-10: Restored completed games display their victor; no AI continuation on terminal state.

2026-11-10: Treat terminal saved games symmetrically for both factions; never resume AI or accept player actions after a winner is recorded.

2026-11-10: AI step orchestration must be a no-op unless computer mode is enabled, faction 2 owns the turn, and battle has no winner.

2026-11-10: Treat touchscreen gestures as taps only on release within an 18-pixel movement tolerance; do not interpret swipes as tactical actions. Keep mouse click handling for desktop debugging.

2026-11-10: Touch gestures belong to the first active finger until that same index releases. Ignore other finger press/release events to prevent unintended tactical actions; maintain existing 18px movement threshold.

2026-11-10: Once a touch exceeds the tactical tap threshold, do not restore tap eligibility by moving back to the origin.

2026-11-10: Keep touch-board hit testing half-open at board boundaries: taps on or beyond the right/bottom edge and before the left/top edge must not mutate battle state.

2026-11-10: After all 10 Godot headless suites passed, squash-merge consolidated PR #37 to main as 04c22883. Keep historical PRs for traceability until redundancy is checked; no destructive branch deletion. Prioritize post-merge CI, desktop smoke test, Android export configuration and device validation over new features.

2026-11-10: Ship first ARM64-only debug APK from official Godot 4.3 export templates via GitHub Actions, ephemeral per-run signing key, no secrets committed. For test builds, app updates across differently signed runs might require uninstall/reinstall (local save data could be lost). Reuse a stable signing identity securely before recurring field tests/release. Do not commercialize without trademark clearance.

2026-11-10 Android input policy: keep input_devices/pointing/emulate_mouse_from_touch=true so native Godot Buttons receive taps; discard only emulated mouse events (device=InputEvent.DEVICE_ID_EMULATION) in TouchBoard, while preserving native ScreenTouch gesture handling and genuine desktop mouse. PR #39 merged. CI-generated debug signing keys are ephemeral until a stable secure debug signing strategy is established; do not confuse with release signing.

## 2026-11-10 — Decisión de producto y principios de originalidad
Aprobado por el usuario: incorporar un análisis integral de críticas históricas de Advance Wars para mejorar TARVOKA, **sin replicar sus activos, personajes, mapas, UI, narrativa, nombres, música o mecánicas distintivas**. Se adoptan como marco rector `GAME_DESIGN.md`, `DESIGN_ROADMAP.md` y `DESIGN_QA.md`.
1. Obligatorio desde diseño: IA con información honesta, transparencia de reglas, dificultad basada en decisiones, balance con contrajuego, UX táctil accesible, ritmo respetuoso, juego offline y originalidad.
2. Política de desarrollo: P0 experiencia jugable antes de economía, campañas extensas, grandes repertorios de unidades o online. Cada función debe tener criterios y test negativo/adversarial.
3. Aún **hipótesis sin mecánica cerrada**: economía con recuperación, suministros simplificados, control territorial avanzado, deshacer según información oculta, habilidades de comandantes, campaña ramificada, diferentes estilos de arte y multijugador asíncrono.
4. Multijugador local guardable planeado; online, editor y clasificaciones solo después de una versión offline estable y con autorización para cualquier coste.
5. Evitar confundir prueba CI o botón operativo con funcionamiento de flujo completo en móvil; marcar estado con evidencias.
6. Mantener sin microtransacciones pay-to-win; cualquier monetización o lanzamiento exige decisiones posteriores, autorización y revisión legal de marca TARVOKA USPTO/WIPO/PI.

2026-11-10 P0-02 — Problema: cierre de app pierde avances posteriores al guardado manual. Solución incremental: archivo de autoguardado separado del manual, guardado tras acción y turno (después de IA), restauración al abrir; botón Nueva partida sobrescribe solo autosave. Se conserva SaveStore/SaveCodec v1. Tradeoff: acciones se guardan tras ejecutarse, no existe todavía confirmación previa ni rollback de corrupción por copia de respaldo persistente. Casos: reabrir y comparar turno/unidades; autosave corrupto no altera batalla fresca ni guardado manual. No afirmar prueba en teléfono hasta validación real.

2026-11-10 P0 implementation decisions: calculate legal movement and adjacent attack previews by reusing the authoritative Rules/Combat actions; only show actions valid for the selected living, unspent unit. Render movement/costs in green and attack/damage in red, with unit HUD (PR #41); treat preview as advisory and keep rules authoritative. Restore offline autosave on scene launch in a **separate file**; never overwrite manual save automatically, and restart through a dedicated button (PR #42). Support explicit Cancel Selection and disable End Turn when victory ended the match (PR #43). Require a deliberate confirmation before New Game replaces autosave (PR #44). All four changes passed headless Godot and signed Android debug export CI, but mobile UX must be tested physically. Avoid unreviewed changes to completed workflows and further stacked PRs.

2026-11-10 P0 UX decision (PR #45): replace full-screen vertical controls below board with responsive BoxContainer showing a dedicated tactical sidebar in landscape; stack vertically in portrait, with a scrollable panel. Increase status/control font sizes. Keep authoritative battle state and controls identical; show in-scene VICTORIA/DERROTA banner and end-turn lock after battle without blocking map. Don't add a modal overlay that traps end-game interaction. Validate in Godot CI and actual Android before treating visual quality as closed. Signing remains ephemeral until secure stable key configured.

2026-11-10 P0 save reliability UX (PR #47): do not silently ignore failed automatic saves; show a persistent readable sidebar warning until a verified later successful autosave clears it. This does not magically protect against OS termination, disk corruption, uninstall/ephemeral debug-key changes or missing device storage. CI checks warning display/clearing; real-device error handling still requires testing.

2026-11-10 — Liberaciones por lote y seguridad de interacción. Por preferencia explícita del usuario, desarrollar, validar y fusionar cambios pequeños en GitHub, pero entregar APK **solo tras un conjunto importante de avances o para una prueba solicitada**, no una APK por modificación. PR #48 conserva solamente respaldo anterior validado y lo descarta tras nuevo juego confirmado; puede perderse la última acción si se recupera respaldo, no prometer restauración sin pérdida. PR #49 hace que Main exija confirmación de acción táctil: primer toque previsualiza, segundo toque sobre el mismo destino o botón «Confirmar orden» ejecuta después de revalidar; «Cancelar selección» y cambio de turno/partida borran la orden pendiente. Los tableros aislados en pruebas conservan modo inmediato para no reescribir pruebas anteriores. La nueva confirmación debe evaluarse en Android real antes de considerarse UX final. PR #50 informa recuento de acciones IA, sin modificar sus decisiones ni persistencia. PR #51 valida resultados reales de combate en headless Godot, no equivale a juego completo verificado físicamente.

## 2026-11-10 — Escenarios, IA, accesibilidad y equilibrio
Se adoptó mejora incremental de IA por objetivos *de combate* como paso hacia P1: golpes letales antes de daño parcial y rutas transitables calculadas por costos de terreno, manteniendo determinismo, límites de acciones y reglas autoritativas. Esto no equivale a IA completa de captura/defensa/niebla.
Los 3 mapas añadidos son escenarios simétricos originales con caminos, bosques, montañas y agua; se eligen únicamente al confirmar Nueva partida y conservan JSON v1. Los ejércitos se distinguen ahora por forma además de color, y el HUD reduce cómputos redundantes por frame.
Decisión explícita de balance: conservar como **Entrenamiento** la asimetría de inicio azul HP10/ATQ5 versus rojo HP8/ATQ4, pero permitir **Simétrico** con ambos HP10/ATQ5, opción clara para comparar estrategia sin ventaja de fuerza base. Se recupera opción desde el ataque del enemigo, que no cambia con el daño en este prototipo, sin migración de guardado. En seis simulaciones tutorial ganó azul 6/6; en seis simétricas ganó cada bando 3. No confundir esta muestra con pruebas estadísticas extensivas ni afirmar equilibrio de multijugador. Continuar política de **APK agrupadas**, no entrega por PR; preservar el ciclo de CI y pruebas de campo posteriores.
SaveCodec versión 1 ahora requiere terreno admitido, estadísticas no negativas/acotadas y victoria congruente; los respaldos se usan solo si están validados. No romper partidas legítimas previas.

2026-11-10 — Regresión de IA sin alterar motor: ante dos enemigos adyacentes, el primero por ID sano y el segundo vulnerable a eliminación, comprobar que BasicAI prioriza la baja, mantiene intacto el otro enemigo y produce igual resultado con entrada idéntica. Caso adversarial: orden alfabético no debe desplazar la decisión táctica. Tradeoff: no mide estrategia a largo plazo ni visión oculta (niebla no implementada). PR pendiente de CI.

2026-11-10 P1: niebla de guerra es **opcional**, predeterminado desactivado para mantener partidas existentes. Visión por distancia Manhattan (soldados3, exploradores5), con terreno de mapas conocidos visualmente solo al explorar; los obstáculos no ocluyen línea de visión por ahora. Descubrimiento se conserva por bando en guardado versión1 con campos opcionales fog/explored/vision, y no aparece en JSON de partidas clásicas. En niebla, destinos de movimiento deben estar dentro de visión actual; no se permite atacar enemigos ocultos; interfaz, ayudas tácticas y el motor deben concordar. Ejército simétrico añade explorador equivalente por bando HP6/ATQ2/MOV4/VIS5. La IA tiene acceso solamente a enemigos visibles y al terreno descubierto: la máscara de observación considera desconocido como impasable para planificación, sin cambiar terreno real. Movimiento/combate ejecutados por reglas autoritativas. **No prometer IA de niebla competitiva ni visibilidad de memoria de enemigos**, solo primer prototipo integrado y probado automáticamente. El usuario prefiere APK de entregas agrupadas; no cada modificación.

2026-11-10 — Regla P1 posterior: montañas ocluyen las casillas que quedan detrás según un rayo Bresenham entre observador y objetivo; la propia montaña es visible, bosque no bloquea línea de visión aún. Regla simétrica para ambos ejércitos, no afecta partida clásica sin niebla (#66). Las casillas nunca exploradas deben cubrirse con alfa1 completamente opaco para evitar fugas visuales del tipo de terreno, mientras las ya exploradas pueden conservar terreno atenuado sin enemigos ocultos (#67). La aproximación actual no define oclusión súper-cobertura en esquinas diagonales, queda como ajuste de diseño posterior. Tests automáticos pasaron, pendiente usabilidad real Android.

2026-11-10 — Memoria táctica e IA P1: al avistar un enemigo se puede recordar **solo su última posición vista**, nunca seguimiento oculto de HP/posición. El marcador `?` es histórico y no atacable. Si se observa de nuevo esa celda y está vacía, se descarta; historial es específico de cada bando. Se conserva en campos opcionales JSON v1 sin romper partidas existentes. La IA puede explorar hacia esas pistas sin saber posición actual ni topología oculta. Retirada defensiva solo para unidades críticamente heridas bajo amenaza letal visible, y únicamente si la nueva posición las acerca a **apoyo aliado**: la variante inicial de fuga indefinida rompió self-play y fue descartada. La prioridad de ataque letal se mantiene. LOS diagonal de montaña verifica ambos sentidos para juego simétrico (#68). No confundir esta IA con estrategia completa de misión/captura y no anunciar versión comercial lista mientras falte QA Android físico.

2026-11-10 — **Experimento optativo de victoria por señales de relés** en TARVOKA, PR #72–#76. Problema resuelto: la única victoria por eliminación favorecía combate directo y carecía de objetivos alternativos. Reglas iniciales **NO FINALES**: dos relés neutros simétricos (4,2) y (5,5); unidad viva de una facción presente en el nodo al **finalizar su turno** captura o recaptura automáticamente; todo relé propiedad de la facción genera +1 punto por turno propio completado, incluso sin guarnición, hasta meta 5. Gana por primera puntuación a 5 o por eliminación total del rival. No hay movimiento/acción de captura adicional, buffs ocultos, economía ni suministro, y la vieja eliminación sigue por defecto. Debe evitarse confundir propiedad persistente con presencia de una unidad; evaluar bola de nieve y contrajuego. El modo necesita aceptación física Android para quedar decidido.
Compatibilidad: el estado `control` sólo aparece opcionalmente en partidas nuevas del modo territorial, JSON v1 preserva clásicas y fog existentes. Los relés son conocidos como objetivos, pero su **propietario vivo** no se revela en niebla si el nodo no está visible; la IA también recibe dueño desconocido a través de su vista filtrada, nunca leyéndose el estado real. Pathfinding de IA respeta caminos conocidos, no una ventaja oculta. 24 simulaciones IA×IA (3 mapas × 2 iniciativas × 2 nieblas × 2 fuerzas) = 15 por señal/9 eliminación; no hay validación humana de equilibrio. Cambios de reglas deben preservar el gate P0, guardados y regresiones adversariales. APK agrupadas por decisión expresa del usuario.

## 2026-11-11 — Ajustes de alcance y riesgos (#83–#86)
- **Defensa de relés**: mantener por ahora la respuesta defensiva mínima contra enemigos **visibles y con ruta legal**. La IA solo guarnece un relé propio vacío si puede alcanzarlo en su turno; no añadir órdenes automáticas de defensa persistentes ni beneficios ocultos. Evaluar en Android y pruebas de balance antes de expansión.
- **Transparencia táctica**: mostrar costo de movimiento del terreno y cobertura real de unidad, no efectos de defensa inventados. La información oculta por niebla jamás se divulga vía HUD.
- **Control móvil**: evitar perder órdenes no confirmadas deshabilitando terminar turno en ese estado. La cancelación existente permite descartarlas expresamente, sin pop-ups adicionales.
- **Firma Android**: claves privadas se guardan fuera del repositorio como GitHub Secrets; PR usan certificado efímero. Solo entrega manual desde main podrá firmar estable tras configuración; no confundir pipeline verde con firma activa o update-in-place comprobado.

2026-11-11 — Propuesta de instrumentación de balance: desglosar victorias territoriales por bando que inicia y partidas completadas por mapa en las 24 simulaciones existentes. No modificar la IA ni aplicar un umbral de 50/50; una muestra determinista pequeña no justifica cambios de balance. Requiere CI antes de merge y QA físico pendiente.

2026-11-11 — Balance diagnóstico: separar victorias por objetivo entre mapa, niebla y modo de fuerza permite detectar sesgos ocultos en el agregado de 24 partidas. No cambia heurísticas ni reglas; muestra pequeña y determinista, no acredita equilibrio competitivo. Caso adversarial: conteos estratificados deben reconciliar exactamente con el total de victorias por relés.

## 2026-11-11 — Acción por unidad y alcance de ataque independientes (#92)
**Problema real reportado por usuario:** la unidad de prueba con rango de ataque 1 no podía atacar tras moverse y debía esperar al turno siguiente, pese a quedar adyacente a enemigo visible. **Decisión:** permitir una reubicación por turno seguida de un ataque; atacar sin moverse también es válido, pero atacar concluye acciones. No permitir segundo movimiento ni segundo ataque, ni golpes contra enemigos ocultos. Usar `moved` opcional y `acted` existente, con campos de rango opcionales (ataque mínimo y máximo, defecto 1), evitando migración forzosa del JSON v1; UI de dos confirmaciones mantiene selección tras mover cuando aparece blanco legal, IA se somete a las mismas restricciones. **Tradeoff:** cambia mucho la velocidad, letalidad y las ventajas de iniciativa/relés; reestimar balance antes de diseñar más tropas. **Verificación:** #92 CI Godot/Android PASS; dispositivo físico no probado. No reinterpretar como licencia para copiar diseño o assets de Advance Wars.

## 2026-11-11 — Diseño de clases experimental aprobado para prototipado (#99–#101)
**Objetivo de jugador:** sustituir los soldados equivalentes por decisiones de combinación de unidades y contramedidas legibles, sin copiar nombres/arte de otros juegos ni imponer mantenimiento de recursos/microtransacciones. **Primera hipótesis original (NO balance final):** Guardia (flexible), Rastreador (visión/velocidad y +3 vs Lanzador), Baluarte (DEF2/HP12), Rompedor (+4 vs Baluarte), Lanzador (rango exacto2–2 con vulnerabilidad adyacente); todas las bonificaciones explícitas y simétricas. Mantener el daño puro y un único origen de verdad para UI, IA y reglas. **Experimento aislado:** nueva formación opt-in, clásico intacto, cinco por bando, guarda sin migración obligatoria de JSON v1. Los valores iniciales son provisionales.
**Validación:** #99–#101 integrados y Godot/Android CI PASS; 12 partidas automáticas completas pero primer jugador ganó 12/12 con IA determinista. **Decisión de QA:** mantener el preset como experimental, prohibido declarar balance probado hasta muestrear más despliegues/iniciativas y jugadores reales. Persistencia/fluidez táctil en Android real y firma estable permanecen pendientes. A continuación priorizar equilibrio y tutorial de contramedidas antes de arte final y campaña larga.

## 2026-11-11 — Regla inaugural de economía urbana (#103–#108)
**Problema:** los enfrentamientos de TARVOKA no permitían reconstruir fuerzas, disputar economía ni decidir entre combatir y conquistar; el usuario solicitó ciudades que den recursos y edificios que produzcan tropas. **Decisión:** prototipar un sistema compacto **opt-in** en escaramuza con cinco roles, dos fábricas capturables y cuatro ciudades, ingreso estable por propiedad sin microtransacciones. Captura por Guardia/Rastreador al final de fase, ingreso +100/ciudad al comienzo del siguiente turno del propietario, 300 de capital inicial por lado. Cada fábrica propia, no ocupada, construye una unidad por turno y la tropa recién reclutada espera al siguiente. Precios experimentales: 150/200/300/350/400 por rol. Preservar formato de guardado JSON v1 mediante campo económico opcional, sin migración destructiva. Las condiciones existentes de victoria (eliminación o relés) siguen vigentes.
**Alternativas no incorporadas todavía:** múltiples recursos y cadenas logísticas, mantenimiento por turno, mejoras industriales, bases que consuman combustible, tiendas/pagos, creación libre de edificios, instalaciones aéreas/navales, victoria automática por pérdida de fábrica. Evitar complejidad antes de probar diversión y equilibrio.
**Imparcialidad:** mismo cálculo para ambos bandos, IA solo usa economía propia e instalaciones enemigas descubiertas; el dueño de sitios ajenos fuera de visión está oculto. **Señal crítica:** 6/6 victorias del primer jugador en batallas económicas automatizadas; no elevar a producto competitivo sin analizar sesgo de iniciativa, mapas y precios. **Gate abierto:** QA Android físico, firma persistente e instalación/carga en dispositivo. Sistemas implementados y fusionados: #103–#108; CI Godot/Android PASS.

## 2026-11-11 — Identidad militar contemporánea y catálogo completo de 32 clases
**Decisión creativa del usuario:** TARVOKA debe basarse en tecnología militar moderna empleada por ejércitos actuales, **incluidos sistemas avanzados ya reales**, sin excluir drones por parecer futuristas. No se pretende ciencia ficción. Documento rector: [MILITARY_UNIT_CATALOG.md](MILITARY_UNIT_CATALOG.md), con **16 terrestres + 8 aéreas + 8 navales**, capacidades de drones ISR/FPV/ataque reutilizable/merodeadoras/USV, antiaéreos, EW, transporte, apoyo y contraunidades. Se mantienen las cinco clases de prototipo (Guardia, Rastreador, Baluarte, Rompedor, Lanzador) con IDs/estadísticas/precios actuales; **27 clases adicionales son diseño, NO código**. Número de clases cerrado provisionalmente para planificación, modificable si pruebas descubren redundancia.
**Restricción de implementación:** movimiento naval y aéreo, objetivos por dominio, capas de ocupación, radar/sonar, consumibles, transporte y edificios especializados aún no existen; no marcar el catálogo como jugable ni cambiar partidas antiguas por documentación. Costos adicionales provisionales requieren mapas/economías de escala. Evitar emblemas, activos de juegos y nombres de sistemas propietarios; facciones originales. Primer gate: QA de teléfono y balance de iniciativa; después desarrollo por dominios con CI y guardados compatibles.

## 2026-11-11 — Dominios de batalla modernos: primera infraestructura (#111–#115)
**Fundamento aprobado e implementado:** ground, air, naval como categorías y listas explícitas de objetivos por unidad; los perfiles legados siguen ground y solo atacan ground. Dos planos de ocupación air/surface, barcos acuáticos y vuelos sobre terreno terrestre y marino, con IA y HUD sujetos al mismo motor. El combate antiaéreo no se habilita indiscriminadamente por estar adyacente; depende de `target_domains`. No se concede captura aérea de relés/ciudades ni ocupación de fábrica por aeronave de otra capa.
**Decisiones pendientes:** todavía se requieren aeródromos, puertos, combate con múltiples blancos apilados de dominio diferente, sensores, munición y unidades reales del catálogo. A largo plazo, evaluar dos capas suficientes o si los submarinos necesitan un plano adicional, sin ampliar prematuramente. Las 27 clases nuevas están **solo documentadas**, no operativas en el modo disponible para usuario. Primera dirección de contenido siguiente: dron de reconocimiento y antiaéreo móvil (tecnología real contemporánea), con pruebas de contrajuego y fog.


## 2026-11-12 — Iniciativa con evidencia, sin compensación opaca
En ocho partidas modernas IA×IA idénticas salvo iniciativa, el primer jugador ganó 8/8 incluso después de eliminar el sesgo de color. La variante de 150/300/600 créditos extras al segundo en pruebas puras NO cambió las victorias. Elevar la meta de 5 a 12/15 relés redujo a 6/2 pero con mucha mayor duración. Probar control sostenido de relés (#130) retrasó la puntuación sin reducir el sesgo: 8/8 y 64 fases agregadas frente a 48; PR descartada, sin alterar el motor. Decisión: **no imponer ayudas económicas ocultas ni alargar artificialmente partidas**. Implementar explícitamente inicio Rojo/Azul en la configuración (#131) para revancha alternando iniciativas, mientras las pruebas futuras abordan la justicia de formato ida/vuelta y el contrajuego. El selector no es una garantía de equilibrio dentro de un encuentro. Conservar balance de las ocho facciones v0.1 hasta muestras más representativas y QA físico.

## 2026-12-24 — Evolución y poderes en el juego principal; infantería reducida (decisión del usuario)
- La economía por niveles, la evolución de unidades y los poderes de facción pasan a estar activos por defecto en toda la escaramuza. Queda sin efecto la espera anterior sobre las mejoras.
- La infantería se reduce a la normal, el Baluarte («el valuable», según la lectura del agente, por confirmar) y las unidades especializadas aprobadas en docs/INFANTRY_APPROVED_SIX_CAMPS.md, todas solo desde el cuartel.
- La unidad de suministros se produce con los vehículos terrestres.
- Aplicado por el agente (valores de prueba, pendientes de equilibrio): comando 400 créditos, francotirador 350, médico 250, logístico 200. Rastreador, Asaltante y Rompedor dejan de venderse con la economía moderna, pero conservan su identificador para las partidas guardadas, la historia y las reglas clásicas. El Baluarte no captura.
- Los cuatro campamentos se construyen en toda partida con economía moderna salvo en el todos contra todos. Costes y efectos en docs/INFANTRY_APPROVED_SIX_CAMPS.md.
- Modo Online (petición de Edwin de concluirlo): el agente aplica primero un duelo por Wi-Fi sin servidor ni coste. Añade al APK el permiso android.permission.INTERNET, que Android exige también en la red local. Detalle en docs/ONLINE_WIFI_43.md. El juego por internet espera su decisión sobre alojamiento y cuentas.

## 2026-12-24 — Dificultad, final abierto y forma de vender el juego (decisión del usuario)
- **Dificultad.** Edwin pidió poder elegir el nivel de la IA en el juego. Son los cuatro niveles previstos: Recluta, Soldado, Veterano y Estratega, con una sola preferencia para todos los modos. Aplicado por el agente: en la historia el nivel cambia las rondas y el ataque del rival, y se dice antes de empezar. Valores y medidas en docs/DIFICULTAD_43.md.
- **Anuncios.** Vídeos al terminar cada escaramuza y cada 2 o 3 misiones de la historia.
- **Versión sin anuncios.** Se vende en la página propia.
- **Segunda parte.** Los capítulos siguientes se venderán aparte. El final del capítulo 50 debe dejar con muchas ganas de comprarlos: ver el apartado 5.1 de CAMPAIGN_STORY_50.md. Falta que Edwin apruebe ese final y elija qué es Nudo Ocho.
- **Límites.** Ningún anuncio durante una batalla ni al empezar una misión. No se ha creado ninguna cuenta, ni se ha añadido una red de anuncios, ni se ha comprado nada. Reglas de Google consultadas y pasos pendientes en docs/VENTA_43.md.

## 2026-12-25 — Pausas para vídeos y tres misiones demasiado cortas (aplicado por el agente)
- **Pausas preparadas, sin anuncios.** `AdBreak.gd` marca el momento: después de leer los resultados y al llegar a la pantalla siguiente. Sin el complemento de anuncios no hace nada. Tras el final del capítulo 50 no hay vídeo. En la historia va cada 3 misiones; Edwin puede cambiarlo a 2.
- **C11, C18 y C41** se podían ganar en el primer turno. Tienen una edición nueva con más pasos. Las partidas empezadas conservan la suya (`CampaignMaps.reinforced`).
- C22, C29, C31, C38, C42 y C47 también pueden ser breves y se quedan como están: exigen decidir bajo presión. Falta que una persona pruebe C25, C27, C28 y C44, las más difíciles para el jugador simulado.

## 2026-12-25 — Cinco ranuras de guardado (aplicado por el agente)
- **Una automática y cinco a mano** para las batallas fuera de la historia. Antes había una de cada. La historia sigue guardándose sola, capítulo a capítulo.
- Guardar con un toque nunca reemplaza otra batalla y reemplazar siempre se pregunta. Las partidas por Wi-Fi siguen sin guardarse.

## 2026-12-25 — Copia del progreso entre teléfonos (aplicado por el agente)
- **El progreso se lleva en un texto** que el jugador copia y pega. Se descartó pedir una cuenta, permisos de archivos o un servidor.
- Sirve también para pasar de la versión con anuncios a otra sin ellos. El juego no menciona ninguna compra: Google Play no permite enviar desde la aplicación a pagar fuera.
- No borra nada, se elige por partes y se puede deshacer.

## 2026-11-19 — Edificios consolidados y abastecimiento de campaña (decisión del usuario)
Se evita multiplicar instalaciones que duplican funciones. **La Base Naval absorbe las funciones previstas del astillero**; la Base Aérea puede albergar los drones, y el Cuartel General conserva las funciones de mando. No crear edificios permanentes redundantes de astillero, centro de mando, centro de drones, centro de artillería o almacén logístico. **Se aprueba modelar un único edificio terrestre nuevo, el Taller de Blindados**, para vehículos blindados/pesados, separado del Cuartel de Infantería.

**No construir un edificio permanente de depósito de reabastecimiento.** El reabastecimiento en el campo corresponde a las **unidades logísticas móviles**, que **podrán desplegar campamentos temporales**, incluido uno de reabastecimiento. El despliegue, duración, inventario, coste, zonas de acción y balance de estos campamentos se definirán y probarán como mecánica independiente; esta decisión NO significa que ya estén programados o integrados en la APK. Conservar el comportamiento del sistema logístico vigente hasta que la nueva mecánica se implemente con pruebas, sin deshabilitar recargas existentes por una decisión de arte.

**Estado artístico:** Taller de Blindados 3D V1 en rama `art/armored-workshop-v1-20261119`, con una, dos o tres bahías y estados de daño D0–D4; sin cambios en producción, reparación, recursos, unidades, equilibrio ni capturas. La Central Eléctrica sigue siendo un modelo 3D experimental sin una mecánica energética aprobada.

## 2026-12-02 — Cierre definitivo de edificios (decisión explícita del usuario)
- **Central eléctrica CANCELADA**. No se incorpora a partidas, producción, economía, campaña ni catálogo oficial. Conservar el historial artístico en su rama; no descargar ni exportar el modelo en el Estudio unificado. El índice histórico 5 queda reasignado al Centro de Drones ya aprobado (sin planta, sin nuevo edificio), manteniendo los selectores del Taller y cuatro campamentos.
- **Todos los demás edificios previamente definidos están aprobados como versiones definitivas**: HQ, ciudades, cuartel de infantería, taller de blindados, base aérea, base naval, centro de drones y cuatro campamentos (suministros, reconocimiento, defensivo, médico). No reiniciar esculturas ni añadir variantes por iniciativa del agente; conservar los LOD tácticos existentes y la geometría aprobada.
- Integración ya localizada en `BattleTerrain3D.gd`: HQ/ciudades, factory (cuartel), armor_plant, airbase, shipyard y drone_center. Verificar sus versiones, acciones existentes y pruebas conjuntas, sin cambiar balance ni sustituir el HERO aprobado.
- Pendiente técnico, NO reapertura artística: activar los cuatro campamentos en el motor con sus constructores y efectos ya acordados en docs/INFANTRY_APPROVED_SIX_CAMPS.md y docs/CAMPAMENTOS_3D_V1.md. Actualmente el arte existe, no equivale a construcción/ocupación/servicio persistente. No inventar costes o duración no aprobados. Integrar y probar niebla, guardados, IA, ocupación y presentación táctica.
- `artillery_depot` sigue siendo un productor heredado del motor con representación genérica; conciliar su correspondencia con el catálogo de edificios aprobado antes de crear otro modelo o eliminar funcionalidad. No introducir un nuevo edificio permanente sin decisión explícita.
- La aprobación artística del usuario no equivale a QA Android física ni autoriza publicar la versión comercial. Prioridad: cierre de integración, no más iteraciones artísticas de edificios.

- Validación V21: clima/biomas ya integrado en main `9fb9515`; preservarlo en todas las modificaciones del visor. El retiro de central eléctrica necesita QA del visor exacto y publicación verificada; las pruebas físicas quedan para QA final.

- Integración de catálogo: se detectó que Centro de Drones V1 ya está en batalla pero no tenía selector propio. Se usa su factoría nativa `DroneCenterBattle3D` en el índice histórico 5, preservando 11 entradas aprobadas (7 fijas + 4 campamentos), cámara/viewport, N1–N3, D0–D4, ocho facciones y neutral, LOD táctico/cercano. No se altera la geometría ni la economía. Prueba de selección real y retorno al HQ, pendiente CI.


### 2026-12-02 — Correspondencia visual del productor artillero (candidato)
El identificador histórico `artillery_depot` se conserva en las partidas y el guardado. Su representación genérica se sustituye por la misma factoría aprobada del Taller de Blindados V2, sin esculpir otro edificio ni cambiar el catálogo del Estudio. La ficha indica la especialidad de artillería; los dos productores siguen diferenciados en el motor, con sus catálogos, casillas, costes, captura y turnos de producción originales. Los cuatro talleres visuales de una partida moderna comparten el LOD presupuestado (una transición por paso). Ocultar propietario, nivel y daño actuales tras niebla como en los talleres ya existentes. Esta es una decisión de presentación reversible, no una fusión de reglas de producción.

QA: se amplía `test_armored_workshop_live_battle_v1.gd` para comprobar ambas identidades reales, guardados, catálogo, niebla y cambio LOD sin mutación; se actualiza `benchmark_armored_workshop_battle_android_v1.gd` a cuatro productores reales y los mismos totales de estrés 8/24/48. Pendiente Godot nativo y reconciliación con la rama táctica #693, que también modifica BattleTerrain3D. No confundir proxy Mesa con FPS de un Android físico.
