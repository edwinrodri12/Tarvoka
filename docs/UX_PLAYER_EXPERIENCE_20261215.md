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
