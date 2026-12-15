# TARVOKA — Entrega UX / campaña / academia táctica (2026-12-15)

## Identidad y estado

- Rama de trabajo: `ux/player-experience-20261215`.
- Base exacta: `integration/qa-playable-43-b24c4c4`, SHA `9e48d969a1fb2a6cad1dc5582354b7ca14fb4e3d`.
- Último cambio funcional antes de este registro: `f24b0796967bb26124ff9e540aa73808f9cc1024`.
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
