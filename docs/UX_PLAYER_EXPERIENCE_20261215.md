# TARVOKA — Entrega UX / campaña / academia táctica (2026-12-15)

## Identidad y estado

- Rama de trabajo: `ux/player-experience-20261215`.
- Base exacta: `integration/qa-playable-43-b24c4c4`, SHA `9e48d969a1fb2a6cad1dc5582354b7ca14fb4e3d`.
- Último cambio funcional de la primera entrega: `f24b0796967bb26124ff9e540aa73808f9cc1024`. La segunda entrega se documenta al final.
- Implementación persistida en GitHub, revisada estáticamente. **No compilada ni ejecutada con Godot en esta sesión.** No fusionar sin validar. No APK, publicación ni aprobación comercial.
- Evidencia anterior: [REVISION_INTEGRAL_43.md](REVISION_INTEGRAL_43.md) y [REVISION_TARVOKA_43.tsv](REVISION_TARVOKA_43.tsv). Sus resultados no se transfieren automáticamente al nuevo código.
- Las ramas `campaign/android-story-navigation-20261212` y `campaign/meridian-release-qa-20261212` ya son ancestros de la base. La rama paralela `fix/campaign-3d-gestures-weather-20261215` divergía (22 commits propios / 25 de la integración; cabeza observada b7d2abed5068640ac648fd8f145066a106ccfa50). Reconciliar particularmente SettingsHomeScreen y navegación; no reemplazar sus cambios de cámara, clima o framebuffer.

## Implementación

| Área | Cambio |
|---|---|
| Academia | OrderPractice conserva el tablero real de entrenamiento y amplía una lección a ocho. |
| Movimiento | Selección, recorrido, coste, confirmación, cancelación y puentes. |
| Combate | Movimiento previo, ataque legal, daño real y contraataque. |
| Niebla | Contacto inicialmente oculto y revelación al explorar. |
| Economía | Ocupación, captura al cierre, ingresos al turno siguiente y producción pagada. |
| Logística | Reposición de munición y combustible usando una instalación aliada. |
| Transporte | Embarque, desplazamiento y desembarque con CampaignTransport, exclusivamente ejercicio de campaña. |
| Apoyo | Escucha e interferencia del G15 mediante CampaignContractsMission, con acción por ronda y cargas reales. |
| Navegación | Entrada existente Ajustes/Controles identificada como academia. Retroceso, avance desbloqueado, repaso y reinicio. |
| Seguridad | Sesiones desechables, sin IA general ni autoguardado; no se altera la campaña real. |
| Fichas C01–13 | Siete correcciones de objetivos: C04,08,09,10,11,12,13. |
| Fichas C14–29 | Quince correcciones contrastadas con sus reglas; C19 conservado. |
| Fichas C30–50 | Se muestra el límite de rondas de cada definición real, además del objetivo compartido. |
| Pruebas | Nuevo test_tactical_academy y ampliación de test_story_map_touch para 50 fichas, sin desbloquear capítulos. |

Decisiones reversibles de UX: secuencia de ocho prácticas; progreso de academia solo durante la visita; turno rival vacío en la lección de economía; transporte explícitamente de campaña; G15 como ejemplo de apoyo (no equivale a poderes de comandante ni a catálogo completo de habilidades). Mantener la distinción entre facción narrativa de coalición y facción técnica de C49/C50. No se modifican los valores económicos, victorias, desbloqueos, guiones, decisiones narrativas ni balance del juego.

## Archivos y commits de referencia

- `scripts/ui/OrderPractice.gd`: eea72ec, 82fe0c1, 21250a9, 1930e7e.
- `scripts/ui/SettingsHomeScreen.gd`, `scripts/ui/HomeMenu.gd`: e8ccc18, 2a6237e, 6843d58, f69f747 (consultar historial completo para el reparto exacto).
- `scripts/ui/StoryChapterMenu.gd`: 5098198, 68f06e5.
- `scripts/core/CampaignScenarioCatalog.gd`: 61cd9b8, 1a101d8 (solo presentación del objetivo/límite, no lógica).
- `tests/test_tactical_academy.gd`: 81f3872, 95c6159, 4257a23, f24b079 (consultar historial de archivo).
- `tests/test_story_map_touch.gd`: c22f49a.

## Puerta de integración para Codex

1. Recuperar rama de integración actual y comparar contra esta rama. Revisar cambios concurrentes y aplicar con resolución manual si procede. No reemplazar archivos enteros de otros frentes.
2. Preparar importaciones/recursos como en la revisión integral anterior (Godot 4.3, artefactos generados de atlas y SFX si faltan).
3. Desde el directorio del proyecto, ejecutar:

```bash
godot --headless --editor --import --quit
xvfb-run -a python3 tools/run_isolated_godot_qa.py \
  --godot godot --renderer gl_compatibility --timeout 390 \
  tests/test_order_practice.gd \
  tests/test_tactical_academy.gd \
  tests/test_story_map_touch.gd \
  tests/test_mobile_safe_menu_content.gd \
  tests/test_official_brand_menus.gd
```

El ejecutor aísla los perfiles. Registrar SHA, salida y capturas. Corregir errores de importación/GDScript o aserciones antes de declarar estas funciones probadas. El nuevo test recorre órdenes y acciones reales, pero sus pulsaciones de tablero usan la ruta de celda directa; complementar con interacción táctil física/sintética de las ocho lecciones. Revisar específicamente selección tras movimiento, contraataque, ocupación/ingreso, instalación de producción, reposición, carga/desembarco, dos acciones G15 en rondas distintas, cancelación y ausencia de escritura de partidas.

4. Validación visual por pantalla, con los tamaños de teléfono y tableta admitidos por el juego: abrir menú principal, selector de actos/50 capítulos, prólogo, facciones, comandantes, mapas, arsenal, HUD, radar, producción, victoria, derrota, estadísticas, guardado, ajustes y las ocho lecciones. Comprobar objetivo largo de C30/C50, scroll, ancho de botones (mínimo de altura local 48 en la academia), contraste, textos españoles completos y regreso sin pérdida de partida. Registrar capturas del antes/después y no confundir una prueba de geometría con aprobación artística.
5. Repetir pruebas existentes de 50 capítulos, decisiones y desenlaces, después de integrar las ramas de equilibrio y 3D. No cambiar plazos o IA para resolver errores de presentación.
6. Verificar Android y tableta reales cuando haya infraestructura. Los bloqueos de publicación Android registrados en la auditoría anterior y el frente online no son resueltos por esta rama.

## Pendientes de experiencia del jugador

- Validar jugablemente ocho prácticas, incluidas las interacciones de selección y restablecimiento; decidir mejoras de usabilidad con evidencia visual.
- Auditar diálogos, ritmo, personajes, escenas intermedias y finales con recorridos humanos completos, por rutas alternativas; no basta cargar las 50 escenas.
- Evaluar HUD/radar, arsenal y gestión, estadísticas de victoria/derrota, guardado y recuperación bajo interacción real.
- Completar accesibilidad: navegación accesible, lectura, contraste, tamaño adaptable, ausencia de dependencia exclusiva del color, traducciones y controles táctiles. No se declara conformidad.
- Validar todas las combinaciones de resolución/orientación soportadas; definir accesos rápidos a la academia y persistencia del progreso solo si la experiencia lo justifica.
- Ampliar prácticas específicas de reparaciones, terreno avanzado y demás habilidades realmente implementadas. No inventar poderes.
- Coordinar UI de salas y reconexión con el frente multijugador; conservar estado honesto de funciones no disponibles.

**Punto de reanudación:** ejecutar primero test_tactical_academy y corregir sus resultados; luego comprobar las 50 fichas con test_story_map_touch y capturas de academia en teléfono/tableta. Solo tras estas puertas considerar la integración.

## Segunda ejecución — continuidad, accesibilidad y guardados

Punto de partida de esta ejecución: `5ddffd2edf9846599c516dd5a3d59d6400711973`. Cabeza funcional verificada antes de actualizar este registro: `2d606b616fdd0681c95261ef53d02c65a06fcdf3`. Comparación remota: 26 commits nuevos respecto a la entrega anterior y 44 respecto a la integración (0 detrás).

### Cambios implementados

- **Acceso directo a Academia** en el menú principal. Se reutiliza el overlay Ajustes/Controles y su aislamiento de partida; se conservan los nombres de los controles previos para las pruebas de navegación. Las opciones posteriores se renumeran visualmente; revisar scripts OCR Android que puedan depender de numeración anterior.
- **Control por casillas opcional:** selección textual de columna y fila, descripción de terreno, contactos visibles, instalación y propiedad visible, alcance y coste. Las órdenes pasan por `TouchBoard.tap_tactical_cell` y conservan la confirmación real. No presenta contactos ocultos ni tesorería rival; no afirma soporte completo de lector de pantalla Android.
- **Orientación progresiva** en ocho lecciones: instrucciones con coordenadas y sin dependencia exclusiva del color, información de selección, estado de orden, mensajes de recuperación tras desplazamiento incorrecto y explicación de cada fase. Los controles alternativos se reinician al salir.
- **Mapa de práctica adaptable** a la altura real de su scroll, con cabecera redundante oculta en compacto; controles de 48 unidades lógicas y desplazamiento al foco. El tamaño de casilla puede ser muy pequeño en un viewport de prueba extremo; por ello se ofrece el control alternativo. Validar interacción y escala física en Android.
- **Selector de campaña:** símbolos y leyenda de estados, etiquetas de estado con ajuste de línea, anterior/siguiente deshabilitados en capítulos 1/50; los dossiers bloqueados siguen consultables y no se cambia el desbloqueo.
- **Briefing C01:** título ajustable y botón de comunicaciones antes de la transcripción, para poder cerrarla sin recorrer todo el diálogo.
- **Guardados:** distingue ranura vacía, archivo existente sin copia válida, copia recuperada y partida disponible. El mensaje importante se mantiene en modo compacto; confirmación enfoca cancelar inicialmente y cancelar devuelve el foco a la ranura. El reajuste de tamaño no vuelve a pedir confirmación ni roba foco. No escribe, borra ni repara archivos; conserva la autoridad y comparación del informe de SaveStore.
- **Escaramuza, facciones y arsenal:** los scrolls acompañan al control enfocado para navegación con teclado. No se cambian modelos, datos de arsenal ni balance.

### Pruebas nuevas/ampliadas (escritas, no ejecutadas aquí)

- `test_order_practice.gd`: entrada directa, limpieza, 780×360 / 915×412 / 1280×720 y toque de la fila inferior.
- `test_tactical_academy.gd`: control por coordenadas, previsión sin consumo, visibilidad de niebla, propiedad textual, instrucciones según fase y ocho prácticas.
- `test_story_map_touch.gd`: cuatro estados simbólicos, 200 pulsaciones en cuatro tamaños, navegación en extremos y fichas de los 50 capítulos.
- `test_saved_menu_status.gd`: nuevo test con perfil desechable, ranura vacía, inválida, recuperación válida, foco, cancelación, cambio de informe antes de confirmación y preservación de bytes.
- `test_mobile_safe_menu_content.gd`: entrada por Academia y geometría con insets asimétricos, regreso sin alterar partida.
- `test_official_brand_menus.gd`: flujo real de Academia, Back del sistema, radio desplegable y scroll al foco.

Archivos afectados en esta segunda ejecución (comparación remota):
- `scripts/ui/ArsenalHomeScreen.gd`
- `scripts/ui/FactionSelection.gd`
- `scripts/ui/HomeMenu.gd`
- `scripts/ui/Main.gd`
- `scripts/ui/OrderPractice.gd`
- `scripts/ui/SavedMatchesMenu.gd`
- `scripts/ui/SettingsHomeScreen.gd`
- `scripts/ui/SkirmishSetup.gd`
- `scripts/ui/StoryCampaignMap.gd`
- `scripts/ui/StoryChapterMenu.gd`
- `scripts/ui/StoryMissionBriefing.gd`
- `tests/test_mobile_safe_menu_content.gd`
- `tests/test_official_brand_menus.gd`
- `tests/test_order_practice.gd`
- `tests/test_saved_menu_status.gd`
- `tests/test_story_map_touch.gd`
- `tests/test_tactical_academy.gd`

### Verificación y coordinación

El conector GitHub permite leer, actualizar y verificar commits. El contenedor local no tiene Godot ni gdtoolkit y la consulta directa git ls-remote falló por DNS; no se pudo clonar ni ejecutar el juego allí. La revisión de código y persistencia no sustituye compilación, prueba táctil, ni aprobación visual. El estado previo de las pruebas de Codex corresponde a otro SHA.

Reconciliar especialmente `Main.gd`, `SettingsHomeScreen.gd`, `ArsenalHomeScreen.gd` y el selector con cambios paralelos antes de fusionar. Los nuevos cambios de Main son localizados (señal de academia, ruta de ajustes y feedback de carga). No modificar el trabajo del visor, del multijugador ni del equilibrio.

**Siguiente puerta:** ejecutar primero `test_tactical_academy.gd`, `test_order_practice.gd`, `test_saved_menu_status.gd`, `test_story_map_touch.gd`, `test_mobile_safe_menu_content.gd` y `test_official_brand_menus.gd` con el runner aislado existente, y corregir cualquier fallo. Revisar visualmente academia y guardados en teléfono/tableta; continuar luego HUD, radar, estadísticas, narrativa y demás habilidades. No declarar terminada ninguna de estas áreas sin evidencias.


## Tercera ejecución — HUD, radar, resultados y continuidad narrativa

Punto de partida: `e1ee9bc4ead03a74cc942c44bb98eeee51323ed9`. Cabeza funcional antes de este registro: `b3f99a4e48c770ba45d6c77f8e1ff6417d19c915`. 9 commits nuevos antes del registro. PR de revisión: [#1848](https://github.com/edwinrodri12/Tarvoka/pull/1848), mantener en borrador.

### Implementación y decisiones de UX

- HUD inmersivo (2D/3D compartido): munición y combustible reales de la unidad aliada seleccionada, sin inventar recursos de unidades antiguas. El resumen respeta la prioridad de servicios de campamento, utiliza una segunda línea ya existente y no agrega controles que tapen el tablero. Cuenta textual de unidades listas en fase activa; información ampliada de selección y órdenes en tooltips. No altera órdenes, confirmaciones ni navegación táctica.
- Radar: prioridades y alertas críticas identificadas por texto además del color; el resumen público se conserva dentro de la misión al ocultarse la cabecera en tamaños compactos. Scroll acompaña al foco y una nueva visita comienza arriba, mientras las actualizaciones de datos conservan la pestaña.
- Resultados: etiquetas explícitas de jugador/rival para ambos observadores, nombre del ganador incluso en derrota, colores de cifras aclarados hacia el texto del tema y explicación de los límites del balance histórico. No se crea un historial ficticio, ni se cambia la interpretación de victoria.
- Campaña: el controlador común `CampaignFieldScreen.gd` permite leer los mensajes ya recibidos del checkpoint, en orden, sin enumerar eventos futuros ni otros desenlaces; incorpora el cierre solo al ganar cuando existe. Se reinicia el panel al reiniciar una misión; el contenido se deriva del estado existente, sin escribir otro archivo. También muestra un aviso de orden no disponible y mantiene el foco dentro del scroll. Alcance: pantallas que heredan este controlador (comprobar C08–C50), no los controladores independientes C01–C07.
- La bitácora no modifica ni sustituye el guion, el registro narrativo, el desbloqueo, la recuperación ni las reglas de ninguna misión. No cambia el motor de cámara/clima/3D ni la música.

### Archivos y regresión

- `scripts/ui/CampaignFieldScreen.gd`
- `scripts/ui/ImmersiveBattleHud.gd`
- `scripts/ui/ObjectivesRadarPanel.gd`
- `scripts/ui/ResultsPanel.gd`
- `tests/test_campaign_communications.gd`
- `tests/test_mobile_safe_hud_geometry.gd`
- `tests/test_objectives_radar.gd`
- `tests/test_postbattle_results.gd`

Pruebas preparadas, no ejecutadas en esta sesión:
- `test_mobile_safe_hud_geometry.gd`: lectura de recursos de tanque e infantería, recurso agotado, ausencia en partidas antiguas y dato inválido.
- `test_objectives_radar.gd`: resumen público y scroll al foco, conserva pruebas de autoridad y no filtración de niebla.
- `test_postbattle_results.gd`: victoria y derrota desde ambos observadores, identificación textual y geometría previa.
- `test_campaign_communications.gd`: cronología, ausencia de eventos de otra ruta, cierre terminal, duplicados, consulta sin mutación y reproducción de un checkpoint real C21.

### Validación y punto de reanudación

La consulta remota confirmó que las primeras 23 ejecuciones de Actions del SHA `e1ee9bc` se encolaron; una de galería se canceló y las 22 restantes seguían en cola en la última consulta. No equivale a ninguna prueba superada. No hay ejecutable Godot/godot4/gdlint en el contenedor local. No incrementar el alcance de cambios no validados antes de corregir lo que arrojen las pruebas.

Ejecutar con el runner aislado existente (además de las seis pruebas de academia y menús de la segunda ejecución):

```bash
xvfb-run -a python3 tools/run_isolated_godot_qa.py --godot godot \
  --renderer gl_compatibility --timeout 390 \
  tests/test_mobile_safe_hud_geometry.gd \
  tests/test_objectives_radar.gd \
  tests/test_postbattle_results.gd \
  tests/test_full_battle_results.gd \
  tests/test_campaign_communications.gd
```

Revisar capturas del HUD con munición/fuel, servicio contextual y orden pendiente; radar en tamaños compactos y con niebla; resultados de eliminación y relés para ambos bandos; panel de radio en C08, C21 y una operación final con decisiones distintas. Confirmar que cerrar la bitácora, regresar al mapa y reanudar no cambia el checkpoint. Reconciliar los cambios paralelos en `CampaignFieldScreen.gd` e `ImmersiveBattleHud.gd`, especialmente cámara, gestos y 3D, antes de fusionar. La aprobación artística, lectura de los 50 capítulos, cinemáticas, interfaz online y accesibilidad integral permanecen pendientes.


## Cuarta ejecución — continuidad narrativa de los capítulos iniciales

Base: `7febac7e3dee844fcce7ffe96923d2cc18130cff`. Entrega agrupada en un único commit para reducir ejecuciones redundantes de CI.

- C01–C07: historial de radio plegable con los eventos ya registrados en el checkpoint. Reutiliza el mismo proyector de mensajes que C08–C50; el formato de C01 conserva el nombre del interlocutor. Al reiniciar se cierra el historial; al reanudar se deriva del guardado, sin agregar otro archivo ni leer ramas futuras. Los avisos transitorios que no constan en el checkpoint (p. ej. ataques en C06) no se presentan como historial persistente.
- C01: el contador de balizas verifica también el tipo de infantería aceptado por las reglas existentes.
- Prólogo: pausar o llegar al final deja el texto a plena opacidad; navegar entre páginas estando pausado no activa una transición. Repetir reactiva el reloj antes de presentar la primera página. No se altera el director musical ni la duración.
- Pruebas ampliadas: `test_campaign_communications.gd` (C01 con interlocutores y control plegable, C21 real); `test_campaign_prologue.gd` (lectura pausada, ciclo de suspensión y regreso).
- El job `152850759351` (ejecución `49630723243`, SHA `e1ee9bc`) terminó satisfactoriamente: importación Godot 4.3, HUD/órdenes 3D, hotseat/niebla/cámara y aviso de autoguardado. No certifica cambios posteriores ni pruebas nuevas. En el mismo SHA, la campaña C08+ (job `152850758776`) había superado importación y verificaciones C08–C16, C17 en ejecución. El SHA `7febac7` tenía 25 workflows en cola en la consulta inicial.

Validar el nuevo commit con los tests de esta sección y los de las tres entregas anteriores. Revisar los siete controladores con cambios paralelos antes de integrar. No se cambian decisiones, reglas, desbloqueos, archivos de audio ni cámara.

### Refuerzo de validación en esta misma ejecución

- El historial se reutiliza como un solo componente visual en los controladores C01–C50. En C01 se sitúa debajo de las acciones del tablero para evitar que desplegarlo desplace los botones tácticos; los demás mantienen sus controles fijos originales.
- Se añadió el job `player-experience` al workflow **existente** `isolated-local-qa.yml`. Usa el SHA explícito del PR, Godot 4.3, OpenGL bajo Xvfb, un perfil aislado por test y ocho recibos de finalización exactos. No cambia los cuatro tests de aislamiento originales ni sus verificaciones. Esta nueva configuración aún debe ejecutarse; no se ha certificado.
- En la última consulta, tres workflows del SHA anterior `e1ee9bc` concluyeron correctamente: HUD 3D (`49630723243`), información de edificios/producción (`49630723252`) y campaña C08+ (`49630723278`). No se extrapolan esos resultados al SHA actual.


### Incidencias de CI examinadas durante la cuarta ejecución

- **P0-07 (SHA `e1ee9bc`, [job 152850759814](https://github.com/edwinrodri12/Tarvoka/actions/runs/49630723177/job/152850759814)):** `test_landscape_command_results.gd:267` esperaba que un fallo de escritura modificara el volumen activo. `SfxMixerV1.set_level` exige explícitamente guardar antes de aplicar el cambio. Se corrigió la expectativa para comprobar el contrato vigente (valor activo, slider, ambiente y bytes anteriores intactos, aviso visible y reintento real tras retirar el bloqueo). Sin modificar el mezclador ni eliminar la comprobación de error. Pendiente de reejecución.
- **C04 render (SHA `e1ee9bc`, [job 152850759413](https://github.com/edwinrodri12/Tarvoka/actions/runs/49630723271/job/152850759413)):** la comprobación jugable terminó correctamente; la de render falló en `test_campaign_c04_render.gd:155`, donde exige `mission_motion_active` del convoy después de confirmar su desplazamiento. El objeto existe y su celda final pasa la comprobación inmediatamente anterior. Es un bloqueo de animación/presentación 3D pendiente de diagnóstico en `CampaignNativeBoard3D.gd` / `CampaignPublicProps3D.gd`; la primera entrega no modificaba esos archivos ni el controlador C04. No se alteró la prueba ni se declaró corregido. Coordinar con la rama 3D de gestos y clima, comprobando posición anterior, visibilidad, perfil de calidad y transición de escena.
- La rama sigue siendo candidata, no una entrega comercial. Ejecutar el nuevo job `player-experience`, repetir los fallos del SHA anterior sobre el SHA actualizado y revisar su evidencia antes de fusionar.

## Quinta ejecución — evidencia y validación de C01

Base: `9159172ef8466b6e6c2727eac070abf162b50315`. El [job 152850760189](https://github.com/edwinrodri12/Tarvoka/actions/runs/49630723260/job/152850760189) del SHA `e1ee9bc` emitió los dos recibos de jugabilidad y aislamiento C01, pero falló la revisión estricta por cientos de errores del almacenamiento de mallas del renderizador dummy (`mesh_get_surface_count`, parámetro m nulo). No se encontró una aserción de jugabilidad fallida en ese registro. El workflow ahora importa el proyecto y ejecuta la misma suite con OpenGL bajo Xvfb, un perfil aislado y recibos obligatorios; conserva la comprobación de errores. La nueva configuración debe validarse en CI, no se da por aprobada.

Se amplió `test_playable_campaign_ui.gd` para verificar el historial en la pantalla real de C01: abrir/cerrar sin escritura, recuperar texto al cargar, conservar el desenlace alcanzado y limpiar al reiniciar. No se altera el comportamiento 3D ni los guardados. La rama paralela de gestos/clima todavía diverge y toca los siete controladores de campaña y Main: reconciliar antes de integrar.

### Protección de checkpoints de campaña C08–C50

El controlador común vuelve a leer el informe del checkpoint al iniciar/reanudar. Si cambió después de mostrar la vista, actualiza el botón y exige una segunda acción. Los archivos existentes sin ninguna copia válida tienen un aviso y un diálogo independiente antes de iniciar de nuevo; cancelar no escribe. Si aparece una copia válida mientras el diálogo está abierto, la sustitución se rechaza. Se conserva el código de guardado, archivo de logros y reglas. La comprobación compara informes validados, no constituye un bloqueo de archivos frente a procesos externos concurrentes.

Se amplió la prueba jugable real C08 con un checkpoint inválido llegado tras la vista previa, cancelación sin escritura, reparación externa antes de confirmar y reanudación segura, conservando toda la ruta y las capturas originales. No ejecutada localmente. El fallo de UI quick smoke del SHA `e1ee9bc` (job `152850761411`) es la misma aserción de sonido ya corregida; no una nueva causa. El benchmark offline de IA de ese SHA también terminó correctamente, sin que ello valide la rama actual.

### Diagnóstico Android y refuerzo de recuperación

- [Job Android lifecycle 152850761431](https://github.com/edwinrodri12/Tarvoka/actions/runs/49630723289/job/152850761431), SHA `e1ee9bc`: las dos referencias nativas emitieron los recibos de movimientos y persistencia, pero el validador de referencia rechazó `select_a` por distancia respecto al ancla física medida previamente (924.5,270.5 px en 2280×1080, umbral estricto 70 px). No se llegó a certificar la APK ni ejecutar las pruebas de emulador dependientes. Se amplió el mensaje de error con coordenadas reales generadas, ancla y distancia; **no** se modifica umbral, geometría ni autoridad. Siguiente paso: usar esa evidencia para cotejar cámara y framebuffer con el equipo Android/3D, y no actualizar el ancla sin medición independiente en dispositivo.
- El diálogo de recuperación enfoca Cancelar por seguridad. La regresión C08 ahora incluye también una confirmación sin solicitud (no escribe) y la aceptación legítima de un checkpoint ilegible. El escenario de reparación externa sigue verificándose después con otra pantalla. El codec usa JSON.parse de instancia y rechaza el archivo inválido sin suprimir errores de CI.
- Los workflows de C06 (`49630723320`) y C07 (`49630723265`) del SHA anterior terminaron correctamente. La ejecución del nuevo job específico de experiencia aún no ha entregado resultado en la consulta actual.


## Sexta ejecución — autoridad de la academia y revisión de validaciones

Base: `d0ffc3b0bdb9d9d180079e60ef5bd4160c94e96b`. El ejercicio final (G15/C21) antes permitía que una orden normal de TouchBoard alterara su proyección y obligara a reiniciar. Ahora `PracticeTouchBoard.gd` limita esa lección a seleccionar el especialista, conserva la selección tras tocar otra casilla y rechaza incluso una confirmación directa de movimiento. El botón sigue usando `CampaignContractsMission.act`; no se modifica el motor, sus órdenes ni el capítulo real. La vista clásica consulta `legal_action_hints` (mismo resultado para el tablero ordinario), y el control por casillas comparte esa restricción. La visión del control textual se obtiene en una sola consulta pública. La regresión de academia verifica toques repetidos, entrada alternativa, confirmación directa, ausencia de alcance ficticio y retorno a las órdenes normales en el repaso.

El SHA `e1ee9bc` alcanzó diez workflows exitosos, incluidos APK debug y contrato narrativo; los resultados no certifican los cambios posteriores. El job dedicado del SHA `d0ffc3b0bdb9d9d180079e60ef5bd4160c94e96b` aún estaba en cola. Mantener la rama independiente hasta ejecutar las pruebas nuevas. La modificación común de TouchBoard es de una línea funcional y debe reconciliarse con otras ramas de combate/3D.

### Diagnóstico del contrato de resolución 3D

El [job de reglas 152850762749](https://github.com/edwinrodri12/Tarvoka/actions/runs/49630724138/job/152850762749) del SHA `e1ee9bc` falló en `test_dossier_comparison.gd:156`: la prueba de un controlador 3D sin tablero vivo exigía un mínimo de 2 y un límite de 640×400. El contrato actual de `Battle3DMapView._sync_viewport_size` usa el perfil normal (1280×800, shrink mínimo 1) cuando no hay tablero vivo; ahorro se activa explícitamente por `battery_saver`. La aserción interrumpió la limpieza de los nodos, y aparecieron avisos de recursos en uso. Se sustituyó la expectativa obsoleta por casos independientes para normal, ahorro, alta calidad y prioridad del ahorro, manteniendo la comprobación de tamaños, propiedad del viewport y conservación del tamaño manual. No se modificó el renderizador ni se suprimieron errores. Pendiente de reejecución; la limpieza y la ausencia de fugas deben verificarse en Godot.

### Inicio y reinicio seguro de C01

Se detectó que `_start_fresh` mutaba la misión y el tablero antes de comprobar el guardado, y mostraba un aviso de éxito incluso si fallaba. Ahora crea una propuesta completa (incluido el evento C01_START), guarda y solo después aplica el estado y reinicia el historial. Si falla con partida activa, conserva tablero, historial y checkpoint anterior; si falla al iniciar, bloquea el tablero y ofrece reintentar. Un checkpoint existente sin copia válida ya no se sustituye automáticamente al abrir C01. Se exige confirmación explícita, con Cancelar enfocado, y se relee el informe antes de sustituir; si aparece una copia válida, se ofrece reanudar sin escritura. El primer inicio sin archivos mantiene el acceso automático. No se modifica la autoridad de las acciones ordinarias de combate ni el formato de guardado. Se amplió `test_playable_campaign_ui.gd` para comprobar fallo de escritura, archivo ilegible, cancelación, señal sin solicitud, reparación externa y reanudación. Pendiente de ejecución; los cambios en C01 deben reconciliarse con el frente 3D.


## Séptima ejecución — recuperación coherente en C02–C07

Base: `b942fade8d44b8188aeeb1bfcc9f90d9686a26e2`. Se agregó `CampaignCheckpointReview.gd`, diálogo UI reutilizable con Cancelar enfocado, solicitud pendiente de un solo uso y presentación explícita del estado del checkpoint. C02–C07 revalidan el informe antes de abrir, reanudar o sustituir una misión; si cambió, solicitan revisar la nueva opción. Un archivo existente ilegible requiere consentimiento separado. La señal confirmada sin solicitud no guarda y una copia válida que aparece durante el diálogo invalida la sustitución. Se conserva la puerta de desbloqueo original, la validación de la misión, el guardado antes de aplicar y el archivo de logros. No se cambia el formato ni se mueve la autoridad del motor.

Se ampliaron seis pruebas jugables existentes (C02–C07), manteniendo sus rutas completas: llegada de archivo ilegible después de la vista previa, cancelación, señal sin solicitud, reemplazo explícito (C02/C04/C06) y reparación externa/reanudación (C03/C05/C07). Las comprobaciones pendientes deben correr en Godot; no se declaran aprobadas. La comparación usa informes de guardado validados, no bloqueo atómico contra procesos externos. C01 y C08–C50 mantienen su protección anterior. Los controladores C02–C07 también fueron modificados en la rama paralela 3D y requieren reconciliación antes de integrar.

En la consulta inicial del SHA `e1ee9bc` se confirmaron 13 workflows exitosos, incluidos reconocimiento C02 y cuatro biomas Android; la última rama tenía 33 workflows en cola. No extrapolar al nuevo SHA.

### Nuevo fallo de render C03 y recibo de recuperación C01

El [job 152850763022](https://github.com/edwinrodri12/Tarvoka/actions/runs/49630724153/job/152850763022) del SHA `e1ee9bc` falló en `test_campaign_c03_render.gd:97`, al consultar `initial["rubble"]`. El checkpoint no serializa esa geometría fija; `Mission.observed(initial)` sí la publica. Se corrigió la consulta y se mantuvo la comprobación de cantidad de props 3D, añadiendo coordenadas exactas de los dos obstáculos y conteo de nodos de tipo rubble. Se mantienen el análisis de píxeles, los tamaños de pantalla y el recorrido de evacuación original. El job jugable C03 del mismo flujo sí pasó. No se ha confirmado la corrección del render todavía.

Se añadió el recibo explícito de la regresión de inicio seguro de C01 al workflow existente; un test que no llegue al final de esa comprobación no podrá aprobar por devolver código 0. Última consulta del SHA inicial: 14 workflows aprobados, siete fallidos, uno cancelado, uno en curso y uno en cola. Los fallos de C04 y coordenadas Android siguen abiertos; el nuevo job de experiencia continúa en cola.

### Cierre de cobertura automatizada

Los workflows jugables existentes C02–C08 ahora exigen los recibos exactos de las nuevas pruebas de recuperación (sin retirar los recibos de jugabilidad y render anteriores). C02–C06 también escuchan cambios en el componente de radio y en el nuevo diálogo compartido; C07–C08 ya usan el patrón Campaign*.gd. El flujo aislado incluye los adaptadores nuevos de academia y recuperación en sus filtros. No se agregan nuevos workflows ni se rebajan los criterios de error. En el último cotejo de `c403f08`, la rama tenía 66 commits respecto a integración, ningún commit detrás, 54 archivos modificados acumulados y PR #1848 abierto en borrador, técnicamente fusionable. La cola de Actions todavía impide validar la entrega más reciente; conservar el borrador y resolver las regresiones con resultados reales antes de ampliar el alcance.
