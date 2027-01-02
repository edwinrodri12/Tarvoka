# TARVOKA — Biblia narrativa y campaña de 50 capítulos

> **Actualización del arsenal y narrativa (2026-11-12):** progresión revisada a **24 familias** (propuesta 23 si se descarta logística naval M09) y mejoras de tres niveles. Ver [CAMPAIGN_UNIT_PROGRESSION.md](CAMPAIGN_UNIT_PROGRESSION.md), [CAMPAIGN_TECH_LEVELS_V1.md](CAMPAIGN_TECH_LEVELS_V1.md) y [STORY_CHAPTER_01.md](STORY_CHAPTER_01.md). Las 50 misiones y ocho facciones se mantienen. Este es diseño, no programación.


**Estado:** Dirección creativa aprobada por el usuario el 2026-11-12; este documento es el plan narrativo **[PLAN]**, no prueba de contenido implementado.  
**Premisa:** *La Red de Meridian*. **Formato:** 50 capítulos jugables, 5 actos × 10, ocho puntos de vista, tres familias de desenlace.  
**Relación con el diseño existente:** [GAME_DESIGN.md](GAME_DESIGN.md), [DESIGN_ROADMAP.md](DESIGN_ROADMAP.md), [LOGISTICS_DESIGN.md](LOGISTICS_DESIGN.md), [MILITARY_UNIT_CATALOG.md](MILITARY_UNIT_CATALOG.md).
**Progresión por capítulos (diseño v0.2):** [CAMPAIGN_UNIT_PROGRESSION.md](CAMPAIGN_UNIT_PROGRESSION.md) presenta **24 familias** escalonadas (8/13/19/24 tras los actos I–IV), con 3 niveles tecnológicos por familia. Los modos libres/online no dependen del desbloqueo narrativo y el Acto V se centra en dominar el arsenal completo.

## 1. Decisión de producto y prioridades

TARVOKA cuenta con **tres modos principales**, ninguno subordinado al desbloqueo de la campaña:

1. **Batallas online** — propuesta de pilar de comunidad y competencia: duelos con igualdad de reglas, amistosas/privadas, reconexión, semilla de mapa compartida, partidas reanudables. **[PLAN/FUTURO]**: no presentarlo como multijugador operativo; exige sincronización, seguridad, recuperación y pruebas de red.
2. **Escaramuza contra IA con mapas aleatorios** — pilar de rejugabilidad offline: generador con semillas reproducibles, tamaño, biomas, costas, cantidad de jugadores, facciones, IA y reglas configurables. **[PLAN]**: desarrollo técnico temprano sobre el motor compartido, validando equilibrio de posiciones y rutas.
3. **Campaña narrativa de 50 capítulos** — pilar de diferenciación e identidad de propiedad intelectual: historia original con objetivos tácticos variados, progresión, personajes y tres finales. **[PLAN]**: producir por actos, sin retrasar el núcleo de escaramuza por crear todo el contenido.

**Priorización de experiencia comercial:** online y mapas contra IA poseen potencial de permanencia y rejugabilidad; la campaña crea conexión emocional, sirve de onboarding opcional y diferencia la marca. **Orden prudente de ingeniería:** estabilizar motor y IA offline → generación reproducible y escaramuza → prototipo de sincronización online sobre reglas deterministas → ampliar campaña y operar online. En paralelo se puede escribir contenido y probar una muestra narrativa. No prometer online antes de verificarlo.

**Invariantes:** no cambiar nombres, colores, retratos/emblemas ni balance de facciones **v0.1** aceptados; no sustituir munición/combustible por zonas abstractas. Cada unidad conserva los valores de munición/combustible propios y el abastecimiento real de bases/camiones de LOGISTICS_DESIGN.md. Las infraestructuras de Meridian dan contexto y objetivos tácticos, **no ventajas permanentes nuevas**.

## 2. Identidad narrativa — La Red de Meridian

**Logline:** ocho facciones dependen de una infraestructura continental creada para evitar guerras. Un desastre en el **Nudo Siete**, junto con ocultamientos parciales y decisiones defensivas incompatibles, convierte la red compartida en el motivo de la primera gran guerra en décadas. Jugando desde bandos opuestos, el jugador descubre que conquistar territorio es más sencillo que diseñar una paz sostenible.

**Tema:** *Una guerra puede comenzar sin que nadie la quiera, pero no puede terminar hasta que alguien acepte perder algo para detenerla.*

**Conflicto tangible:** ferrocarriles, puentes, hospitales, presas, puertos, tendidos eléctricos, estaciones de combustible, centros de comunicaciones y convoyes. Cada misión debe responder a una pregunta comprensible: *¿qué se salva, quién pierde y por qué importa este lugar?*

**Incidente de Nudo Siete (provisional como guion, no dato real):** una serie de fallos de comunicaciones durante un ejercicio conjunto provoca el derribo equivocado de un dron y una explosión secundaria de combustible en una conexión crítica de Meridian. La red cae por sectores y causan víctimas tanto entre militares como civiles. Informes falsamente completos ocultan piezas diferentes del mismo accidente. Ninguna facción creó deliberadamente una guerra total ni existe un villano omnisciente. Los actores que encubren, manipulan o aprovechan la crisis son responsables de elecciones concretas y pueden ser confrontados.

**Escala dramática:** (a) macro: fronteras, tratados, suministro continental; (b) meso: el puente, la base, el convoy y el puerto disputados; (c) micro: un comandante debe elegir a qué personas o aliados protege y qué orden se niega a ejecutar.

**Las tres revelaciones deben estar sembradas:** (1) la versión oficial de un ataque deliberado no encaja con la cronología; (2) existían fallas documentadas y actos de ocultamiento en **varios** bandos; (3) incluso revelada la verdad, terminar la guerra requiere un acuerdo real sobre control, acceso y reparación de Meridian.

## 3. Facciones oficiales: preservar arte y diseño v0.1

| Facción oficial | Color oficial | Interés dramático propuesto, NO ventaja de juego nueva |
|---|---|---|
| **Alianza Norte** | Azul | Proteger líneas industriales y su población; tensión entre apertura comercial y seguridad militar |
| **Pacto Escarlata** | Rojo | Evitar dependencia estratégica y una nueva invasión; postura defensiva interpretada como expansión |
| **Unión Verde** | Verde | Defender agua, alimentos, tierra fértil y corredores agrícolas vitales |
| **Confederación Solar** | Amarillo | Seguridad energética y acuerdos de intercambio que siente injustos |
| **Sindicato Violeta** | Morado | Fábricas, transporte ferroviario, centros de datos y continuidad de suministros |
| **Legión Ámbar** | Naranja | Autonomía territorial y corredores terrestres, con presión interna de mandos rivales |
| **Dominio Turquesa** | Turquesa | Puertos, rutas navales, comercio y distribución de alimentos |
| **Orden Ónix** | Negro | Inteligencia, comunicaciones y protección de secretos de seguridad; decidir cuándo revelar la verdad |

Estos **intereses son arcos dramáticos iniciales**, no una sustitución de las biografías o poderes aprobados. Usar los ocho retratos oficiales y mantener identidades/colores. Los nombres propios de comandantes se asignarán **después** de cotejar el material visual aprobado; los personajes alternativos de la investigación (Auriga, Vesper, etc.) **no reemplazan a las facciones oficiales**. Evitar introducir "novena facción" secreta como antagonista final.

**Relaciones que atraviesan la campaña:** la comandante de Alianza Norte y el general de Pacto Escarlata se acusan durante el primer acto, se ven obligados a cooperar más tarde; la comandante de Unión Verde negocia alimento y agua con Confederación Solar; el almirantazgo del Dominio Turquesa debe enfrentar el daño causado por un bloqueo; una estratega del Sindicato Violeta conoce contratos y redes de datos que complican la versión de Nudo Siete; Legión Ámbar enfrenta una fractura de mando; Orden Ónix tiene pruebas incompletas y miedo de publicarlas. Las relaciones deben cambiar **por acciones mostradas**, no por giros gratuitos.

## 4. Estructura: 50 capítulos jugables

Cada capítulo es una **misión táctica con briefing, batalla y debrief**, no solamente una escena de texto. Hay mapas creados para la campaña (reutilizan tilesets y sistemas) y algunos encuentros variantes. **Punto de vista** indica facción controlada; otras podrán apoyar según variables de campaña. El número es estable para guardados.

### Acto I — Las primeras 72 horas (1–10)
| # | Título | Control | Objetivo táctico y propósito narrativo |
|---:|---|---|---|
| 01 | Escudo compartido | Alianza Norte | Ejercicio de movimiento, ataque y captura; mostrar que cooperar es normal |
| 02 | Dos minutos de silencio | Orden Ónix | Explorar interrupción de comunicaciones; introducir niebla e información incompleta |
| 03 | Nudo Siete | Sindicato Violeta | Mantener salidas y reparar estaciones durante una emergencia, sin buscar exterminio |
| 04 | Convoy perdido | Pacto Escarlata | Recuperar equipos de reconocimiento sin disparar al vecino; mostrar otra versión de la crisis |
| 05 | Los primeros evacuados | Unión Verde | Abrir corredor de retirada, controlar pasos y proteger civiles abstraídos como objetivos |
| 06 | Informe incompleto | Confederación Solar | Escoltar suministros de emergencia; primer indicio de fallos en mantenimiento |
| 07 | Un puerto cerrado | Dominio Turquesa | Bloqueo defensivo limitado y navegación; ilustrar que la medida dañará a terceros |
| 08 | La orden | Legión Ámbar | Defender frontera con recursos escasos; un subordinado cuestiona reglas de intervención |
| 09 | Setenta y dos horas | Alianza Norte | Resistir incursiones alrededor de depósitos; primera batalla convencional amplia |
| 10 | El primer disparo oficial | Pacto Escarlata | Capturar una posición que ambos estados consideran propia; ruptura formal de la paz |

### Acto II — Fronteras en llamas (11–20)
| # | Título | Control | Objetivo táctico y propósito narrativo |
|---:|---|---|---|
| 11 | Un puente para nadie | Alianza Norte | Capturar puente intacto o volarlo y aceptar consecuencias logísticas posteriores |
| 12 | Las reservas del valle | Unión Verde | Proteger agua y granjas de incursiones; ciudades con valor económico y humano |
| 13 | Suelo de ceniza | Confederación Solar | Recuperar refinería sin destruirla; combustible por unidad y defensa antiaérea |
| 14 | Turno de noche | Sindicato Violeta | Defender complejo industrial hasta terminar producción/evacuación |
| 15 | Mar de separación | Dominio Turquesa | Desembarco y escolta naval; entender dependencia continental del mar |
| 16 | Posiciones imposibles | Legión Ámbar | Mantener tres accesos montañosos; contraataque con artillería y terreno |
| 17 | Las voces del apagón | Orden Ónix | Recuperar repetidor y fragmentos de registros antes de una retirada |
| 18 | No cruzar la línea | Pacto Escarlata | Ganar control sin arrasar una ciudad neutral; retratar disciplina y tensión militar |
| 19 | El invierno en ruta | Unión Verde | Proteger tren/convoy de alimentos con salidas alternativas |
| 20 | El estrecho vacío | Dominio Turquesa | Batalla anfibia de gran escala; victoria militar provoca crisis de suministro |

### Acto III — La guerra que alimentamos (21–30)
| # | Título | Control | Objetivo táctico y propósito narrativo |
|---:|---|---|---|
| 21 | Una guerra rentable | Sindicato Violeta | Proteger transporte de equipos mientras se revelan contratos e incentivos contradictorios |
| 22 | La ciudad que se negó | Pacto Escarlata | Rodear y negociar rendición evitando daño colateral; elección con coste táctico |
| 23 | Agua por combustible | Unión Verde | Defender presa y negociar rescate técnico con Confederación Solar |
| 24 | El relevo no llegó | Alianza Norte | Retirada táctica y rescate de retaguardia; primera derrota que no equivale a game over |
| 25 | Alas sobre las cenizas | Confederación Solar | Defender corredores aéreos con munición escasa y reabastecimiento real |
| 26 | Los que no tienen bandera | Orden Ónix | Mantener un corredor humanitario entre dos fuerzas hostiles |
| 27 | Silencio en cubierta | Dominio Turquesa | Buscar un convoy desaparecido; niebla marítima y reconocimiento |
| 28 | Dos órdenes contrarias | Legión Ámbar | Elegir qué infraestructura retener al dividirse la cadena de mando |
| 29 | Las cifras del enemigo | Sindicato Violeta | Capturar servidor y proteger testigos; evidencia que contradice propaganda propia |
| 30 | La victoria que nos separó | Alianza Norte | Victoria táctica con ruptura de alianza: consecuencias visibles de decisiones previas |

### Acto IV — Expediente Nudo Siete (31–40)
| # | Título | Control | Objetivo táctico y propósito narrativo |
|---:|---|---|---|
| 31 | Nueve minutos | Orden Ónix | Reconstruir brechas de señal en posiciones de observación; primera gran confirmación |
| 32 | El proyectil ausente | Alianza Norte | Extraer archivo militar bajo amenaza; indicio de fuego propio no declarado |
| 33 | Piezas de otro origen | Pacto Escarlata | Recuperar dron/equipos de un campo minado; fallo técnico ocultado |
| 34 | Certificados | Confederación Solar | Defender archivo de mantenimiento de infraestructuras; responsabilidad de contratistas |
| 35 | Una grabación auténtica | Sindicato Violeta | Recuperar emisión original; el recorte propagandístico no fue una falsificación |
| 36 | La ruta de los testigos | Unión Verde | Escoltar trabajadores y familias; elegir entre ventaja militar y testimonio |
| 37 | Puertos para una tregua | Dominio Turquesa | Asegurar ruta marítima de ayuda sin abrir un nuevo frente |
| 38 | El enemigo al lado | Alianza Norte + Pacto Escarlata | Misión de cooperación temporal sobre un nodo en riesgo; confianza difícil |
| 39 | Consecuencias de la verdad | Legión Ámbar | Detener desobediencia interna y evitar escalada tras conocerse responsabilidades |
| 40 | El expediente completo | Orden Ónix | Conservar, transmitir o posponer pruebas; se revela accidente múltiple y encubrimientos |

### Acto V — El precio de detenerse (41–50)
| # | Título | Control | Objetivo táctico y propósito narrativo |
|---:|---|---|---|
| 41 | Nadie da el primer paso | Unión Verde | Separar dos ejércitos y abrir negociación bajo fuego |
| 42 | Cuentas pendientes | Sindicato Violeta | Recuperar plantas para alimentar región en vez de ampliar ejército |
| 43 | La marcha del regreso | Legión Ámbar | Replegar fuerzas sin dejarlas aisladas; combustible, munición y retaguardia |
| 44 | Los últimos barcos | Dominio Turquesa | Mantener abierta ruta de comida y medicamentos mientras se acuerda tregua |
| 45 | La fortaleza vacía | Pacto Escarlata | Defender población y decidir entregar control de una base estratégica |
| 46 | El mapa de los ausentes | Confederación Solar | Asegurar energía para dos bandos rivales a costa de ventaja militar |
| 47 | La última orden | Alianza Norte | Detener ofensiva propia fuera de control, evitando una victoria destructiva |
| 48 | Siete puentes | Orden Ónix | Mantener conectados nodos y comunicaciones para que exista negociación |
| 49 | Meridian resiste | Coalición dinámica | Gran batalla terrestre/aérea/naval por varios objetivos; composición depende de alianzas |
| 50 | El precio de la paz | Coalición dinámica | Misión final con objetivos según variables; resolver gobierno, acceso y consecuencias de Meridian |

**Ritmo:** cada diez capítulos termina un arco fuerte. Los capítulos 10, 20, 30, 40 y 50 tienen cambios de estado mundial, recap y desbloqueo de archivos. No exigir que todos tengan el mismo tiempo de batalla; algunos cortos, otros grandes. No introducir diez tutoriales consecutivos: enseñar movimiento/captura en 01, niebla en 02, emergencia/ingenieros en 03, logística en 06/13, naval en 07, combate combinado hacia 09, aéreo en 13/25.

## 5. Cinco variables narrativas y tres finales

Variables persistentes **de campaña exclusivamente**, separadas de estadísticas de combate y del ranking online:

- `meridian_integrity`: infraestructura conservada, reparada o destruida.
- `coalition_trust`: acuerdos cumplidos, protección de aliados y testigos.
- `transparency`: pruebas recuperadas, mostradas o retenidas.
- `civilian_cost`: daños al abastecimiento y evacuaciones frustradas; no incentivar violencia contra civiles.
- `military_supremacy`: presión territorial y capacidad de imponer condiciones.

No se necesita árbol completo de 50 misiones × múltiples rutas. **La campaña converge** en capítulos troncales; las variables cambian posiciones iniciales, unidades aliadas, diálogos, objetivos secundarios, escenas y final. Las decisiones tienen costes legítimos y no una opción correcta obvia.

- **Armisticio**: infraestructura suficientemente íntegra, confianza y transparencia altas; autoridad de administración compartida reformada, rendición de cuentas, paz frágil.
- **Paz de Hierro**: supremacía militar alta y coalición de fuerza; detiene combates, pero red bajo control hegemónico y tensiones futuras.
- **Ocho Fronteras**: baja integridad/confianza y estados aislados; guerra termina por desgaste, militarización posterior.

La primera calibración jugable suma resultados en CampaignMeridianOutcome. Para Armisticio, la mesa conjunta exige integridad ≥5, confianza ≥4, transparencia ≥3, coste civil ≤2 y supremacía <4. Para Paz de Hierro, el mando único exige supremacía ≥4. Las demás combinaciones conducen a Ocho Fronteras. Los umbrales se calibran con playtests, **nunca revelar solo al final** una condición oculta sin feedback previo. Rejugar misiones terminadas no debe reescribir accidentalmente el estado principal de campaña: usar checkpoints/selección de ruta.

### 5.1 Después del final: Nudo Ocho (25-dic-2026)

Edwin pidió que el capítulo 50 deje con muchas ganas de la segunda parte. Los tres finales no cambian: la guerra acaba según las decisiones del jugador. Después empieza un epílogo de unos 80 segundos (`CampaignEpilogue.gd` y `CampaignFinale.gd`). Se puede saltar y volver a ver desde el mapa:

1. La red se enciende entera y entrega los mensajes que guardaba desde el apagón.
2. Nudo Siete pidió ayuda a las 23:42. El expediente dice que nadie contestó.
3. Sí hubo respuesta, a las 23:45: «Aquí Nudo Ocho. Los recibimos, Nudo Siete. Aguanten. Vamos en camino.»
4. En los mapas, Meridian tiene siete nudos. En el plano de hace treinta y dos años tiene ocho, con ocho firmas, una por nación.
5. Un contacto entra por la costa del Dominio Turquesa. Después, doce. Después, el radar deja de contar.

**Sembrado antes:** el paquete fuera de secuencia (C01) y los nueve minutos sin alarma completa (C31) ya existían. Se añadieron la octava señal (C48) y la cola de mensajes (C50).

**Límites que respeta:** Nudo Ocho es una instalación de las ocho naciones, no una novena facción. El apagón sigue siendo un accidente con varios encubrimientos y nadie lo planeó todo.

Quién llega queda abierto. El epílogo sirve para cualquiera de estas propuestas; **elige Edwin** antes de escribir la segunda parte:

| Propuesta | Quién llega | De qué trataría |
|---|---|---|
| El relevo | La guarnición mixta que las ocho naciones dejaron allí y después borraron de los mapas. Nunca dejó de cumplir su última orden | Cada nación decide si respeta su propia firma |
| La reserva | La flota de emergencia que las ocho pagaron en secreto. Sus tripulaciones ya no obedecen a ningún país | Quién manda sobre lo que era de todos |
| La copia | Barcos sin nadie a bordo que cumplen un plan de rescate escrito hace treinta y dos años, para fronteras que ya no existen | Cómo se detiene una ayuda que nadie dirige |
## 6. Narrativa jugable y accesibilidad

Estructura de capítulo: briefing de 20–40 s → tablero y objetivos visibles → 1–3 intervenciones contextuales durante batalla → debrief de 20–45 s → expediente opcional. Las escenas obligatorias son **saltables**, con registro de diálogos y opción de resumen. No bloquear partidas libres por historia. Todas las misiones muestran objetivos de victoria/derrota, refuerzos previsibles y razón estratégica de capturas/destrucciones. Permitir guardar/reanudar misiones largas sin perder ramas narrativas.

**Motor compartido, sin duplicación:** un mismo sistema de turnos, alcance real de movimiento y ataque, economía, captura de ciudades/fábricas, producción, munición/combustible por unidad, camiones logísticos, niebla, terreno, clima y comandantes sirve en campaña/IA/online. Los episodios añaden `mission_id`, `map_seed_or_id`, `scenario_objectives`, `briefing`, `on_event_dialogue`, `campaign_flags` y `outcome_hooks`. No crear reglas ocultas que favorezcan al jugador en competitivo.

**Mapas aleatorios offline:** generar con `seed` fija y registrar versión del generador; validar conexión entre bases, alcanzabilidad de instalaciones, coste de ruta, distribución de recursos, proporción tierra/agua, simetría aproximada/compensaciones, acceso aéreo y naval. Simular IA contra sí misma desde ambos lados antes de aceptar configuraciones como competitivas. En escaramuza ofrecer repetir semilla y compartir código de mapa.

**Online:** mismos mapas por semilla/verificación de estado, órdenes autorizadas por turno, anti-trampas y reconstrucción determinista, tolerancia a desconexión y guardados; hacerlo viable tras offline estable. No asociar pagos a habilidades o ventajas. La campaña narrativa no modifica el balance multijugador.

## 7. Plan de producción y validación

1. **Biblia técnica mínima:** crear esquema versionado de capítulos, flags y contenido narrativo externo al motor, guardados compatibles y pruebas de objetivos; mapa estratégico/selección de capítulo en prototipo.
2. **Vertical slice:** capítulos 01–04 consecutivos para vínculo emocional y perspectiva, más prototipo independiente de 11 para decisión/consecuencia, sin spoiler público del acto IV. Probar que diálogos y objetivos se puedan saltar/comprender y que el sistema de munición/combustible real funcione.
3. **Pilar IA y mapas:** generador con semillas, pruebas de conectividad, balance, dificultad legal y modo escaramuza completo; no reservar contenido importante exclusivamente para campaña.
4. **Pilar online:** estudio y prototipo de autoridad/sincronización sobre motor determinista; salas privadas, reconexión, tiempos de turno y persistencia; extender a emparejamiento solo tras pruebas. Tratar coste de servidor como riesgo real.
5. **Campaña por entregas internas:** completar acto I, testear; actos II–III, testear; actos IV–V y 3 finales. El objetivo **50** queda fijado a nivel de dirección de contenido; estimar trabajo de mapas, localización, arte y QA antes de declarar lanzamiento.
6. **Validación de audiencia:** en pruebas medir finalización de C01–C03, comprensión de premisa, elección de jugar C04, interés en personajes, abandono por diálogos, partidas de escaramuza repetidas y disposición a jugar online. Los resultados deciden ritmo, no cambian automáticamente 50 capítulos ni balance v0.1.

**Definición de listo narrativo:** 50 misiones completables y reanudables, objetivos probados, diálogos legibles en Android, continuidad verificada entre facciones, variables/finales reproducibles, al menos tres resultados no bloqueados accidentalmente, sin alterar equilibrio competitivo. **Nada de lo aquí descrito debe anunciarse como programado o publicado** hasta pasar CI, QA y pruebas en dispositivo.

## Registro de implementación

- Acto I. C01–C07 tienen escenas integradas en `main`. C08–C10 tienen escenas y pruebas tácticas publicadas en #1673, #1675 y #1676. La evidencia CI y la navegación C09→C10 se registran en [el guion del acto](STORY_ACT_I_CH04_CH10.md).
- C11 «Un puente para nadie». Desembarco táctico de G07 con dos plazas y combustible real. Dos desenlaces jugables en Godot 4.3, con archivo que conserva el estado del puente. Escena conectada al cierre de C10. Prueba táctica aprobada.
- C11 publicado en `7c86394e` (#1677).
- C12 «Las reservas del valle». El primer resultado de C11 determina las reservas de arranque. Defiende el agua y la granja, entrega envíos y protege o solicita las reservas civiles. El VCI transporta una sola escuadra y G08 se archiva como perfil. Dos victorias y una derrota por falta de reservas aprobadas en Godot 4.3.
- C08–C10 fusionados en `f0897b14`, `3a759fe7` y `509eb02c`. Las escenas de C11 (48927663194) y C12 (48928135169) pasaron su CI de campaña y OpenGL. C12 publicado en `40fd972d` (#1678).
- C13 «Suelo de ceniza». Taller de G09 con coste, combustible limitado y camión de suministro, dron hostil y batería local que debe activar la infantería. La refinería solo se recupera intacta y ocupada por una escuadra viva. Dos victorias y derrota por destrucción verificadas en Godot 4.3.
- C11 fusionado en `4b4deda8` (#1677). C13 publicado en `1dd114df` (#1679).
- C14 «Turno de noche». Defiende tres lotes de producción, fabrica el G10 y escolta la cuadrilla. Victoria con combate indirecto y derrota por pérdida de la nave verificadas en Godot 4.3. C14 usa el catálogo y el almacén común de escenarios.
- C12 fusionado en `5bbcb67f` (#1678). C13 pasó escena, fabricación y OpenGL (48928768538). C14 publicado en `10c0f212` (#1680).
- C15 «Mar de separación». El M07 embarca dos escuadras y cruza por un canal norte o sur con dos patrulleros. Cada ruta ganó en Godot 4.3 con desembarcos en tierra y captura del puerto por infantería.
- C13 fusionado en `5ef0429d` (#1679). C14 pasó su escena y OpenGL (48929236276). C15 publicado en `73309ae8` (#1681) y verificado en su escena (48929628386).
- C16 «Posiciones imposibles». Defensa de tres accesos, apoyo de G12 con distancia mínima real, y derrota si caen dos sectores. Prueba táctica de victoria y colapso aprobada en Godot 4.3.
- C14 fusionado en `b1314927` (#1680). C16 publicado en `715cca29` (#1682).
- C17 «Las voces del apagón». Repetidor recuperable por tierra, fragmentos que el A01 debe detectar bajo niebla y retirada con combustible finito. Recuperación completa, proyección sin contactos ocultos y derrota bajo fuego antiaéreo aprobadas en Godot 4.3.
- C15 fusionado en `0a9aae33` (#1681). C16 pasó su escena, alcance y OpenGL (48930118261). C17 publicado en `680f6e02` (#1683).
- C18 «No cruzar la línea». Los dos puestos exteriores se capturan por tierra y el G13 intercepta el dron antes del perímetro neutral. La prueba táctica verifica victoria con la ciudad intacta, derrota por incursión aérea, restricciones del arco y protección de los intercambios.
- C16 fusionado en `adc6375a` (#1682). C17 y C18 pasaron escena y OpenGL (48930467501 y 48930820490). C18 publicado en `6923a18c` (#1684).
- C19 «El invierno en ruta». Dos entregas jugables por ramal central o desvío forestal, costes de nieve del motor e inventario finito del G16. Ambas rutas ganadoras y el plazo vencido se verificaron en Godot 4.3.
- C17 fusionado en `6684a160` (#1683). C19 publicado en `07bed357` (#1685).
- C20 «El estrecho vacío». Mapa 24×18, tablero con acercamiento y arrastre, escolta M03/M02 con alcances distintos, desembarco y captura del puerto. La victoria y el plazo vencido pasaron en Godot 4.3.
- C18 fusionado en `94881f94` (#1684). C19 y C20 pasaron sus escenas y OpenGL (48931407690 y 48931762091). C20 publicado en `d4abe3e0` (#1686).
- C21 «Una guerra rentable». Escolta de equipos, escucha e interferencia de gasto finito, detección enemiga dependiente de la estación y decisión de publicación. Ambos resultados y el efecto táctico de G15 pasaron en Godot 4.3.
- C19 fusionado en `6e7f63fc` (#1685). C21 publicado en `cb6acf15` (#1687).
- C22 «La ciudad que se negó». Los contratos de C21 afectan la apertura. El cerco protege la zona civil y termina en una rendición negociada. La incursión del FPV se consume al disparar y añade una ronda de negociación. Ambas victorias y la derrota por plazo pasaron en Godot 4.3.
- C20 fusionado en `b9e3e6b6` (#1686). C21 pasó su escena y OpenGL (48932182892). C22 publicado en `2b75185a` (#1688).
- C23 «Agua por combustible». Defiende la presa y rescata a dos técnicos con el A06. La reserva de a bordo permite un vuelo sin desvíos, y el acuerdo con Solar permite repostar a cambio de agua. Ambos rescates y la pérdida de la presa pasaron en Godot 4.3.
- C21 fusionado en `c0d9f71d` (#1687). C22 pasó su escena y OpenGL (48932535594). C23 publicado en `09878d95` (#1689).
- C22 y C23 fusionados en `a002d632` y `c2353724` (#1688 y #1689). C23 pasó su escena en OpenGL (48932936156).
- C24 «El relevo no llegó». La batería G14 cubre la evacuación de retaguardia. El rescate o la derrota táctica quedan archivados y ambos dan continuidad a la campaña. Godot 4.3 pasó rescate, retirada anticipada, derrota y reconstrucción del resultado. Fusionado en `4eb423ab` (#1690), con escena OpenGL 48933482400.
- C25 «Alas sobre las cenizas». Un A05 y un G13 cubren dos corredores con la carga finita del G16. El resultado de C24 cambia la reserva de combustible. Godot 4.3 pasó reabastecimiento, intercepciones, defensa aérea y derrota por entrada al corredor. `6b5c8339` (#1691) pasó 17 comprobaciones, incluida su escena táctil.
- C26 «Los que no tienen bandera». Orden Ónix negocia dos puestos y escolta a las familias por la calzada o por el drenaje. La intervención consume A03 y activa la patrulla occidental. Godot 4.3 pasó ambas rutas, restricción de fuego y derrota por plazo. `c8f14f86` (#1692) pasó la escena táctil con OpenGL (48934204413).
- C27 «Silencio en cubierta». Niebla naval en 24×18, búsqueda de balizas, rescate, manifiesto opcional y servicio naval finito. M09 conserva su estado condicional. La ruta demostrada usa una estación en mar y no exige otro casco. Godot 4.3 pasó victoria, derrota, visibilidad y consumo.
- C28 «Dos órdenes contrarias». Legión Ámbar elige entre sostener una subestación o interferir el canal y retirar el registro oriental. Se archiva la infraestructura elegida y la rama G15. Godot 4.3 pasó las dos victorias y la pérdida de la subestación.
- C25 y C26 integrados en `fb175764` y `bbfceddc`. C27 corrigió marcadores bajo niebla en `c2a41bdb`. C28 publicado en `8fdd546c` (#1695).
- C29 «Las cifras del enemigo». El registro de C28 permite cotejar el servidor. Godot 4.3 pasó dos salidas del A04, respaldo opcional y pérdidas por testigos y borrado.
- C27 y C28 pasaron sus escenas OpenGL (49019263958 y 49019294899). C29 publicado en `d1d93089` (#1696).
- C30 «La victoria que nos separó». Retener dos posiciones exige acciones de tierra y apoyo aéreo. El rescate en C24 altera la carga y el manifiesto precipita la ruptura. CampaignOperation y CampaignOperationScreen comparten reglas, UI y guardado reproducible. Godot 4.3 pasó victoria, plazo e integridad del guardado.
- C30 publicado en `b51f91cd` (#1697). C29 pasó su escena (49019442663).
- C31–C35. Observatorios bajo niebla, extracción con A07, rescate costero con M06, archivo eléctrico y grabación completa. Definiciones en scripts/core/Campaign*.gd, escenas CampaignChapter31–35 y rutas en tests/campaign_operation_routes.gd. Godot 4.3 verificó las cinco victorias, las derrotas y los guardados reproducibles. Se corrigieron dos trayectos de prueba por visibilidad y alcance.
- C27 y C28 integrados en `de254ad9` y `187c88c3`. C30 pasó la escena (49019869633). C31–C35 publicados en `97e24645` (#1698).
- C36–C40. Transporte A06 de dos grupos, corredor M04, doble llave con A08, relevo costero con M05 y expediente con M08. Se amplió CampaignOperation con pasajeros estacionarios. Godot 4.3 pasó victorias y derrotas, las dos opciones de C36 y las tres de C40.
- C31–C35 pasaron escena y reanudación (49020195962). C36–C40 publicados en `1179a841` (#1699).
- C41–C45. Separación sin disparos, G16 con reserva finita, repliegue en G07, escolta naval en dos canales y cesión de fortaleza. Godot 4.3 pasó cinco victorias y derrotas. Se ajustó la resistencia de los submarinos para exigir una segunda intervención de la escolta.
- C29 y C30 integrados en `ff375557` y `157abdda`. C36–C40 pasaron la escena (49020472024). C41–C45 publicados en `e5a74953` (#1700).
- C46–C48. Redistribución eléctrica con elección de reconocimiento, cancelación de ofensiva y sincronización de siete nodos. CampaignMeridianOutcome deriva cinco indicadores de los primeros resultados y los muestra en el Acto V. Umbrales iniciales sujetos a calibración de juego.
- C31–C35 integrados en `f1a97b8d`. C41–C45 pasaron la escena (49020715182). C46–C48 publicados en `ba3f5604` (#1701).
- C49–C50. CampaignMeridianHolds usa un mapa 24×18 con objetivos en tres dominios. CampaignPriceOfPeace selecciona el mandato por los resultados archivados. Godot 4.3 reprodujo las victorias, derrotas y los tres finales mediante decisiones anteriores, incluyendo las tres composiciones de apoyo aéreo.
- C36–C40 integrados en `ccd27d8e` y C41–C45 en `6204049f`. C46–C48 pasaron su escena (49020970369). C49–C50 publicados en `8ec167fc` (#1702), con escena hasta el epílogo (49021341823) y APK de depuración (49021341843).
- Integración. CampaignChapter01–07 ahora regresan al capítulo correspondiente. StoryChapterMenu y StoryCampaignMap comparten el progreso del acto visible. La prueba campaign_journey reutiliza partidas de los tests jugables para enlazar C01–C29 con las escenas C30–C50 en el mismo perfil de QA.
- C46–C48 integrados en f34c94da y C49–C50 en 12687264. La ejecución [49022087813](https://github.com/edwinrodri12/Tarvoka/actions/runs/49022087813) de a51a10f4 recorrió C01–C50 en un perfil aislado y confirmó 23 familias, 9 perfiles y Armisticio. Muestra inicial del selector de 11 selecciones en 1222 ms en CI. APK ARM64 de depuración verificado con apksigner y las 50 escenas empaquetadas.
- Revisión de CampaignFieldBoard, CampaignFieldScreen, CampaignOperationScreen y StoryChapterMenu. Biomas visuales del juego, carreteras ocultas bajo niebla, cierre visible a 960 × 540 y reutilización del historial y de actos terminados. test_playable_campaign_c04 sustituye la expectativa obsoleta de que C50 seguía en diseño y exige C02–C50 bloqueados en un perfil nuevo.
- #1703, dfe3bb13. [C04](https://github.com/edwinrodri12/Tarvoka/actions/runs/49022652444) y [C01–C50](https://github.com/edwinrodri12/Tarvoka/actions/runs/49022652369) pasaron en Godot 4.3. El selector completó la misma muestra en 455 ms en CI. Las 21 escenas de C30–C50 mostraron el texto de cierre completo a 960 × 540. [APK de depuración](https://github.com/edwinrodri12/Tarvoka/actions/runs/49022652311) con 50 escenas, firma v1/v2/v3 y arquitectura arm64-v8a.
- Revisión de las capturas de C27 y C49. CampaignFieldBoard dibuja los rótulos tras las casillas vecinas y separa los puntos de vida de la letra de cada unidad en la vista general.
- #1704, ce643558. [Recorrido completo y capturas de los rótulos](https://github.com/edwinrodri12/Tarvoka/actions/runs/49023467162) verificados. En Android 14 emulado, con modo avión y wifi desactivado, el [APK arm64](https://github.com/edwinrodri12/Tarvoka/actions/runs/49023467152) abrió el inicio y el selector. SwiftShader avisó del límite de uniformes de SceneShaderGLES3 al arrancar. Se verificó por toques el reinicio, la reanudación, la respuesta de BasicAI, la victoria de C01 y el regreso con C02 disponible. La ruta inicial de dos guardias perdía una baliza. campaign_journey ahora despliega los tres y ejecuta BasicAI en los dos turnos rivales.
- #1705 conserva la solución de #1664 que oculta el tablero bajo los menús y añade la regresión de los atajos móviles sobre el acto II. Para evitar can_process fuera del árbol durante la entrada táctil, Main y las pantallas de campaña aplazan el cambio de escena hasta terminar de procesar el toque. C01 muestra el resultado en lugar del turno siguiente.
- **Tres misiones que se ganaban en el primer turno (25-dic).** C11, C18 y C41 tienen una edición nueva. Las partidas ya empezadas conservan la suya, con sus objetivos y sus textos.
  - C11: conservar el puente exige además que la ambulancia V2 llegue al pueblo. Se suma un lanzador propio y, desde la tercera ronda, un vehículo rival que está en el mapa desde el principio. Nadie dispara a la ambulancia. Inutilizar el puente sigue siendo el camino corto, con su consecuencia en C12.
  - C18: son dos drones, uno por el noreste y otro por el sureste. El segundo entra en la ciudad al acabar la quinta ronda.
  - C41: después de abrir la mesa, R frena a una tercera columna y V1 trae al enlace civil.
  - Victoria más corta conocida: ronda 2 en C11 y C41, y ronda 3 en C18.
- Punto de reanudación. C01–C50 implementados. Medir en Android físico el rendimiento y la precisión táctil de los mapas grandes, y calibrar dificultad y desenlaces con jugadores. Los tiempos del selector corresponden al entorno de CI.

## 8. Referencias de investigación (inspiración de principios, nunca copia)

- Nintendo, *Advance Wars 1+2*: accesibilidad, variedad de misión y comandante — https://www.nintendo.com/us/store/products/advance-wars-1-plus-2-re-boot-camp-switch/
- Nintendo, *Fire Emblem: Three Houses*: perspectiva y relaciones — https://www.nintendo.com/au/news-and-articles/fire-emblem-three-houses-101/
- Chucklefish, *Wargroove 2: Pocket Edition*: estructura de campañas y adaptación móvil — https://chucklefish.org/blog/wargroove-is-marching-onto-mobile-with-wargroove-2-pocket-edition/
- 11 bit studios, *This War of Mine*: consecuencias humanas y viabilidad comercial — https://11bitstudios.com/this-war-of-mine-surpasses-7-million-copies-sold/
- Sensor Tower, *State of Gaming 2026*: el mercado de estrategia móvil no garantiza demanda de una IP nueva — https://sensortower.com/press/press-release-sensor-tower-state-of-gaming-gaming-drove-52-billion-downloads-82b-iap-revenue-on-mobile-and-12b-premium-revenue-on-steam

**Decisión de alcance:** *La Red de Meridian* es propiedad narrativa original de TARVOKA; las 50 sinopsis orientan las escenas descritas en el registro de implementación. Mantener independientes los sistemas de juego compartidos y las características exclusivas de campaña.
