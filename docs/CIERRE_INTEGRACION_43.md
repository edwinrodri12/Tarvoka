# TARVOKA · Consolidación de la rama jugable 4.3

La [rama jugable](https://github.com/edwinrodri12/Tarvoka/tree/integration/qa-playable-43-b24c4c4) avanzó desde `ae2670e`. Tras el corte `07e6f70` se añadieron metas de señal, mejoras en la confirmación y el marcador de batalla, y encuadre del despliegue con niebla. No se generó una aplicación nueva. Los APK anteriores no contienen este conjunto.

[Orden 1857](https://github.com/edwinrodri12/Tarvoka/issues/1857) · [Registro](REVISION_TARVOKA_43.tsv) · [Pruebas de Godot](qa/integracion/pruebas.tsv) · [Partidas](qa/integracion/partidas.tsv) · [Laboratorio](qa/integracion/laboratorio.txt) · [Dependencias](qa/integracion/recursos.json)

## Escaramuza y poderes · seguimiento

En **Escaramuza → Territorio**, se puede elegir una meta de **5, 10 o 20 puntos de señal**. La predeterminada sigue en 5. El objetivo se conserva en el guardado manual y automático. En Eliminación el selector desaparece. El [diálogo de inicio](qa/integracion/meta20.png) muestra la meta y las reglas antes de reemplazar el autoguardado. El marcador de 2D y 3D cede su espacio a una alerta si falla la escritura. El radar explica cuándo se puntúa y muestra también al rival.

| Meta | Partidas completas | Ambos activaron poderes | Activaciones | Ganó quien abrió | Victorias de apertura por mapa 0 / 1 / 2 / 3 |
|---|---:|---:|---:|---:|---|
| 5 | 128 | 64 | 152 | 64 | 0 / 8 / 32 / 24 |
| 10 | 128 | 128 | 326 | 67 | 0 / 28 / 15 / 24 |
| 20 | 128 | 128 | 568 | 67 | 6 / 28 / 13 / 20 |

[384 partidas emparejadas](qa/integracion/metas.tsv) con la misma IA, cuatro mapas, los dos iniciadores, con y sin niebla. Las columnas de poderes cuentan activaciones por bando. Se restauró el guardado en cada fase. Las 128 partidas de meta 5 replicaron ganador y duración del primer cruce. La ampliación aporta 256 configuraciones adicionales. Para ver los poderes en acción conviene elegir 10 o 20. Todavía hay diferencias según mapa e iniciativa.

En el mapa 0 el explorador ocupó el único relé al alcance del tanque. En el 2 el primer bando alcanzó tres relés y el segundo gastó dos órdenes en eliminar al explorador. Tres variantes experimentales en copias locales dieron 88, 102 y 110 victorias de apertura sobre 128 respectivamente al priorizar destinos escasos y probar distintos momentos para disputar una señal. Se descartaron por aumentar la ventaja de salida. No se cambió la IA en este seguimiento.

### Cámara de despliegue

[Antes](qa/integracion/objetivo_antes.png) · [Después](qa/integracion/objetivo_3d.png) · [Pruebas del seguimiento](qa/integracion/seguimiento.tsv)

La vista 3D de apertura con niebla en mapas grandes encuadra la formación aliada. Solo intervienen los efectivos propios vivos. La vista de mapa completo sigue disponible y al salir recupera el encuadre. Se retiró el acceso inactivo a 3D que aparecía dentro de la propia vista 3D. Se verificaron 96 centros proyectados, cuatro proporciones, ambos bandos y mapas de 24 × 18 y 40 × 30. Las capturas comparan la misma semilla 12345 en Mesa a 960 × 540.

## Academia, producción y campaña

- **Academia táctica** abre desde Inicio. Ocho prácticas en un tablero independiente, con controles por casillas y captura de 20 puntos en dos turnos propios. Se comprobó que Atrás conserva la partida y los guardados. [Vista a 1520 × 720 con recorte asimétrico](qa/integracion/academia.png).
- **Producción aérea** enlaza los dos catálogos propios y muestra el saldo tras confirmar la compra. La base aérea y el centro de drones mantienen producción y reabastecimiento independientes. [Vista y prueba de los dos bandos](D1_CENTRO_DRONES.md).
- **Campaña** protege los checkpoints ilegibles con confirmación y comprueba que el archivo siga siendo el mismo al confirmar. El historial de radio muestra los mensajes ya recibidos. Pasaron las escenas C01–C08 y la reanudación de la campaña con 50 archivos. [Registro de campaña](CAMPANA_INTEGRACION_43.md).

El visor nativo incorpora las cuatro embarcaciones M03, M04, M07 y M08 con rotación, variantes y animación de hundimiento. El HAT-29 V14.15 figura como A05. [Capturas y resultados del visor](ATLAS_INTEGRACION_43.md#visor-naval-nativo).

## Cambios comprobados

| Área | Alcance y evidencia |
|---|---|
| Combate | En Escaramuza con ejército moderno se puede activar [Evolución y poderes](EVOLUCION_43.md). Se verificaron 32 clases, 64 opciones de especialización III, 7 tipos de instalación con tres niveles y los poderes de 8 bandos. Conquista por distritos conserva su propia economía. |
| Captura | Cada instalación exige 20 puntos. Una tropa sana aporta 10 al cerrar su fase y una herida aporta menos. La ciudad conserva el nivel y la renta hasta que cambia de dueño. La transferencia devuelve el nivel a I y otorga 6 EXP por unidad y sitio una sola vez en Evolución. La tropa de costa mantiene su posición en la orilla. El bloqueo naval, la retirada o la muerte interrumpen la captura. |
| Niebla | Las órdenes se planean con lo observable y se resuelven con el coste real de la ruta. Los edificios propios dan visión. Ver el agua sin ver la tropa que toma un muelle ya no revela su identidad. Se probaron ambos lados, bloqueo al producir una patrulla, retirada y restauración. |
| Interfaz | Catálogo sencillo de compra con barras de atributos. El comparador opcional conserva sus selecciones. La ficha enemiga respeta el nivel de información. Se revisaron puntos de captura, avisos de daño, desplazamiento táctil, confirmación, atrás y restauración. |
| 3D | El [catálogo](ATLAS_INTEGRACION_43.md) diferencia cinco variantes con equipo sobre el chasis compartido. En [3.968 comparaciones](qa/integracion/catalogo.txt) no quedaron duplicados por encima del umbral de similitud. La misma prueba de equipo cubre Arsenal y ambos perfiles de batalla. |
| Mapas | 81 mapas geográficos deterministas, 27 inicios ordinarios con bioma, paridad de terreno al guardar y compatibilidad TV1. |
| Rendimiento | Los modelos de 19 clases conservan su identidad entre reconstrucciones ([medidas](R1_R2_RENDIMIENTO.md)). Se descartan al cambiar visibilidad, daño, equipo, animación o jugador, y la infantería también al cambiar de casilla. Los controladores especializados conservan su reconstrucción. Se quitaron copias profundas redundantes en órdenes y niebla. Se probaron 11.520 comparaciones de movimiento y 16 casos de independencia de instantáneas. |
| Campaña | [C01–C50 y captura del epílogo](CAMPANA_INTEGRACION_43.md). Se verificaron las reglas de C01–29, la apertura de las escenas y el recorrido de C30–50 desde la interfaz. Tras reiniciar se conservaron los 50 archivos. La comprobación de las rutas alternativas cubre los tres finales. |
| Partidas y comunidad | [Resultados locales](ONLINE_INTEGRACION_43.md). PostgreSQL 17, 17 migraciones, 201 pruebas Python, TCP, cliente Godot, HTTP local y Workshop. La pantalla táctica requiere su servidor de prueba y un diario temporal. El lanzador verificó 11 intercambios y un reintento exacto. El servicio público continúa desactivado. |
| Guardado y distribución | Se comprobaron 40 combinaciones de recuperación, siete secuencias UTF-8 dañadas, preferencias atómicas y 115 pruebas de herramientas de preparación Android con archivos de prueba. Los validadores conservan el soporte del módulo de recursos instalable. |

## Resultados de IA del primer corte

Las 136 partidas terminaron sin adjudicar empates ni forzar ganadores. Se serializó y restauró el estado en cada fase. La matriz es determinista. Repetir los mismos escenarios variando bandos no estima la probabilidad de ganar en manos humanas.

| Reglas | Partidas | Ganó quien abrió | Ganó quien respondió |
|---|---:|---:|---:|
| Territorio moderno, control | 64 | 16 | 48 |
| Territorio con Evolución | 64 | 34 | 30 |
| Eliminación con Evolución | 8 | 4 | 4 |

En Evolución con apertura equilibrada ambos bandos disponen de su presupuesto inicial y hasta tres órdenes antes del primer ingreso. Se conservan el perfil clásico y los inicios sin límite. En la matriz de territorio anterior ganaba quien respondía en 44 de 64 partidas con Evolución. **Persiste un sesgo por mapa**. Quien abrió ganó 0, 2, 16 y 16 veces de 16 en los mapas 0, 1, 2 y 3 respectivamente. El ensayo inicial usa niebla en los mapas impares.

Se [repitieron los 64 emparejamientos con y sin niebla](qa/integracion/niebla.tsv). Los 128 terminaron, con 64 victorias para quien abre y 64 para quien responde. Este cruce reutiliza los casos de Evolución de la tabla. En 12 parejas cambió el ganador. Ambos bandos tuvieron 250 de renta en la primera ronda y mejoraron por primera vez en su segundo turno en los 128 casos. La diferencia aparece en los relés de la primera ronda.

| Mapa | Gana quien abre sin niebla | Con niebla | Primer marcador sin niebla | Con niebla |
|---|---:|---:|---:|---:|
| 0 | 0/16 | 0/16 | 0–2 | 0–2 |
| 1 | 6/16 | 2/16 | 1–0 | 1–1 |
| 2 | 16/16 | 16/16 | 3–1 | 3–1 |
| 3 | 8/16 | 16/16 | 1–1 | 2–0 |

Los mapas 0 y 2 acabaron en cuatro fases, antes de la primera carga del poder. El cruce deja localizada la diferencia sin modificar el objetivo de victoria, la recarga ni conceder ventajas artificiales.

En eliminación el umbral de seguimiento sigue en 50 fases. Seis partidas terminaron dentro del umbral. Las otras dos siguieron sin reinicio hasta las fases 58 y 63. La IA mantiene la orilla, busca contramedidas contra dominios observados y reserva el coste de la unidad antes de invertir en sus instalaciones. [Contadores por modo](qa/integracion/resultados.txt).

Se integraron los cambios compatibles de las solicitudes 1853–1856, 1858–1859, 1861–1863 y 1865. Se adaptaron las pruebas y la inversión de la 1866. El piloto trasladaba Rompedor al cuartel y eliminaba III. Se conservó la progresión de tres niveles, con Rompedor en blindados, ingeniero en cuartel II y asalto en III.

## Selección en batalla 3D

En mapas de 10 × 8, 24 × 18 y 40 × 30 con 8, 32 y 64 unidades se midieron pulsaciones reales en niebla. La vista comparte una sola consulta de movimiento y visión para los alcances. Conserva hasta cuatro conjuntos de mallas durante la misma escena y un cursor por escena. Los controles ocultos dejaron de calcular opciones de orden. Al confirmar un movimiento se invalida la caché y la vista vuelve a proyectar la niebla.

En el mapa de 64 unidades, la selección repetida tardó 7,4 ms de mediana y 12,5 ms en el percentil 95. Confirmar un movimiento todavía tardó 236 ms en esa corrida y construir las unidades ocupó 69 ms. Las cifras miden el trabajo síncrono de entrada en Mesa. [Muestras completas](qa/integracion/seleccion-3d.txt).

La reconstrucción comparte una consulta para visión activa y explorada, recompone una vez los controles de órdenes y conserva modelos compatibles de Guardias y antiaéreos G13. Se verificaron poses y materiales de Guardias, animación del G13 activo, ocultación y cambio de bando. Con 64 unidades en plantilla, se reutilizaron 31 de 32 modelos visibles con niebla y 63 de 64 con visión completa. Las corridas con autoguardado validan que el estado nuevo se puede volver a leer tras una orden.

La vegetación y el relieve comparten las alturas de los vértices que utilizan varias veces en la misma reconstrucción. Una comparación en nueve biomas, dos calidades y dos perfiles de visión comprobó que se conservan las matrices de vértices, las transformaciones de las instancias y las alturas de contacto. En 16 pares de 40 × 30, la mediana de CPU de la decoración aislada pasó de 99,7 a 50,9 ms. Las muestras con visión completa siguen mostrando un coste alto al confirmar órdenes.

## Confirmaciones y navegación

La confirmación incrustada atenúa la pantalla de fondo y elimina la capa al cerrar. En campaña, Atrás cancela primero el diálogo o la orden preparada. Desde una misión sin pendientes regresa a capítulos. Se abrió C01–C50 y se verificó el retorno de C50 y el guardado de C01 al cancelar. [Recorrido y captura](CAMPANA_INTEGRACION_43.md).

## Recorrido y reproducción

Godot 4.3 estable en Linux con OpenGL de Mesa. Se confirmaron órdenes en L para las 32 clases y se procesaron 200 fotogramas por clase a paso fijo. El modo de muestreo fuerza un dibujo durante el desplazamiento de cada unidad. De 1.253 muestras de movimiento, 19 superaron 35° de diferencia instantánea, dentro de la tolerancia del ensayo para giros. Se comprobó la llegada a cada destino. No es una medición de FPS de teléfono.

[Mediciones por clase](qa/integracion/recorrido.txt) · [Tanque](qa/integracion/tank.png) · [Caza](qa/integracion/fighter.png) · [Patrullera](qa/integracion/patrol.png). El escenario de prueba tiene terreno simplificado deliberadamente para aislar el recorrido.

Desde la raíz del proyecto importado, con Godot 4.3 y una pantalla GL para las pruebas visuales, ejecutar lo siguiente.

```sh
for goal in "" --signal-10 --signal-20; do
  godot --headless -s tests/test_evolution_matches.gd -- --sweep --telemetry $goal
  godot --headless -s tests/test_evolution_matches.gd -- --sweep --telemetry --invert-fog $goal
done
godot --headless -s tests/test_fog_deployment_frame.gd
godot --headless -s tests/test_evolution_matches.gd -- --baseline --sweep
godot --headless -s tests/test_evolution_matches.gd -- --elimination --follow-through
python3 tools/qa_campaign_continuous.py --godot "$(command -v godot)" --timeout 600
python3 tools/run_isolated_godot_qa.py --godot "$(command -v godot)" --renderer gl_compatibility --timeout 500 tests/test_r1_graphics_options.gd tests/test_live_unit_transfer.gd tests/test_all_facility_tiers.gd
python3 tools/qa/probe_catalog_duplicates.py --require-distinct
python3 tools/qa/audit_playable_graph.py
profile="$(mktemp -d)"
mkdir -p "$profile/data" "$profile/frames"
TARVOKA_QA_PROFILE="$profile" XDG_DATA_HOME="$profile/data" TARVOKA_SIGNAL_CAPTURE="$profile/meta.png" TARVOKA_SCORE_CAPTURE="$profile/batalla.png" godot --rendering-method gl_compatibility --disable-vsync --audio-driver Dummy -s tests/test_signal_targets.gd
TARVOKA_QA_PROFILE="$profile" XDG_DATA_HOME="$profile/data" TARVOKA_MOVEMENT_QA_DIR="$profile/frames" godot --rendering-method gl_compatibility --disable-vsync --disable-render-loop --fixed-fps 60 --audio-driver Dummy --resolution 1280x720 -s tests/test_r2_move_heading_real_orders.gd -- --sample-gl
```

## Reanudación

1. Separar el coste del autoguardado y el de la reconstrucción tras una orden en `tests/test_live_range_selection.gd`. Usar `--measure-autosave` y `--open-vision` como variantes. Medir los beneficios de conservar la decoración pública estática con el mismo terreno y nivel de detalle, usando las [muestras síncronas y recuentos de reutilización](qa/integracion/seleccion-3d.txt). Comprobar poses, rutas, alturas de contacto y cambios de niebla.
2. En IA, comparar respuestas que protejan al explorador y eviten ceder dos relés en el primer intercambio. Medir por mapa, lado y niebla frente a `metas.tsv`. Descartar ajustes condicionados al identificador del escenario.
3. En Android físico medir tiempo de selección, primer movimiento, pausas, memoria, suspensión y retorno en perfiles normal y ahorro. Revisar las tres capturas de referencia y los nueve biomas. No hay certificación de rendimiento del S23 Ultra.
4. Mantener fuera de la distribución los pilotos de red y Workshop hasta validar identidad, reconexión entre dispositivos, moderación, despliegue y privacidad. Seguir el [registro integral](REVISION_TARVOKA_43.tsv) para licencias, traducción y publicación. La firma y la aceptación de tienda siguen pendientes.
