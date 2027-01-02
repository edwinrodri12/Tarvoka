# TARVOKA · Evolución y poderes

Rama [feat/command-evolution-43](https://github.com/edwinrodri12/Tarvoka/tree/feat/command-evolution-43), base de integración `ae2670e`. Esta hoja amplía [el registro del juego](REVISION_TARVOKA_43.tsv) y [la orden 1857](https://github.com/edwinrodri12/Tarvoka/issues/1857). Los resultados históricos de otras ramas conservan su alcance original.

**Actualización de integración.** Los resultados previos de esta hoja corresponden a la rama de origen. Consulta [el estado consolidado y las nuevas pruebas](CIERRE_INTEGRACION_43.md) para las capturas, la apertura de Evolución, la campaña y los pendientes.

## Activa en todo el juego de escaramuza (24-dic)

Petición de Edwin: incorporar al juego principal la economía, las evoluciones y los poderes. Desde ahora vienen **activados por defecto** en el ejército completo, Conquista, equipos, todos contra todos y mapas propios. El interruptor de Reglas de combate permite quitarlos. Las partidas guardadas sin ellos siguen igual. El Wi-Fi usa las mismas reglas. La campaña tiene los poderes, con la adaptación siguiente.

- **Conquista** usa las mismas proporciones sobre su renta: ciudad 80 → 120 → 176, con mejoras de 160 y 280 créditos (se amortizan en los mismos turnos que 500 y 875 sobre 250). Las demás instalaciones cuestan lo mismo, como las unidades.
- **Con varios mandos** cada uno tiene su propia recarga (`economy.commands.charge`, en turnos propios), usa el poder de su nación y solo alcanza a su ejército. Nadie mejora instalaciones ni unidades de un aliado.
- Lo que deja un mando derrotado vuelve a nivel I.
- **Campaña (24-dic).** Desde el capítulo 8, el líder de cada misión puede usar su poder una vez, a partir de la segunda ronda. Es una orden más de la misión: se guarda con las demás y las partidas anteriores se abren igual. No lo tienen los capítulos 1 a 7, que enseñan las órdenes, ni las treguas del 26 y el 41. La Confederación Solar no tiene tesorería en las misiones, así que su oro paga hasta 2 PV y el depósito de cada unidad. El rival no usa poderes. La mejora de instalaciones y unidades sigue solo en escaramuza, porque las misiones no tienen renta. Reglas en `CampaignPower.gd`; pruebas `test_campaign_power.gd` y `test_campaign_power_screen.gd`. Falta juego humano para valorar la dificultad.
- Prueba: `tests/test_evolution_everywhere.gd`; con `-- --compare` juega las mismas partidas sin evolución. En cinco partidas IA contra IA, las que acabaron lo hicieron en 48, 82 y 89 fases (62, 86 y sin terminar a las 160 sin evolución). Es una muestra pequeña y falta juego humano.

## Cómo jugar

En **Escaramuza → Reglas de combate**, elige ejército moderno, activa **Evolución y poderes de facción** y selecciona los bandos. **Mando → Evolución** permite invertir créditos y activar el poder con confirmación. La estrella del menú móvil indica que hay una activación disponible. Las partidas anteriores, la campaña y las partidas en red conservan sus reglas.

En **Territorio** puedes elegir una meta de 5, 10 o 20 puntos de señal. Para dar más tiempo a las mejoras y los poderes, elige 10 o 20. Cada relé propio concede un punto al cierre de la ronda moderna. [Pruebas y capturas](CIERRE_INTEGRACION_43.md).

![Centro de mando en una escaramuza con la Confederación Solar](qa/evolucion/mando.png)

### Experiencia de la unidad

| Rango | EXP | Efecto acumulado |
|---|---:|---|
| Recluta | 0 | Ataque I |
| Regular | 15 | Ataque II, +1 ATQ. El convoy gana +1 DEF |
| Veterano | 40 | Ataque III, +2 ATQ. El convoy añade +1 MOV |
| Élite | 80 | +1 DEF adicional |

Se usa el daño efectivo, también en contraataques. Cada PV vale 1 EXP, con límite de 10 por objetivo. Una baja suma 8. Cada edificio capturado por primera vez por esa unidad suma 6 y el vehículo logístico gana 4 por servicio efectivo. Los consumibles desaparecen al atacar. Los poderes no generan experiencia. Las cifras y ramas son parámetros de prueba para escaramuza local, pendientes de equilibrio. La detección, el transporte y la progresión persistente de campaña siguen fuera de este cálculo.

### Tecnología y edificios

Empieza sin haber movido ni actuado, sobre la instalación propia correspondiente o en una casilla ortogonal adyacente. El edificio debe tener el nivel de destino. La inversión descuenta créditos y consume la acción de la unidad y el uso del edificio durante ese turno. Conserva los PV, munición, combustible, dominio, objetivos y alcance.

- **II · Refuerzo** cuesta el 40 % del precio de compra y añade 1 DEF.
- **III · Ruptura** suma 2 ATQ y pierde el punto de blindaje anterior. Una unidad sin armas dispone de **Despliegue** con 2 MOV adicionales y el mismo coste defensivo.
- **III · Bastión** añade 2 DEF al nivel II y sacrifica 1 MOV. El nivel III cuesta el 65 % del precio de compra. Se redondea hacia arriba con mínimo de 75 créditos y la elección es permanente.

| Edificio | Coste II / III | Beneficios de II y III |
|---|---|---|
| Ciudad | 500 / 875 | La renta pasa de 250 a 375 y a 550 |
| Cuartel | 250 / 400 | Ingeniero, comando y médico, luego francotirador |
| Taller de blindados | 450 / 750 | De entrada, suministros y transporte. Luego vehículo de infantería y tanque |
| Depósito de artillería | 550 / 950 | Artillería autopropulsada y SAM, luego lanzacohetes |
| Centro de drones | 200 / 350 | FPV, luego munición merodeadora |
| Base aérea | 600 / 1000 | UCAV y caza, luego bombardero |
| Astillero | 650 / 1050 | Lancha misilera, corbeta y fragata, luego destructor y submarino |

La captura devuelve el edificio a I. Desde el 24-dic hay 33 unidades a la venta y tres retiradas (Rastreador, Asaltante y Rompedor), que siguen vivas en partidas guardadas. Quedan por decidir las familias consolidadas de campaña y si conviene unificar el centro de drones con la base aérea. Los niveles se comunican al modelo 3D sin revelar mejoras ocultas.

### Poderes

Primera carga al empezar el tercer turno propio. Tras la activación deben transcurrir cuatro turnos propios. El menú calcula el efecto antes de confirmar y rechaza las activaciones sin efecto. El daño directo solo afecta a blancos visibles y deja al menos 1 PV. La IA usa las mismas órdenes y requisitos. La banda de activación muestra el resultado y evita exponer datos privados del rival bajo niebla.

**Reajuste (24-dic).** Cifras actuales, en `CommanderPowers.FIGURES`:

| Líder | Poder | Duelos IA contra IA, 112 por líder |
|---|---|---:|
| Dominio Turquesa | Segundo movimiento; todo el ejército recupera 2 PV | 56 % |
| Sindicato Violeta | Los enemigos visibles pierden 1 PV y no contraatacan | 56 % |
| Unión Verde | Recupera 4 PV | 52 % |
| Alianza del Norte | Reabastece a todos y recupera 2 PV | 52 % |
| Pacto Escarlata | Tres unidades vuelven a atacar; todo el ejército recupera 2 PV | 48 % |
| Orden Ónix | 4 de daño a un enemigo | 46 % |
| Legión Ámbar | 2 de daño a tres enemigos | 45 % |
| Confederación Solar | 300 créditos | 45 % |

- 448 partidas en cuatro mapas de 16 × 12, con los 300 créditos de quien responde; quien empieza obtiene el 57 %. El margen es de unos cinco puntos por líder. Son partidas entre ordenadores: falta el juego humano, sobre todo con Turquesa, que en manos de una persona puede rendir más.
- Con 28 partidas por líder, como en la medida anterior, los resultados cambiaban hasta 45 puntos de una tanda a otra. Aquellas cifras no servían.
- La IA usa ahora la Segunda marea al final del turno, cuando ya ha movido a todos (`BasicAI._last_order`). Antes la gastaba a mitad del turno.
- **Primer turno.** En un duelo, quien empieza da 3 órdenes y quien responde recibe 300 créditos más. En 90 duelos sin poderes, quien empieza obtiene el 50 % de los puntos (75 % sin ninguna medida, 44 % si solo quien empieza tuviera el límite de órdenes). Los equipos y el todos contra todos no llevan créditos de compensación, y las medidas del 2 de enero no la piden. En 64 partidas de 2 contra 2, el equipo que empieza obtiene el 51 % (±1). En 40 de todos contra todos con cuatro mandos, el reparto de la riqueza por orden de turno es 25,4 / 24,4 / 25,2 / 25,0 % (±0,5); el primero y el tercero acaban en cabeza más veces (15 y 15, frente a 2 y 8), pero por márgenes pequeños. Son 14 rondas entre ordenadores, sin niebla, y ninguna llegó al final. En 3 contra 3 y 4 contra 4, 60 partidas cada uno, quien empieza obtiene el 51 % (±1) y el 50 %.
- **Todos contra todos con 6 y 8.** Las bases iban en fila por los bordes y las del centro tenían un rival a cada lado, a 9 o 10 casillas: con 6 mandos, un puesto acababa con el 10 % de la riqueza y otro con el 22 %; con 8, entre el 8,7 y el 16,6 %. Ahora forman un anillo (`ConquestLayout._ring`), con los dos vecinos de cada uno a distancia parecida. En 30 partidas nuevas de cada uno: de 14,8 a 18,3 % con 6 (lo justo es 16,7) y de 11,0 a 14,3 % con 8 (lo justo es 12,5). Son 12 rondas entre ordenadores. Las partidas guardadas conservan sus bases.
- **Relés sin Conquista (2-ene).** En 10 × 8, quien empieza llega antes a los relés y ganaba el 73 % con Soldado, el 72 % con Veterano y el 66 % con Estratega (40 a 80 partidas cada uno). Ni más créditos ni menos órdenes lo cambiaban. Quien responde parte ahora con 2 de señal si la meta es 5, 3 si es 10 y 9 si es 20 (`OpeningBalance.reply_signal`). En 352 partidas nuevas, quien empieza gana el 43, 45 y 46 % con Soldado, el 63 % con Veterano (40 partidas) y el 53 % con Estratega (32). En 16 × 12 y 24 × 18 no se toca: entre el 40 y el 55 %.
- **Sin corregir.** Conquista con relés: quien empieza gana entre el 15 y el 78 % según tamaño, nivel y créditos de compensación, y 100 créditos voltean el resultado, así que no hay una compensación fiable medida entre ordenadores. Sin relés ni Conquista, en 10 × 8 gana el 75 % con Soldado, el 31 % con Veterano y el 46 % con Estratega: depende de cómo se juega, no de la regla.
- Las misiones guardadas con las cifras anteriores se reproducen con ellas (órdenes `power` y `power2`; las nuevas usan `power3`).

![Prueba OpenGL de las ocho tarjetas con la descripción de cada poder](qa/evolucion/poderes.png)

## Auditoría y verificación

| Área | Estado y evidencia |
|---|---|
| Dependencias | Probado correctamente en el análisis estático. 772 fuentes, 60 escenas y 2623 referencias literales únicas por archivo. 684 rutas alcanzables desde el arranque y los capítulos. Cero rutas literales ausentes, capítulos faltantes o dependencias alcanzables excluidas. Las cargas calculadas en ejecución necesitan pruebas específicas. |
| Unidades | Probado correctamente en Godot 4.3. Las 32 clases admiten II y 64 elecciones de III en total. Se probaron XP, bajas, contraataques, logística, recaptura, economía, IA y rechazo de datos alterados. |
| Edificios | Probado correctamente en ambas facciones. Siete tipos, tres niveles, 42 comprobaciones OpenGL sobre representación visible y oculta. Validación artística en móvil pendiente. |
| Comandantes | Probado correctamente en ambos bandos, con recarga, objetivos, visibilidad y guardado. El doble disparo de Escarlata requiere un disparo previo real. La interfaz probó una activación solar, su pista musical y el retorno al tema de combate. |
| Interfaz | Probado el flujo de elección, cancelación, cambio de pestaña, doble toque, guardado y retorno a reglas clásicas. La primera ejecución reveló una llamada de desplazamiento sobre un control desmontado. Se añadió una comprobación de vigencia. En pantalla baja se liberó espacio para el mapa sin reducir los controles de 48 px. |
| IA y equilibrio | Revisado con defectos. Al desplegar, la IA ahora disputa relés antes de gastar todas las órdenes en ciudades. Los resultados dependen mucho del mapa. Ninguna de las dos configuraciones queda certificada como equilibrada. |
| Niebla | Revisado con defectos en esta rama. A07 no alcanza (7,3) bajo niebla y una ciudad propia aislada carece de visión. Con el parche de código y pruebas `e2d5fed` de [#1858](https://github.com/edwinrodri12/Tarvoka/pull/1858) en copia aislada pasaron 1164 comprobaciones, la sonda, las pruebas de poderes y ocho partidas. Se corrigió el caso de prueba cuyo supuesto enemigo oculto estaba junto a una base. El parche sigue en revisión independiente. |
| Arte y rendimiento | Revisado con defectos. El atlas muestra cinco pares de roles con coincidencias exactas en alguna facción. Baluarte y Tanque coinciden en las ocho. Pendiente contrastar los cambios de #1858 y #1859, biomas, animación, dirección y pausas al seleccionar o mover en hardware Android. |
| Campaña | Pendiente de validación integral. Están las 50 escenas. Conservar los resultados previos de cada capítulo. Falta repetir el recorrido continuo, desbloqueos, guardados y final con la rama consolidada. |
| Multijugador y comunidad | Pendiente de validación externa. El modo local no introduce poderes en el protocolo. Los prototipos de red y Workshop siguen excluidos del APK. Consultar las pruebas de laboratorio anteriores antes de activar servicios públicos. |
| Android y comercialización | Pendiente de dispositivo, rendimiento, suspensión, instalación y recuperación, firma de distribución, AAB, privacidad, licencias, traducciones y validación de requisitos vigentes de tienda. No se acredita aptitud comercial. |

### Partidas de IA reproducibles

Se cruzaron cuatro parejas de facciones con cuatro escenarios, ambos órdenes de elección de facción y ambos iniciadores. La niebla estaba activa en los mapas 1 y 3. Los controles sin poderes repiten configuraciones equivalentes porque la identidad allí es cosmética. Son casos deterministas, no una muestra de jugadores.

| Escenario | Victorias del iniciador con Evolución / 16 | Sin Evolución / 16 |
|---|---:|---:|
| Campo abierto | 0 | 16 |
| Bosque | 4 | 0 |
| Puentes | 16 | 0 |
| Costa | 0 | 0 |
| Total | 20 / 64 | 16 / 64 |

En el [registro por partida](qa/evolucion/partidas.tsv) las 128 partidas de territorio alcanzaron victoria. En las 64 con Evolución hubo 96 activaciones, 268 mejoras de edificios y 20 de unidades. En eliminación se jugaron ocho casos adicionales con 55 activaciones y 99 mejoras de unidades. Cinco terminaron y tres alcanzaron el límite de 50 turnos individuales sin vencedor. Se guardó y restauró el estado tras cada fase comparando igualdad completa.

**Seguimiento completado.** Las ocho partidas de eliminación terminaron en la integración. El [registro posterior](CIERRE_INTEGRACION_43.md) conserva los tiempos, la iniciativa por mapa y los resultados del cruce con niebla.

### Reproducción

Con el proyecto importado en Godot 4.3 y el ejecutable disponible como `godot`, desde la raíz del repositorio, usar un perfil de QA aislado para la interfaz.

```sh
python3 tools/qa/audit_playable_graph.py
python3 tools/run_isolated_godot_qa.py --godot "$(command -v godot)" tests/test_unit_evolution.gd tests/test_commander_powers.gd tests/test_facility_progression.gd
python3 tools/run_isolated_godot_qa.py --godot "$(command -v godot)" --renderer gl_compatibility --timeout 180 tests/test_evolution_ui.gd tests/test_commander_flash.gd tests/test_all_facility_tiers.gd tests/test_skirmish_generate_flow.gd
godot --headless --script tests/test_evolution_matches.gd -- --sweep
godot --headless --script tests/test_evolution_matches.gd -- --sweep --baseline
godot --headless --script tests/test_evolution_matches.gd -- --elimination
python3 tools/qa/probe_catalog_duplicates.py
godot --headless --script tools/qa/probe_fog_orders.gd
```

## Compilación de pruebas ARM64

- `TARVOKA-Evolucion-05b8059-ARM64-QA.apk`, 168 817 607 bytes. SHA-256 `2431369b37746071a4404ab510b5712d60efe49635c62b4a4cbd1390e520057b`. [Recibo del verificador](qa/evolucion/android.json).
- Fuente `05b80592ca7cf474967f8937e620034458d94a25`. Se exportó una copia aislada como **TARVOKA Evolución** con paquete `com.edwinrodri12.tarvoka.playableqa.evolution`, 0.1.0 (1), SDK 21–34 (mínimo y objetivo), pantalla horizontal y firma temporal de laboratorio. Es independiente de las partidas de la versión QA previa.
- Verificación con `tools/verify_android_16k_lab.sh` y `tools/verify_android_trial.py --evolution`. Firmas v1, v2 y v3 válidas. El verificador avisa de entradas META-INF fuera de la firma v1. Sin permisos ni modo depuración. Alineación ZIP y ELF ARM64 de 16 KiB en ambas bibliotecas, CRC del archivo correcto. Sin dispositivo.
- El paquete incluye 650 parejas de scripts compilados y remapeos, entre ellos los siete componentes nuevos o modificados de progresión y mando revisados en el archivo. Se verificaron las 50 escenas, las 43 pistas y 67 efectos. [Pruebas de Godot](qa/evolucion/pruebas.tsv).
- Entrega en el espacio compartido. GitHub autorizó el envío de código. El servidor de archivos de versiones rechazó los adjuntos con HTTP 401. No se publicó la compilación.
