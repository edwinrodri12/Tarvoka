# Tests

## Procedimiento vigente — pruebas locales sin exponer partidas (2026-12-10)

Para pruebas que instancian Main, restauran o escriben partidas, cambian
preferencias o limpian archivos `user://`, **no ejecutar directamente**
`godot --script` sobre el perfil habitual del jugador. Algunas suites
históricas aún utilizan nombres de archivos de producción o de fixture fijos.

Usar un checkout de QA confiable, Linux, Python 3.9+ y Godot 4.3 estable
oficial. El lanzador integrado en #1612 no descarga el motor, no verifica por
sí solo su versión y no importa recursos. Si el checkout requiere importar
assets, preparar primero la importación en el checkout de QA.

Desde la raíz del repositorio, ajustar la ruta al binario real:

```bash
/opt/godot --headless --version
python3 -m unittest discover -s tools -p test_run_isolated_godot_qa.py -v
python3 tools/run_isolated_godot_qa.py --godot /opt/godot --timeout 90 \
  tests/test_autosave_resume.gd tests/test_saved_matches_landscape.gd \
  tests/test_main_buttons.gd
```

Para otras suites confiables, sustituir los argumentos por rutas relativas
`tests/test_*.gd`. Cada suite recibe un perfil nuevo; el timeout de 1–600 s
se aplica por proceso (probe y prueba), no a toda la lista. No usar una
ruta absoluta para la prueba ni enlaces hacia archivos externos.

El lanzador establece HOME y directorios XDG/TMPDIR temporales, ejecuta un
probe nativo que verifica el `user://` real y escritura/lectura, y solo
entonces ejecuta la suite. Rechaza fallos del probe, errores de script,
assertions, timeout o salida no cero; detiene la lista al primer fallo y
elimina los temporales al terminar normalmente o ante esos errores. No
garantiza limpieza si el proceso es terminado de forma forzada desde fuera.
El código de salida cero no sustituye el recibo PASS específico de cada
suite. En modo estricto, repetir `--require-receipt RUTA "PASS ..."` para
cada línea esperada, antes de la lista de pruebas. Si se proporciona alguna
exigencia, todas las suites solicitadas deben tener al menos una. Se acepta
solo la línea completa en stdout del proceso correspondiente; no sirve un
recibo del probe, otro proceso, stderr ni una coincidencia parcial. Los
errores y la salida no cero siguen siendo causa de fallo.

```bash
python3 tools/run_isolated_godot_qa.py --godot /opt/godot \
  --require-receipt tests/test_main_buttons.gd \
  'PASS main UI: end turn, save, load, new game and autosave wired to battle state' \
  tests/test_main_buttons.gd
```

Para pruebas gráficas reales, usar un entorno Linux con display disponible
(o Xvfb/Mesa en CI). El modo OpenGL integrado en #1633 configura los
directorios antes de arrancar el renderer, verifica el perfil con un probe
headless y conserva sus cachés hasta que el proceso finaliza.

```bash
xvfb-run -a env LIBGL_ALWAYS_SOFTWARE=1 \
  python3 tools/run_isolated_godot_qa.py --godot /opt/godot \
  --renderer gl_compatibility --verbose --timeout 170 \
  --require-receipt tests/test_immersive_battle_3d_hud.gd \
  'PASS immersive_battle_3d_hud profile isolation: live Main and disk fixtures use temporary player data' \
  tests/test_immersive_battle_3d_hud.gd
```

No redirigir `user://` ni borrar sus directorios en mitad de una suite GL.
Los tests de batalla 3D y campamentos requieren el perfil preconfigurado;
no ejecutarlos mediante el antiguo comando directo. Revisar los recibos
funcionales y los errores del renderer, además de la prueba de aislamiento.

No es un sandbox de seguridad para código no confiable; no impide por sí
mismo accesos explícitos a otras rutas, escrituras a `res://`, red ni
procesos hijos. No declara soporte nativo Windows/macOS. En esos sistemas
usar CI o un entorno Linux separado. Conservar copias de partidas
importantes y nunca validar contra el perfil real del jugador.

**Evidencia integrada:** #1612, head `354c66a6`, merge `abceae9b`,
4/4 CI aprobados. [Job nativo 149340309802](https://github.com/edwinrodri12/Tarvoka/actions/runs/48599191134/job/149340309802):
6 pruebas Python, tres verificaciones de perfil reales y tres suites Godot,
siete archivos de jugador simulados conservados byte a byte.
#1615 y #1616 añadieron seis casos de confirmación de guardados y doce
interrupciones del turno enemigo respectivamente, certificados e integrados.
#1621 protege el tablero clásico contra liberaciones táctiles canceladas;
18/18 CI aprobados, [job nativo 149358817445](https://github.com/edwinrodri12/Tarvoka/actions/runs/48604306391/job/149358817445).
#1633 (merge `3bd6675e`, 6/6 CI) certifica aislamiento antes de arrancar
OpenGL: [V16 nativo](https://github.com/edwinrodri12/Tarvoka/actions/runs/48620833254/job/149418327538)
y [campamentos](https://github.com/edwinrodri12/Tarvoka/actions/runs/48620833110/job/149418327652)
en Mesa software, sin errores de caché; 62 recibos de campamentos y
[cuatro suites headless con siete archivos simulados intactos](https://github.com/edwinrodri12/Tarvoka/actions/runs/48620833018/job/149418325880).
Estas evidencias remotas no certifican el comportamiento en un Android
físico ni sustituyen la validación de la entrega agrupada.

## Registro histórico de pruebas (noviembre de 2026)
- Existing tests/test_rules.gd: movement terrain, occupied cells, boundaries. Assertions not yet executed in this run.
- New .github/workflows/godot-rules.yml downloads official Godot 4.3 stable and invokes headless tests on PR/push/manual dispatch.
- Local Godot binary: NO DISPONIBLE (checked 2026-11-09).
- Android compilation/device: NO EJECUTADO; SDK/device not available.
- Manual: godot --headless --path . --script res://tests/test_rules.gd

- PASÓ (GitHub Actions, 2026-11-09): run 42584227883, job 129050054138, Godot 4.3 binary download and `tests/test_rules.gd` headless step both concluded SUCCESS on PR #5 head a01a1d8.
- NO EJECUTADO: full v1.1 game tests, Android APK build, physical-device testing.
- Local Godot binary remains unavailable; CI success is remote and limited to existing scaffold tests.

- Combat test: tests/test_combat.gd covers damage, terrain cover, defeat, survival, and invalid attacker. Status: NO EJECUTADO until GitHub Actions reports result on combat PR.

- Turn tests: tests/test_turns.gd checks faction reset, action ownership, duplicate action, dead units, immutability and winner. NO EJECUTADO pending CI evidence.

- GitHub Actions run 42606343996: SUCCESS for PR #7 head 29865b0 (turn and prior suites); scoped to that commit.
- Battle action integration test: tests/test_battle_actions.gd — NO EJECUTADO pending new CI run.

- New duplicate-ID and missing-ID battle regressions: NO EJECUTADO; await GitHub Actions on new branch.
- Off-board attack regressions (left/right/top/bottom): NO EJECUTADO pending Godot CI on proposed branch.

2026-11-09: Prior PR #10 head 4a2d0de GitHub Actions run 42632584537 PASÓ (success). New tests/test_move_actions.gd added to workflow; NO EJECUTADO/awaiting CI on new branch. Android APK/device NO EJECUTADO.

2026-11-09: Added 4 terrain-integrity assertions (unknown tile, non-string tile, short row, impassable origin) to tests/test_rules.gd. PASÓ: GitHub file writes. NO EJECUTADO: Godot 4 test on new branch, Android build/device. Existing prior-run CI success does not validate this commit.

2026-11-09 BattleSession: tests/test_battle_session.gd added (move, faction switching, consumed action, attack, victory, input immutability). NOT EXECUTED locally: Godot binary unavailable. CI pending; Android/device NOT EXECUTED.

2026-11-09: Added tests/test_touch_board.gd for tap selection, legal movement, action consumption and turn ownership. CI workflow updated. Status: NO EJECUTADO / pending CI; Godot binary not available in current connector environment. APK/device: NO EJECUTADO.

2026-11-09: PR #14 head abd1dd0 workflow run 42671606319: FALLÓ (GitHub Actions conclusion=failure; job listing returned no jobs, so cause unknown). New touch-selection guard regression added: tapped spent unit stays unselected; tapping same friendly unit twice deselects. NO EJECUTADO locally (Godot binary unavailable); awaiting CI. Android APK/device NO EJECUTADO.

2026-11-09: Added ProjectSettings regression assertion to tests/test_touch_board.gd for input_devices/pointing/emulate_mouse_from_touch=false. PASÓ: GitHub file write. NO EJECUTADO: Godot CI and Android device; PR #15 workflow 42679543043 was cancelled.

2026-11-09: Added decisive-attack victory feedback regression to tests/test_touch_board.gd. NO EJECUTADO (Godot CI pending); Android APK/device NO EJECUTADO. Earlier PR #16 run 42689788182 CANCELLED, not passed.

2026-11-09 PR #17 run 42699713939: FALLÓ (GDScript runtime error at tests/test_rules.gd:23: untyped [] does not match Array[Vector2i]); run ended CANCELLED after 10-minute job timeout. Fixed four invalid-terrain assertions to use `var no_blocked: Array[Vector2i] = []` in isolated branch. New Godot CI: NO EJECUTADO/awaiting result. APK/device: NO EJECUTADO.

2026-11-09 18:02 EST: PASÓ — GitHub Actions run 42709626139 on PR #18 commit 5e60d2e; job 129475405608 completed SUCCESS. All seven steps passed: rules, combat, turns, battle actions, movement actions, battle session, touch board. Subsequent initial-faction fallback test is NOT YET VERIFIED by this run. Android APK/device: NO EJECUTADO.

2026-11-09: Existing predecessor PR #18 commit 42add271 run 42717331241 PASÓ (SUCCESS); scope: pre-AI suites only. New tests/test_basic_ai.gd covers attack priority, victory, deterministic movement, action exhaustion, immutability, invalid state. New CI step added; NO EJECUTADO pending GitHub Actions on new PR. Android APK/device: NO EJECUTADO.

2026-11-09 AI UI integration: added test_touch_board regression for automatic AI movement and return to human faction. Status: NO EJECUTADO until CI on new PR. Predecessor PR #19 run 42726224295: SUCCESS (Godot 4.3 headless, reported by GitHub Actions), scoped to predecessor commit bcec1a31. Android APK/device: NO EJECUTADO.

2026-11-09: PR #20 GitHub Actions run 42733717633 CANCELLED; rules/combat/turns/battle actions/movement/battle session PASÓ, touch board CANCELADO, AI tests SKIPPED. New water-wall AI regression and pathfinding optimization: NO EJECUTADO pending CI. Android: NO EJECUTADO.

2026-11-09: Added tests/test_save_codec.gd for JSON round-trip, independent state, invalid payload/version/coordinates/duplicate IDs. NO EJECUTADO pending GitHub Actions. No Android build/device verification.

2026-11-09 SaveStore: regression script tests file roundtrip, invalid state/path, corrupt and missing files. Status NO EJECUTADO at commit creation; PR #22 prior run 42741291627 CANCELLED. Android device test NO EJECUTADO.

2026-11-09: Added board save/load regression (round-trip, cleared selection, missing file preserves live state). NO EJECUTADO: new Godot CI. PR #23 head a7557e8 run 42746918719 CANCELLED, not a pass. Android APK/device NO EJECUTADO.

2026-11-10: PR #24 run 42753784281 CANCELLED after 10-minute timeout. Logs show six suites PASÓ; touch-board FAILED TO COMPILE due to TouchBoard.gd:123 `max_actions` type inference error; remaining AI and save tests SKIPPED. Dedicated fix uses explicit int type; validation NO EJECUTADO until new CI. Android APK/device NO EJECUTADO.

2026-11-10: CI test-suite timeout guard added (90s + 5s kill grace); PASÓ: workflow file updated in GitHub. NO EJECUTADO: GitHub Actions execution for this change, Godot locally, Android APK/device. Timeout is a diagnostic safeguard, not proof that gameplay passes.

2026-11-10: Added regression in tests/test_touch_board.gd for ignored human taps while AI faction 1 owns the turn. PASÓ: GitHub code/test writes. NO EJECUTADO: Godot CI on this commit, APK build, physical Android device.

2026-11-10: Extended touch board assertions for AI-turn taps on both factions and manual faction 1 selection. PASÓ: test source committed; NO EJECUTADO: Godot runtime, CI, Android APK/device.

2026-11-10: PR #28 SHA 6d2ea08d: GitHub Actions 42780308893 PASÓ. New saved-AI-turn resume test: NO EJECUTADO until new branch CI. Android APK/device: NO EJECUTADO.

2026-11-10: Added terminal-save load UI regression. NOT EXECUTED in Godot or Android as of commit creation.

2026-11-10: PASÓ GitHub Actions run 42796752187 for PR #30 commit 0e824fb8 (Godot 4 headless). Added faction-2 victory-load and terminal-action regression on successor branch: NO EJECUTADO pending CI. Android APK/device: NO EJECUTADO.

2026-11-10: PR #31 commit c7880700: PASÓ workflow 42804643073. AI entry guard regression added: NO EJECUTADO until CI. Android APK/device: NO EJECUTADO.

2026-11-10: Added touch-event regression: press alone does not select, release selects, drag release cannot move, second tap deselects. PASÓ: GitHub writes. NO EJECUTADO: Godot 4 runtime/CI for new branch; Android APK/device not available.

2026-11-10: Added multi-touch regression to tests/test_touch_board.gd: secondary finger press/release does not complete primary tap; primary release selects and subsequent tap deselects. PASÓ source commit; NO EJECUTADO Godot runtime and Android/device.

2026-11-10 PR #35: Added synthetic drag-out-and-return regression to tests/test_touch_board.gd. NO EJECUTADO in Godot CI or Android device at commit time; APK NO EJECUTADO.

2026-11-10: Added two synthetic off-board touch regressions (x=800 exclusive right edge and x=-1 left exterior on 800x640 board). PASÓ: source write if committed; Godot CI NO EJECUTADO pending new branch workflow; APK/device NO EJECUTADO.

2026-11-10 consolidation: PR #37 head ff21ca270b241217a13c8b1d88ab08118b4d6b5e, workflow run 42855097479, job 'rules' completed SUCCESS. All ten Godot 4.3 headless suites SUCCESS (rules, combat, turns, battle actions, movement actions, battle session, touch board, basic AI, save codec, save store). PASS: connector confirmed merged PR #37 at main squash SHA 04c22883860d431f703a12967ac29f91187303d6 and main contains UI files. NO EJECUTADO at documentation update: separate post-merge main CI verification, manual graphical playtest, Android APK export, physical Android testing.

2026-11-10 Android CI: run 42857252711 SUCCESS on branch commit 4e97ffff (PR #38). Steps: Android SDK/JDK setup PASS; Godot 4.3 official editor and export templates PASS; ephemeral debug key generation PASS; Godot CLI debug export PASS; apksigner verify PASS; artifact upload PASS. Artifact 13781939680 'TARVOKA-Android-debug-arm64'. Extracted locally into TARVOKA-debug-Android-arm64.apk (23.06 MiB) SHA256=3cc01b2fa1d67210dff4805cb1a8cd5ae172c21e82e979a47ab007fbf5dedc6e. 10 headless Godot suites also PASSED in workflow run 42857252432. No physical Android installation or gameplay test yet (NOT EXECUTED). PR #38 merged to main at c94346f0.

2026-11-10 Android controls hotfix: Godot rules CI run 42860424633 completed SUCCESS after adding tests/test_main_buttons.gd (Button pressed signal integration for End turn, Save, Load) and touch synthetic mouse dedup test. Android export run 42860424711 SUCCESS: SDK/JDK, official Godot 4.3/templates, export, apksigner verify, uploaded artifact TARVOKA-Android-debug-arm64 (ID 13783744798), APK 24,189,580 bytes. PR #39 merged into main SHA 8da13b651f41be1b7c3f58c9c6e29775d2930da3. NO EJECUTADO: Android physical device testing and verification of actual finger taps on all Buttons. CI tests verify wiring/input assumptions, not device touch operation.

## 2026-11-10 — Nuevo marco de pruebas de diseño (solo documentación)
Los documentos GAME_DESIGN.md / DESIGN_ROADMAP.md / DESIGN_QA.md convierten 30 riesgos históricos en requisitos de producto y diez preguntas maestras de calidad. La escritura y presencia de estos documentos **NO implica** que sus funcionalidades estén implementadas. Ningún test Godot adicional se ejecutó para esta actualización documental.
**CONFIRMADO POR USUARIO en Android:** selección y movimiento de unidades observables, botones Terminar turno/Guardar/Cargar responden, la IA ejecuta su turno y devuelve el control. **NO EJECUTADO EN DISPOSITIVO:** validación de integridad de guardar/cargar después de cerrar y abrir; pantalla final de victoria/derrota, niebla, ayudas tácticas, rendimiento medido y funciones futuras.
**PRÓXIMOS TESTS:** (1) partida hasta condición de victoria; (2) salvar/cerrar/reabrir/restaurar; (3) selección, previsualización, confirmación y cancelación; (4) correspondencia exacta motor/alcance UI; (5) IA sin información prohibida en niebla; (6) rendimiento y offline en Android gama media. Especificaciones y métodos en DESIGN_QA.md.

2026-11-10 autosave PR propuesto: `tests/test_autosave.gd` prueba persistencia tras movimiento, cambio de turno, reinicio, reanudación de instancia nueva, corrupción y aislamiento de guardado manual. PASÓ: escritura de fuentes al repositorio. NO EJECUTADO hasta CI: Godot headless, export APK y dispositivo físico; el archivo autosave no implica prueba real de cierre/reapertura Android. Ayudas tácticas PR #41: PASÓ CI Godot 42871029059 y export Android 42871029033, ambos SUCCESS, integrado en main 10fd892c. NO EJECUTADO: prueba física de overlay y HUD.

2026-11-10 P0 four-PR delivery: #41 Godot headless workflow 42871029059 SUCCESS, Android 42871029033 SUCCESS; #42 Godot 42872162333 SUCCESS, Android 42872162437 SUCCESS; #43 Godot 42872921707 SUCCESS, Android 42872921656 SUCCESS; #44 Godot 42873868153 SUCCESS, Android 42873868205 SUCCESS. Automated regression additions: exact legal-move parity and attack-damage calculation in tests/test_tactical_hints.gd, autosave resume/move/AI turn/terminal/missing file tests in tests/test_autosave_resume.gd (plus autosave isolation tests), GUI button count/wiring, non-mutating Cancel Selection and safe New Game confirmation in tests/test_main_buttons.gd. PR #44 initially FAILED test_main_buttons due to dialog internals counted as game buttons; corrected with unique dialog OK label and flexible button count; final runs PASSED. Final APK obtained from run 42873868205 artifact ID 13791325778; ZIP inspected, single APK extracted to TARVOKA-P0-tactica-autoguardado.apk. Size 24,202,536 bytes, SHA256 bee3df7a164aaa36e2f0fac898f392b2d86f642bb353c960ab98092b331168db. GitHub Android export/signing verification passed. **NO EJECUTADO**: physical Android smoke test of new P0 features and final win/loss, ability to install atop older ephemeral-signed APK, cross-device performance, secure release signing. Existing user report only covers earlier APK input and AI behaviors.

2026-11-10 Android P0 gameplay VIDEO — EVIDENCIA DE CAMPO DEL USUARIO (grabación de 42.2s): se observa selector + sobreposición verde de movimiento con costos, sobreposición roja de ataque mostrando daño -5, combate y eliminación de unidades enemigas; hacia ~24s resultado «Victoria de facción 1»; «Terminar turno» desactivado tras el resultado; entre ~30–32s «Nueva partida» abre cuadro de confirmación y al confirmarlo restaura posición inicial de ambas facciones, permitiendo nueva selección. **PASÓ (observación visual, no medición instrumentada):** ciclo de victoria en teléfono, ayudas tácticas, prevención de terminar turno tras victoria, confirmación/reset de partida. **NO EJECUTADO en este video:** cerrar completamente y reabrir app para validar persistencia de autoguardado; comprobar contenido exacto restaurado mediante Guardar/Cargar; orientación y rendimiento cuantificados. La legibilidad del HUD y ocupación del ancho de pantalla son asuntos UX pendientes; no se modificó código por esta inspección.

2026-11-10 PR #45 adaptive main UI: Godot 4.3 headless run 42882100062 SUCCESS, including `tests/test_responsive_ui.gd` assertions for landscape side panel, portrait stacking, victory banner/turn lock, defeat banner and reset to normal game. All pre-existing suites passed on PR SHA badbc11b5192110e6d6d951b5849783c6cbcba1c. Android debug APK workflow run 42882099874 SUCCESS: export/signature verifier/artifact. Artifact 13793464227 `TARVOKA-Android-debug-arm64`, ZIP extracted to 24,210,895-byte APK, SHA256 a6d8d367e0c099aa10027e90172050ebc554b69a687137dd77df15a90a5d5593, APK ZIP integrity passed. PR #45 merged `67b2574c`. **NO EJECUTADO**: physical Android view, rotation, legibility, touch validation of redesigned sidebar; device recovery after force-closing. CI headless only validates nodes/layout configuration, not rendered physical UX.

2026-11-10 PR #47 autosave-failure UI regression: Godot headless CI 42882948668 SUCCESS; test_responsive_ui.gd asserts invalid save path returns false, visible warning contains `no se pudo guardar`, no state mutation, subsequent successful autosave clears warning. Android CI 42882948397 SUCCESS including debug export, signed APK validation and artifact upload. Extracted artifact 13794123171, 24,210,895-byte APK, SHA256 9564128fad9c932905ee21b39bed1d8611213763d3ef055c00b458807c084b99. PR merged into main `19d89577`. **NO EJECUTADO EN TELÉFONO:** autosave storage failure warning or restoring a saved game after force-closing app, as well as real portrait usability of new layout.

2026-11-10 P0 lot-based work: PR #48 SaveStore valid backup recovery + New Game stale-backup protections: Godot 42886758720 SUCCESS, Android build 42886759099 SUCCESS; tests/test_save_recovery.gd. PR #49 touch-stage order preview, same-target/Confirmar orden commitment, cancel, stale enemy rejection, turn lock: Godot 42887793941 SUCCESS, Android 42887793823 SUCCESS; tests/test_confirm_orders.gd. Initial Godot #49 run 42887399941 FAILED with GDScript type-inference for 'legal'; corrected explicitly typed bool, followed by PASS; initial Android run 42887400093 SUCCESS but not proof of failed Godot source. PR #50 enemy-turn report lifecycle: Godot 42888451864 SUCCESS, Android 42888451874 SUCCESS; tests/test_ai_turn_summary.gd and tests/test_responsive_ui.gd. PR #51 actual confirmed player-win and AI-defeat action flow plus terminal save/restore: Godot 42888950461 SUCCESS, Android 42888950576 SUCCESS; tests/test_full_battle_results.gd. All four PRs squash-merged main. **NO EJECUTADO EN TELÉFONO:** staged touch confirmation, backup corruption/recovery, last enemy summary, AI-caused defeat after this update; existing user video confirms only preceding build. User requested no APK per adjustment, so no new artifact delivered in this batch.

## 2026-11-10 — Resultados verificados PR #53–#59
| PR | Alcance | CI Godot 4.3 | CI Android debug |
|---|---|---|---|
| #53 | IA ataques letales, rutas por terreno, evitar oscilación | 42895650103 SUCCESS | 42895650179 SUCCESS |
| #54 | Escenarios originales, simetría, conectividad, selección/guardado | 42896411763 SUCCESS | 42896411666 SUCCESS |
| #55 | Cache HUD y 180 frames ociosos sin recalcular alcance | 42897015006 SUCCESS | 42897014942 SUCCESS |
| #56 | Formas de ejércitos, salud visible y recuentos de bajas | 42897555263 SUCCESS | 42897555273 SUCCESS |
| #57 | Rechazo de archivos dañados (terreno, stats, ganador falso) | 42898117046 SUCCESS | 42898117044 SUCCESS |
| #58 | 6 combates IA×IA en mapas originales | 42898696794 SUCCESS | 42898696652 SUCCESS |
| #59 | Preparación simétrica y 12 simulaciones | 42899630931 SUCCESS | 42899630956 SUCCESS |
**Observado en logs de CI de #59:** Entrenamiento, azul 6 victorias y rojo 0; Simétrico, azul 3 y rojo 3. Se probaron 3 mapas × 2 bandos iniciales × 2 configuraciones. Todos finalizaron sin unidades vivas superpuestas, rutas ilegales, bloqueos de batalla ni acciones post-victoria. Estas pruebas de IA contra IA son diagnósticas y NO pruebas de estadística poblacional ni partidas en Android físico. **NO EJECUTADO:** toque/gesto en nueva interfaz, efectos de terreno perceptibles en dispositivo, recuperación de partidas después de kill de aplicación, FPS/uso de memoria, múltiples orientaciones y múltiples dispositivos. El usuario pidió no entregar APK por cada ajuste; CI generó artefactos internos, sin descargar/entregar nuevas APK en este lote.

2026-11-10: PR #52 CI Android hardening, cabeza `6d504779a37190304f6e49ad8137ba8efe0853ee`, Godot run 42892753979 SUCCESS y Android debug run 42892754084 SUCCESS; check ARM64 native .so y huella SHA-256 pública de firmante, sin claves privadas. Fusionado `main` SHA `204cd07899bfb2ede0e1f97de610d25aac2a1497`. No prueba de instalabilidad sobre APK firmada con otra clave efímera.

2026-11-10 — Regresión propuesta `tests/test_basic_ai.gd`: dos blancos adyacentes, `a_healthy` (HP10) y `z_wounded` (HP3), ataque 5. Esperado: eliminar `z_wounded`, conservar HP de `a_healthy`, entrada original inmutable y misma salida en dos llamadas. Código añadido en rama de PR; **NO EJECUTADO** hasta CI Godot. Exportación Android y prueba física **NO EJECUTADAS** para esta rama al escribir.

## 2026-11-10 — QA de niebla y exploración, cinco PR validados
| PR | Verificación | Godot CI | Android ARM64 |
|---|---|---|---|
| #61 | Visión por facción, exploración, observación limpia, v1 save/legacy | 42915400561 SUCCESS | 42915400554 SUCCESS |
| #62 | IA no sigue enemigos invisibles, explora solo información legal | 42916085450 SUCCESS | 42916085399 SUCCESS |
| #63 | Niebla visible/oculta, scouts, UI Nueva partida, movimiento, guardado/reinicio | 42916908716 SUCCESS | 42916908658 SUCCESS |
| #64 | 12 partidas fog AI×AI, sin ataques invisibles, destinos ocultos, bloqueos | 42917319561 SUCCESS | 42917319443 SUCCESS |
| #65 | Topología sin explorar no influye decisiones de IA, regresión ocultación | 42917859860 SUCCESS | 42917859845 SUCCESS |
Resultados de logs de run 42917319561: 12 combates terminados; Entrenamiento fog azul5 / rojo1; Simétrico fog azul3 / rojo3; se probaron mapas abiertos, bosque y puentes con ambos primeros jugadores. Un número tan pequeño **NO** valida balance competitivo ni IA humana. Los tests nuevos incluyen test_visibility.gd, test_fog_ai.gd, test_fog_ui.gd, test_fog_self_play.gd. Godot headless no ofrece cobertura visual completa en Android. **PENDIENTE:** instalación real, UX táctil y niebla, guardar-reabrir, FPS/temperatura, verificar estado renderizado en móviles con distintas relaciones de aspecto y claves APK persistentes.

2026-11-10 P1 LOS/fog rendering CI: PR #66 (main facb7644) `tests/test_mountain_los.gd` — mountain tile visible but hides cells behind it, symmetric factions, flanking sight reveal, forest nonocclusion, classical all-visible and save roundtrip; Godot run 42918936432 SUCCESS, Android run 42918936216 SUCCESS. PR #67 (main 08a330ae) fog shade alpha regressions in `tests/test_fog_ui.gd`: unexplored alpha=1.0, explored-but-not-visible 0<alpha<1; Godot 42919298522 SUCCESS, Android 42919298370 SUCCESS. No field tests yet; neither color visibility nor physical FPS is measured by headless CI.

2026-11-10 PR propuesto — LOS diagonal simétrica: problema: el desempate de Bresenham puede atravesar celdas distintas según el sentido del rayo y permitir visibilidad asimétrica con montañas. Solución: requerir línea despejada en ambas direcciones, conservando montañas visibles en su propia celda. Caso positivo: dos unidades diagonales se ven en campo abierto; adversarial: montaña intermedia oculta ambas y no filtra unidades en observed_state; la montaña objetivo continúa visible. Tradeoff: oclusión conservadora en diagonales ambiguas, sin resolver aún la supercobertura completa de esquinas. Test tests/test_diagonal_los.gd integrado al workflow Godot. CI Godot/Android: NO EJECUTADO hasta resultados de Actions; dispositivo Android: NO EJECUTADO.

## 2026-11-10 — Verificación de PR #68–#71
| PR | Alcance | Godot headless | Android debug |
|---|---|---|---|
| #68 | Líneas diagonales montaña simétricas ambos bandos | 42929015858 SUCCESS | 42929015899 SUCCESS |
| #69 | Contactos históricos, invalidez de fantasmas, guardado opcional JSON v1 | 42935098455 SUCCESS | 42935098569 SUCCESS |
| #70 | Retirada segura hacia apoyo, ataque letal primero, simulación sin estancamiento | 42936080460 SUCCESS | 42936080422 SUCCESS |
| #71 | Investigar avistamiento histórico sin seguir enemigo real oculto, 12 fog matches | 42936654420 SUCCESS | 42936654542 SUCCESS |
**Error real encontrado y corregido:** primera propuesta de retirada #70 (CI run 42935578821) hizo fallar `tests/test_fog_self_play.gd:15` en el mapa Bosque de las Dos Rutas y el proceso terminó por timeout. Se prohibió huida indefinida, exigiendo acercamiento a apoyo aliado en vez de aumentar distancia al enemigo en cualquier dirección. Nueva prueba `tests/test_ai_retreat.gd` incluye escenario aislado de un soldado sin apoyo y obliga a atacar. El CI corregido completó las 12 batallas con niebla, además de todas las demás suites.
**PENDIENTE:** UX física Android, guardar/cerrar totalmente/reabrir, rendimiento real y orientación; la exportación de una APK no prueba su uso en el teléfono. Por preferencia expresa del usuario no se entregó APK individual.

## 2026-11-10 — Objetivos territoriales y calidad (PR #72–#76)
| PR | Verificación | Godot 4.3 CI | Android ARM64 debug |
|---|---|---|---|
| #72 | RelayControl puro: 2 nodos simétricos, captura/recaptura, señal/victoria, entrada inválida | 42949085771 SUCCESS | 42949085873 SUCCESS |
| #73 | Session, JSON v1 opcional, victoria con enemigos vivos, guardado fog/legacy, victoria falsa rechazada | 42949451319 SUCCESS | 42949451303 SUCCESS |
| #74 | UI opcional confirmada, marcador no divulga dueño de objetivo no visible, scoreboard y restauración | 42949852726 SUCCESS | 42949852690 SUCCESS |
| #75 | IA prioriza relés con rutas legales, vista filtrada de propiedad oculta, **24 partidas completas** | 42950365746 SUCCESS | 42950365816 SUCCESS |
| #76 | Capturas y señal informadas desde estado autoritativo, mensaje correcto tras derrota por puntuación | 42950697377 SUCCESS | 42950697339 SUCCESS |
**Métricas observadas** en test `test_relay_ai_self_play.gd`: 24 partidas completas, 15 ganadas por señal, 9 por eliminación, con los tres mapas y variaciones indicadas; ninguna partida se bloqueó ni produjo guardado inválido. Estas cifras NO prueban equilibrio competitivo estadístico, diversión ni usabilidad real. Nuevas suites `test_relay_rules.gd`, `test_relay_session.gd`, `test_relay_ui.gd`, `test_relay_ai.gd`, `test_relay_ai_self_play.gd`, `test_relay_feedback.gd`.
**NO REALIZADO:** prueba táctil y de rendimiento en móvil Android tras estas modificaciones, alternar modos físicamente, instalar encima de APK con firma diferente, cerrar/apagar la app y restaurar con archivos reales, juego humano completo por señales. Debe quedar como puerta pendiente.

## 2026-11-10 — Propuesta de regresión de propiedad de relés
Problema: una unidad derrotada o la unidad rival no debe capturar durante el turno de otra facción; la señal no debe incrementarse en turnos del enemigo. Caso positivo: unidad roja viva en relé lo captura al terminar turno rojo y recibe un punto. Casos adversariales: unidad azul HP0 en relé no captura; rojo en relé no captura durante turno azul; señal roja no aumenta durante turno azul posterior. Prueba pura `tests/test_relay_ownership_guards.gd` añadida a Godot CI. **VERIFICADO EN CI:** PR #77 fusionado en `main` (`38c00a79dc06db4b73a329da16704462b1165e4f`), Godot Actions `42951160111` SUCCESS y Android Actions `42951160109` SUCCESS (resultados de la rama del PR antes de merge). **NO EJECUTADO:** prueba en Android físico, reinicio/restauración en dispositivo y medición FPS/batería. La exportación no acredita jugabilidad en hardware. Tradeoff: cobertura adicional sin cambiar reglas ni APK de usuario.

## 2026-11-11 — Informe de batalla y HUD táctico (#81, fusionado)
- **Código:** `scripts/ui/BattleReport.gd` genera estadísticas de campo y terminales desde `BattleSession.state`; `scripts/ui/Main.gd` integra resumen, previsualización y diferencia visual victoria/derrota. No se cambiaron reglas, IA, archivos de guardado ni acceso a información oculta.
- **Regresión nueva:** `tests/test_battle_report_ui.gd` en `.github/workflows/godot-rules.yml`. Comprueba resumen de unidades y acciones disponibles, vista previa sin ejecución, costo y daño legal, confirmación, filtrado de contactos enemigos en niebla, victoria por relés realmente obtenida con ambos bandos vivos, HP y señal finales, botón de terminar deshabilitado y cambio de orientación. `tests/test_full_battle_results.gd` valida verde para victoria y rojo para derrota reales.
- **Godot 4.3 headless:** `42986650505` — SUCCESS (SHA de rama `59f796893a824e7fdf2cc9af6cd7d2b6093de88d`).
- **Android debug APK export:** `42986650474` — SUCCESS (misma SHA). No afirma compatibilidad física ni firma estable.
- **Android en dispositivo:** **NO EJECUTADO**. Antes de cerrar QA P0, instalar paquete agrupado ARM64 y validar toque real, legibilidad del panel en pantalla pequeña, scroll, actualización visual, estado terminal, guardado/restauración y funcionamiento con niebla.

## 2026-11-11 — Nuevos gates de desarrollo #83–#86
- **#83 defensa de relés:** Godot `42990993355` SUCCESS; Android export `42990993372` SUCCESS. Nueva suite `tests/test_relay_defense.gd`: captura real, reocupación de relé amenazado, daño letal prioritario, guarnición ya ocupada, bloqueo por agua, enemigo invisible y eliminación clásica. Las 24 simulaciones con relés del pipeline permanecieron verdes. Primer intento de test `42990866346` FAILED por identificador GDScript reservado; corregido antes de merge, no fue un error táctico.
- **#84 HUD terreno/rol:** Godot `42991452990` SUCCESS y Android `42991453010` SUCCESS. Nueva suite `test_terrain_unit_hud.gd`: bosque, montaña, camino, llanura, scout, lectura de visión separada por facción, inmutabilidad.
- **#85 orden pendiente:** Godot `42991809017` SUCCESS, Android `42991808895` SUCCESS. Amplía `test_battle_report_ui.gd`: presionar Terminar turno, incluso vía llamada directa, no pierde orden de ataque/movimiento; confirmar rehabilita el control.
- **#86 signing:** Godot `42992283956` SUCCESS y Android `42992284073` SUCCESS. El resultado comprueba **solo** export debug con clave efímera desde PR. No hay secretos privados, certificado persistente ni prueba de actualización en Android. Para cerrar gate: configurar secretos de `ANDROID_SIGNING.md`, ejecutar dos veces workflow_dispatch en main con huella SHA-256 idéntica, probar actualización sobre otra compilación estable sin perder partidas; no comparar con APK antigua efímera.

## 2026-11-11 — Métricas de iniciativa en relés (propuesta)
**Problema:** el resultado agregado 15 victorias por relés / 9 por eliminación no muestra si jugar primero influye sistemáticamente ni cuánto duran las partidas. **Cambio:** `test_relay_ai_self_play.gd` conserva exactamente las 24 partidas y las mismas aserciones, pero emite victorias del primer/segundo jugador, victorias por facción, media y máximo de turnos. **Caso positivo:** las 24 partidas terminan y los conteos de ganadores suman 24. **Caso adversarial/limitación:** una muestra determinista de 24 partidas, con posiciones fijas y una sola IA, no demuestra balance ni diversión; no se introduce umbral arbitrario de 50/50. **Tradeoff:** diagnóstico reproducible sin alterar reglas ni prolongar la suite. **Godot 4.3 CI:** PASÓ, ejecución `43017189195` (PR #88, antes de integrar); **exportación Android ARM64 CI:** PASÓ, ejecución `43017189394` (PR #88, antes de integrar); **Android físico:** NO EJECUTADO. **PR #88 fusionado** a `main` como `a8b787ceee329d8231d6947e9ff860e65aada08e` el 2026-11-11. Los resultados de CI validan la instrumentación y las aserciones de la suite, no establecen equilibrio competitivo ni verifican FPS, gestos o guardado en dispositivo. No entregar APK individual.

## 2026-11-11 — Desglose adicional de resultados por iniciativa (propuesta #90)
Problema: el total de victorias por relés oculta si la condición territorial se activa desproporcionadamente según quién comienza. `test_relay_ai_self_play.gd` ahora imprime victorias por objetivo agrupadas por facción inicial y partidas terminadas por mapa, conservando exactamente 24 escenarios, sin alterar IA, reglas ni duración prevista. Caso positivo: las dos categorías de iniciativa suman todas las victorias territoriales y cada mapa suma ocho partidas. Caso adversarial: el agregado puede esconder sesgos por niebla/fuerza y no constituye evidencia de balance humano. **CI: PENDIENTE** hasta ejecutar el PR; **Android físico: NO EJECUTADO**. Tradeoff: instrumentación mínima, sin criterio de aprobación arbitrario ni cambio jugable.

2026-11-11 — Propuesta de regresión `test_relay_ai_self_play.gd`: sumar victorias por relés por mapa (8 casos cada uno), niebla (12 por estado) y fuerza (12 por modo); verificar sumas iguales al total y límites de cada estrato. Estado: NO EJECUTADO hasta CI de la rama. Android físico: NO EJECUTADO.

## 2026-11-11 — Cambio de semántica de acciones #92
- **Godot 4.3 headless:** `43100988560` SUCCESS (rama corregida, SHA `a78abba76dfcb044eacaaf4139f811e0ae912f79`). **Android ARM64 debug export y firma de prueba:** `43100988685` SUCCESS, misma cabeza. **main** squash `9c46c4251cd7503379048c6b2109addc9a1a5327`.
- Nueva suite `tests/test_move_then_attack.gd` PASS: solo un movimiento, ataque inmediato legal, ataque sin mover, min/max independiente, victoria/daño sin segundo ataque, reset próximo turno, JSON v1 sin cambios de versión, datos malformados rechazados, niebla tras exploración, prueba de dos confirmaciones de TouchBoard y acción doble de IA. Se actualizaron suites anteriores y límites acotados de simulación.
- **Nuevo diagnóstico en simulaciones del mismo CI:** 24 batallas de relés completas, primeras facciones ganaron **8** y segundas **16**, 7 victorias por relés, turnos promedio **5.21**. Desglose victoria relés mapa [1,4,2], sin/con niebla [0,7], entrenamiento/simétrico [5,2]. La configuración cambió sustancialmente; las antiguas cifras 19/5, 14 objetivos pertenecen al comportamiento ANTERIOR. Son 24 partidas deterministas, no prueba estadística de equilibrio humano.
- 12 simulaciones de niebla y 12 de IA×IA también finalizaron. **Android físico NO EJECUTADO**: tacto, rendimiento, guardado y actualización preservando partidas aún pendientes.

## 2026-11-11 — CI final #94–#95
- #95 `scripts/ui/BattleReport.gd`: contadores independientes movimiento/ataque; expansión de `test_battle_report_ui.gd` con caso movimiento gastado y ataque disponible, ataque gastado, niebla segura. **Godot `43108759652` SUCCESS / Android `43108759673` SUCCESS**, main `a1f08769`.
- #94 `BasicAI.gd`: remate con movimiento calculado legalmente y verificado contra objetivo ya observado; test `test_ai_finishing_advance.gd` cubre muerte inmediata, prioridad respecto a relé, rival de mucha vida, visión en niebla, modificación adversarial de objetivo oculto, inmovilidad del estado de entrada y unidad que ya movió.
- Se detectó **falla real** en 12 fog IA×IA al cambiar estrategia de remates: IA podía detenerse cuando todos los terrenos estaban explorados pero los bandos ya no se veían (primer intento `43108344591` y diagnóstico `43108933088`, FAILED). Corrección: `_reconnoiter` selecciona un barrido de casillas conocidas fuera de visión, jamás coordenadas de enemigo invisible; nuevo `test_ai_fog_sweep.gd` verifica decisión determinista y privacidad.
- **CI final corregido #94** Godot `43109528938` SUCCESS + export Android ARM64 `43109528977` SUCCESS. Todas las 12 fog IA×IA, 12 clásicas y 24 relés completas. Log: 24 relés, primer jugador 7/segundo 17, 5 victorias territoriales, media 5.58 turnos, máxima 9; son casos deterministas, NO un estudio de balance general.
- **Android físico NO EJECUTADO:** ni el verde de Godot ni el export prueban dedos, legibilidad, FPS o persistencia al reinstalar.

## 2026-11-11 — PR #97, planificación por rango propio
- Test nuevo `tests/test_ai_ranged_pursuit.gd` en Godot CI: unidad hipotética 2–2 con ataque no letal se mueve hasta quedar exactamente a rango 2 y ataca legalmente en el siguiente paso del mismo turno; no puede atacar adyacente. Una unidad herida evita ataque enemigo 2–2 con retirada legal; adversarial de enemigo oculto movido/cambiado de HP sin influir órdenes observables. No añade esas tropas al escenario.
- CI rama #97 Godot `43110595866` **SUCCESS**, Android debug ARM64 `43110595813` **SUCCESS**; main squash `a237c453da7d882f8417c58c0c4f5b4257da943f`. Las suites de 12 IA×IA clásicas, 12 fog y 24 relés siguen incluidas en el gate. **Android físico NO EJECUTADO**.

## 2026-11-11 — Primera fase de unidades especializadas #99–#101
- **#99** `tests/test_unit_roles.gd`: catálogo cinco roles, contramedidas simétricas por facción, cálculo autoritativo igual a preview/IA, rango2–2 sin golpear adyacentes, mapa válido en tres escenarios, roundtrip JSON v1 y rechazo de rol falsificado. Godot `43116113596` SUCCESS, Android `43116113530` SUCCESS.
- **#100** `tests/test_combined_arms_ui.gd`: selección de formación explícita, no reemplazar antes de confirmar, 10 unidades, Entrenamiento vs Simétrico, 3 mapas × 2 niebla × 2 objetivos, símbolos y panel de roles, artillería rango2 y daño previo exacto, guardar/cargar con restauración de selector, retornar a clásico sin cambiarlo. Godot `43116710070` SUCCESS, Android ARM64 `43116710088` SUCCESS.
- **#101** `tests/test_combined_arms_self_play.gd`: 12 batallas completas emparejando ambos starters bajo cada mapa y visibilidad, 4 eliminaciones y 8 relés. En cada acción comprueba IA inmutable, terreno/ocupación legal, ataques/destinos fog visibles, no consumo excesivo y serialización coherente. Godot `43117305810` SUCCESS, Android `43117306035` SUCCESS. CI log: 12/12 ganador primer jugador, 6 victorias azules, turnos promedio 8.00, tiempo de 12 matches headless ~1.175s. Esta **NO** es una medición de FPS Android ni balance competitivo/humano.
- Pruebas físicas posteriores y firma persistente: **NO EJECUTADAS**. Entrega APK agrupada, sin distribuir una APK separada por PR.

## 2026-11-11 — Suite económica urbana #103–#108
- **#103** `tests/test_urban_economy.gd`: 3 mapas, control de 4 ciudades/2 fábricas, dinero inicial, captura válida/inválida, pago una vez al comenzar siguiente turno, producción una por fábrica por turno, costos/espacio/propietario, nueva tropa sin acciones, privacidad fog, JSON v1 roundtrip y corrupción. Godot `43129684323` SUCCESS / Android `43129684281` SUCCESS.
- **#104** `tests/test_urban_economy_ui.gd`: opt-in confirmado, incompatibilidad clásica bloqueada, selección de taller táctil y botón, compra legal, reversión al clásico, guardado/restauración de créditos y selección, income HUD. Godot `43130396519` / Android `43130396484` SUCCESS.
- **#105** `tests/test_economic_ai.gd`: IA compra incluso con tropas ya actuadas, nunca repite fábrica, persigue ciudad con tropa capturadora, no filtra dinero ni HP rival ocultos, turno IA móvil acotado con informe. Godot `43131254747` / Android `43131254685` SUCCESS.
- **#106** `tests/test_economy_self_play.gd`: 6 guerras IA×IA completas con ciudades/relés/talleres, ambos iniciadores y tres mapas, bosque con niebla. Contabilidad exacta de dinero gastado, comprobación por acción de objetivos ocultos, propiedad, producción y serialización. **6/6 completas: 48 compras, 20 capturas, 8,350 créditos gastados, 8.33 turnos de media; 6/6 ganó quien inició**. CI Godot `43131755147` / Android `43131755271` SUCCESS.
- **#108** `tests/test_economy_capture_feedback.gd`: tapping de ciudad no explorada no revela existencia, propiedad remota no visible, guarnición IA no abandona ciudad prematuramente, avisos de captura ciudad/taller, ingreso diferido y limpieza al cargar. CI Godot `43132468765` / Android `43132468859` SUCCESS.
**No existe validación Android física de la rama económica ni firma debug persistente habilitada.** La exportación CI no equivale a pantalla táctil, FPS ni actualización sobre una instalación previa.

## 2026-11-11 — Pruebas multidominio #111–#115
- `test_domain_targeting.gd` (#111): soldados terrestres no atacan aeronaves; antiaéreo sí; objetivos navales declarados; previsión e IA coinciden con combate; valores de JSON manipulados rechazados; guardados v1 sin cambios. Godot `43150411468`, Android `43150411432` PASS.
- `test_domain_movement.gd` (#112): barcos navegan agua y no tierra/puentes, aeronaves cruzan terreno mixto, dos capas con una unidad por capa, producción/capturas sin interferencia de avión sobre edificio, guardar y cargar estados válidos, descartar estados inválidos. **El primer CI detectó un error de tipado en la nueva prueba (se intentó codificar un Array), se corrigió antes de merge**. Godot definitivo `43151202733`, Android definitivo `43151202782` PASS.
- `test_multidomain_ai.gd` (#113): IA de avión y buque se aproxima y ataca por terreno permitido, ignora bloqueo aéreo falso de soldado, no captura relés, niebla y enemigos ocultos sin omnisciencia, guardado. Godot `43151903799` / Android `43151903796` PASS.
- `test_layered_touch_selection.gd` (#115): selección por tap de dos tropas amigas en misma casilla, retorno a comportamiento clásico, antiaéreo selecciona avión encima de soldado enemigo y solo le baja HP, niebla impide ver stack oculto. Godot `43152584959` / Android `43152584927` PASS.
**Sin QA física Android, benchmark FPS, batería o firma persistente verificados.** CI confirma lógica y capacidad de exportar, NO experiencia completa ni lanzamiento comercial.


## Reconciliación de la automatización y prueba de iniciativa — 2026-11-12

- La automatización horaria identificó la PR #114 (24 juegos de economía), creada contra una base anterior y con conflictos. Su matriz de **3 mapas × 2 iniciativas × 2 nieblas × 2 fuerzas (entrenamiento/simétrica)** se ha reconstruido en `tests/test_economy_self_play.gd` directamente sobre el `main` posterior a #128 y la biblia de campaña #127, manteniendo contabilidad exacta, capturas, movimientos visibles y guardados. No se realiza una fusión ciega de la rama obsoleta.
- La prueba de economía expande las seis partidas existentes a 24 sin alterar la formación, los costos ni las reglas del motor. Reporta victorias por bando para entrenamiento y fuerzas simétricas; ampliar la muestra no convierte por sí solo los resultados en una medida estadística de torneo.
- `tests/test_initiative_experiments.gd` ejecuta 32 partidas modernas simétricas con relés —dos mapas, dos modos de niebla, ambas iniciativas y cuatro hipótesis de créditos iniciales adicionales al jugador segundo (0/150/300/600). **Sólo modifica estados locales de prueba** y registra resultados: no concede dinero extra en el juego instalado ni modifica el balance v0.1. Elegir una compensación exige evidencia y pruebas de experiencia humana.
- **Verificado:** CI Godot `43241069632` SUCCESS y exportación Android ARM64 `43241069693` SUCCESS. En la matriz de 24 partidas: 18 victorias de quien inicia y 6 de quien responde; 196 compras, 76 capturas y 37,800 créditos gastados. El modo entrenamiento favoreció azul 10–2; el simétrico repartió victorias de color 6–6.
- **Experimento de iniciativa (72 partidas, sólo test):** compensaciones de 0, 150, 300 y 600 créditos extra al segundo jugador dieron todas 8–0 al iniciador, con decisiones iniciales idénticas. Umbral de relés 5, 7 y 9: 8–0; umbral 12 y 15: 6–2, a cambio de más fases. Ninguna variante se ha aplicado al juego. Se prioriza probar *puntos diferidos por tenencia de relés* como potencial contraestrategia antes de adoptar un umbral arbitrario.
- **NO EJECUTADO:** pruebas físicas en Android y firma persistente. La automatización sólo había registrado un diagnóstico de la PR #114; el nuevo PR conserva la matriz en código actual sin sus conflictos.


## Aperturas controladas y verificación competitiva (2026-11-12)

- **Resultado negativo, registrado:** PR #130 investigó puntuar un relé solo tras conservarlo hasta el siguiente turno propio, con el campo opcional score_on_hold. La suite específica pasó, pero en 8 partidas modernas con dos mapas/niebla ambos iniciadores, **8/8 siguieron favoreciendo al primero** mientras las fases agregadas crecieron de 48 a 64. La PR fue cerrada SIN integrar; no hay modificaciones a la regla vigente, ni al balance v0.1.
- **Alternativa de producto:** la nueva selección de inicio permite elegir Azul (jugador) o Rojo (IA/segundo jugador) antes de confirmar una partida. Si empieza la IA, su primer turno se resuelve exactamente una vez por las reglas normales y después el turno vuelve al humano. En modo local de dos jugadores, Rojo puede empezar manualmente. Se guarda normalmente el estado y, con relés modernos, su registro existente first_faction permite restaurar el selector al cargar.
- **Prueba nueva:** tests/test_initiative_start_selector.gd valida confirmación sin borrado anticipado, primer turno real de IA, ausencia de doble turno, economía/guardado, inicio humano, modo local y restauración. **No equiparar alternar el inicio a corregir la ventaja de cada partida individual:** para una competencia futura es necesario disputar rondas con ambas iniciativas o estudiar reglas aprobadas con evidencia mucho mayor. Esta modificación no otorga recursos extra.
- **Pruebas de la selección de iniciativa #131:** `tests/test_initiative_start_selector.gd` PASS; Godot completo `43243859990` SUCCESS y Android ARM64 `43243859710` SUCCESS (artefacto `TARVOKA-Android-debug-arm64` verificado por CI). Se comprobaron confirmación previa, turno rojo IA completo una vez, inicio manual local, pantalla, JSON y restauración. **Android físico: NO EJECUTADO; firma persistente aún pendiente.**


## 2026-11-12 — Inspección de enemigos visibles (QA en rama)

- **Modo de lectura:** tocar una unidad de la facción contraria dentro de la visión propia muestra rol, HP, ataque, defensa, movimiento, visión, dominio y rango mínimo/máximo; el panel no expone combustible, munición restante ni acciones consumidas del enemigo. No modifica combate/IA, economía, guardados o turnos.
- **Mapa táctico:** zona de movimiento posible en azul, calculada con `Rules.reachable` sobre terreno observado y bloqueadores visibles, y zona de ataque desde la **posición actual** en naranja (distancia Manhattan mínima/máxima de la clase y solo celdas visibles). Es una amenaza teórica: **no** supone que el enemigo tenga combustible/munición, pueda actuar, ni que ataque después de desplazarse; unidades sin ataque quedan sin anillo naranja.
- **Niebla:** usar `Visibility.observed_state` y `visible_cells` del jugador, nunca posiciones ocultas o contactos viejos. No dar información desde un toque a una unidad fuera de visión. La ficha se limpia al cancelar, cambiar de unidad, comenzar partida, terminar turno o cargar.
- **Combate:** cuando una unidad azul seleccionada tiene un ataque válido al enemigo, preserva el paso de previsualización, doble toque o botón Confirmar. Al tocar enemigo no atacable se consulta su ficha, no se genera orden ilegal.
- **Pruebas agregadas:** `test_enemy_intelligence.gd` (sin filtración de niebla, radio mínimo de artillería, no armas, no mutación) y `test_enemy_inspection_ui.gd` (toques, panel, rangos, cancelación, disparo legal, transición). Godot CI y exportación Android deben pasar antes de integrar; el teléfono físico se prueba después.


## 2026-11-12 — Distancia de movimiento y armas en nuestras unidades

- Al tocar una unidad **propia que todavía pueda actuar**, el tablero muestra simultáneamente **azul** (movimiento legal con coste/combustible/obstáculos), **naranja** (área potencial del arma desde la casilla ACTUAL, por alcance mínimo/máximo y dominio permitido) y **rojo** (enemigos actualmente visibles a los que se puede atacar legalmente). Un arma de rango mínimo 2 no resalta la casilla adyacente; las armas dirigidas solo al mar no resaltan terreno terrestre.
- La cobertura naranja es una **previsualización estática de disparo**: no equivale a la suma movimiento + disparo, no ejecuta órdenes ni indica que haya un enemigo en esa casilla. Se limita a casillas visibles con niebla; sin munición, sin ataque convencional o después de agotar el turno, no se muestra como acción disponible.
- El panel de estadísticas de la unidad seleccionada explica los tres colores. Se conserva el sistema de doble toque o Confirmar para ataques reales y la inspección de enemigos visibles que ya funciona. El motor, la economía, el balance v0.1 y los guardados no se modifican.
- Pruebas nuevas: `tests/test_friendly_weapon_coverage.gd` verifica artillería, infantería, objetivos terrestres/aéreos/navales, límites, ammo y niebla. `tests/test_friendly_weapon_ui.gd` verifica selección táctil, panel, tres capas, confirmación, cancelación e inspección enemiga. Integrar solo después de CI completo Godot y exportación Android ARM64.
- La integración visual isométrica se desarrolla en PR independiente #139; esta adición utiliza el render rectangular actual y una función de reglas reutilizable. Al integrar el renderizador isométrico deberá dibujar también `selected_weapon_coverage()` sin confundir la cobertura con órdenes atacables.

2026-11-22 — PR #673 auditor de recursos: agregadas regresiones de enlace simbólico que escapa del proyecto y recurso .tres con UTF-8 inválido (`tools/test_check_resource_paths.py`, commit 07c8c784). Estado: NO EJECUTADO para nuevas pruebas Python, auditoría completa, Godot y Android físico. Ejecutar `python3 -m unittest discover -s tools -p 'test_check_resource_paths.py'` y `python3 tools/check_resource_paths.py .`; no activar como gate antes de revisar falsos positivos.

2026-11-22 — PR #673: corregida regresión UTF-8 para escribir bytes realmente inválidos (`bytes((0xff, 0xfe, 0x80))`); antes el literal escapado producía texto ASCII y la prueba daba un falso negativo. Commit `307609eb0d7623c27a52744c4ad42651344a96e1`. Python unittest/auditoría completa: NO EJECUTADO (el entorno de ejecución no pudo resolver github.com para clonar la rama); Godot 4.3 y Android físico: NO EJECUTADO. No integrar como gate sin correr pruebas y auditar falsos positivos.

2026-11-22 — PR #673 auditor de recursos: corregidos tres literales de fixtures de enlaces simbólicos en `tools/test_check_resource_paths.py` para usar saltos de línea reales (`\n`) en vez de los caracteres literales barra invertida+n. Esto evita que el analizador ignore la segunda declaración `ext_resource` del caso alias válido + alias roto. Commit de código `80a5251830638bdf9a843bd343fddf79235d0120`. **PASÓ:** escritura GitHub. **NO EJECUTADO:** pruebas Python y auditoría completa (clon local bloqueado por DNS), Godot 4.3, Android físico y revisión visual. No se modifica gameplay ni se fusiona PR.

2026-11-22 — PR #673: el auditor ahora rechaza `ext_resource` con rutas fuera de `res://` (por ejemplo `user://`, rutas absolutas y `res:/` mal escrito) en vez de ignorarlas silenciosamente. Prueba añadida: `test_external_resources_reject_non_project_schemes`. Commits `3417f9ee`, `e23e024b`, `54492d79`. **NO EJECUTADO:** Python unittest, auditoría integral, Godot 4.3 y Android físico; el entorno local no resuelve github.com. Requiere ejecutar `python3 -m unittest discover -s tools -p 'test_check_resource_paths.py'` y `python3 tools/check_resource_paths.py .` antes de integrar; verificar falsos positivos de rutas especiales.

2026-11-22 — Auditor de recursos PR #673: se agregó detección de declaraciones `ext_resource` sin atributo `path` y prueba `test_external_resource_without_path_is_reported` que exige continuar el análisis de las referencias siguientes. Commits `0f81f520` y `b6d86a3d`. PASÓ: publicación de código y prueba mediante GitHub. NO EJECUTADO: unittest Python, auditoría completa, Godot 4.3, Android físico y revisión visual. Bloqueo: entorno local no resuelve github.com para clonar; no equivale a fallo de prueba. Próximo: ejecutar `python3 -m unittest discover -s tools -p 'test_check_resource_paths.py'` y `python3 tools/check_resource_paths.py .`, corregir hallazgos antes de usarlo como gate de CI.


2026-11-22 — Auditor de recursos PR #673: diagnóstico de referencias externas ahora incluye línea exacta `archivo.tscn:N` (commit 45c1daed). Nueva regresión `test_errors_include_exact_declaration_lines` para recurso inexistente y declaración sin path (commits 921221ad, 55ec70e9). Estado: código publicado; unittest y auditoría completa NO EJECUTADO (clon local sin DNS); Godot/CI NO CONFIRMADO; Android NO EJECUTADO EN DISPOSITIVO. Ejecutar `python3 -m unittest discover -s tools -p 'test_check_resource_paths.py'` y `python3 tools/check_resource_paths.py .` antes de integrar.

2026-11-22 resource auditor cache exclusion: `.godot/` and `.git/` generated/internal scene files are excluded from source asset scanning; a regression asserts source scenes are still audited. Commits cf97d43c and d56e7008 on PR #673. Python unittest and whole-project audit: NO EJECUTADO (local GitHub DNS unavailable); Godot/Android: NO EJECUTADO EN DISPOSITIVO. Run `python3 -m unittest discover -s tools -p 'test_check_resource_paths.py'` and `python3 tools/check_resource_paths.py .` before merge.

2026-11-22 — PR #673: auditor de recursos ahora señala IDs `ext_resource` duplicados dentro de una misma escena (`archivo:línea`); IDs iguales en escenas distintas son válidos. Prueba unitaria nueva en `tools/test_check_resource_paths.py`. NO EJECUTADO: unittest, auditoría integral, Godot 4.3, Android físico. No activar como gate de CI antes de validar falsos positivos.

2026-11-22 — PR #673: corrección crítica del auditor: `ID_ATTRIBUTE` era utilizado pero nunca definido, provocando `NameError` al inspeccionar cualquier `ext_resource` (commit b043c1c8). Se añadió el patrón para atributos `id` sin depender de su orden. PASÓ: prueba local aislada de dos variantes de orden de atributos con Python 3. NO EJECUTADO: batería completa de 11 pruebas y auditoría integral (clon bloqueado por DNS de github.com), Godot 4.3 y Android físico. Mantener PR en draft hasta ejecutar pruebas sobre rama real; no integrar en CI todavía.


## 2026-11-22 — Auditor de recursos: ejecución CI dedicada
- PR #673: nuevo `.github/workflows/resource-path-audit.yml` en rama de trabajo, commit `d9a6ae60bc33cd3a350ce2b71f969317f4272a8b`.
- Ejecuta 11 pruebas Python `unittest` y auditoría real de escenas `.tscn`/`.tres` sobre checkout en GitHub Actions; no requiere clonar localmente ni Android.
- Estado al registrar: NO EJECUTADO / sin workflow run confirmado para el commit. No afirmar éxito hasta inspeccionar conclusión y logs. Si falla la auditoría, revisar recursos generados y falsos positivos antes de integrar.
- Android físico: NO EJECUTADO EN DISPOSITIVO. No se modifican reglas de juego ni se genera APK.

2026-11-22 — Auditor de recursos, PR #673 (rama sin fusionar): `tools/check_resource_paths.py` ahora informa `ext_resource` con `id` ausente o vacío, incluyendo línea; `tools/test_check_resource_paths.py` añade regresión para ambos casos y un ID válido. Total esperado: 12 pruebas. PASÓ: commits de fuente publicados. NO EJECUTADO: batería Python completa, auditor sobre escenas reales, Godot/CI nuevo y Android físico; el entorno de ejecución no resuelve github.com para clonar. No convertir en gate ni fusionar sin comprobar resultados de Actions. No se cambió gameplay.

2026-11-22 — PR #673: auditor rechaza escenas `.tscn`/`.tres` enlazadas simbólicamente fuera del árbol del proyecto antes de leer su contenido; regresión `test_scene_symlink_outside_project_is_rejected` añadida (13 casos declarados). PASÓ: commits publicados. NO EJECUTADO: batería Python, auditoría de recursos, Godot 4.3, Android físico. No interpretar código publicado como test verde.


### 2026-11-22 — Auditor de recursos: cobertura de PR
- Workflow `.github/workflows/resource-path-audit.yml` actualizado para ejecutar `pull_request` sin filtro `paths`: cambios exclusivos de escenas `.tscn`, recursos `.tres` o assets también deben disparar el auditor una vez que el workflow exista en la rama base. Antes, solo cambios de herramientas/workflow lo activaban, dejando pasar referencias rotas en PR de arte.
- Commit de workflow `a87b3a723d267e4872e6d92e1bbd5b613f248427`. Publicación: PASÓ. GitHub Actions para ese commit: NO CONFIRMADO (consulta devolvió cero ejecuciones); suite Python y auditoría del checkout: NO EJECUTADO. Android: NO EJECUTADO EN DISPOSITIVO. No fusionar sin CI.

2026-11-22 — Resource path auditor (PR #673): added cyclic `.tscn` symlink handling (report `unresolvable scene symlink` rather than raising `RuntimeError`/`OSError`) and regression `test_cyclic_scene_symlink_does_not_crash_audit` (14 defined tests). Commits 5a181d25 and 8395b9bb. Source publication PASÓ; Python unittest, repository-wide audit and CI on new head NO EJECUTADO at documentation time. Android físico NO EJECUTADO EN DISPOSITIVO; no gameplay or visual change. Do not merge until executable checks pass.

## 2026-11-22 — CI real auditor #673: symlink circular
- GitHub Actions run `45058684405` (merge ref `78c3f53`): 14 pruebas ejecutadas; **13 PASARON, 1 FALLÓ** (`test_cyclic_scene_symlink_does_not_crash_audit`). El fallo real devolvía `unreadable: [Errno 40] Too many levels of symbolic links` en vez del diagnóstico esperado `unresolvable scene symlink`.
- Corrección en `tools/check_resource_paths.py`: `scene.resolve(strict=True)` para que el bucle de symlinks genere `OSError` en la resolución y sea capturado por la ruta de diagnóstico ya probada. Commit `c2ec97e9`.
- **PENDIENTE DE NUEVA CI**: ejecutar las 14 pruebas y auditoría integral sobre el nuevo commit; no afirmar PASS hasta leer el run posterior. Godot/Android físicos NO EJECUTADO EN DISPOSITIVO; sin cambios de jugabilidad.

2026-11-22: Resource audit CI run 45064805400 SUCCESS on commit 8557d265 (14 Python tests and repository audit). Follow-up regression: cyclic `ext_resource` target symlink now reports a missing resource instead of risking an uncaught resolution exception; 15th test added. New commit CI pending. Android physical: NO EJECUTADO EN DISPOSITIVO. Visual QA: PENDIENTE DE REVISIÓN VISUAL.

2026-11-22 17:06 EST — PR #673: auditor de recursos tolera ValueError de rutas externas con NUL, registra diagnóstico y sigue inspeccionando recursos posteriores. Prueba de regresión test_nul_in_external_resource_path_is_diagnostic_not_crash añadida (16 pruebas definidas). Commits 740d21e5 y e6964943. CI posterior: NO EJECUTADO/pendiente de evidencia; Godot 4.3: NO EJECUTADO; Android físico: NO EJECUTADO EN DISPOSITIVO. Sin cambios de gameplay.

### 2026-11-22 — Resource audit NUL regression repair
- CI run [45075891954](https://github.com/edwinrodri12/Tarvoka/actions/runs/45075891954) failed **1/16** tests: the NUL fixture wrote literal `\\x00` and `\\n` sequences, so the auditor correctly rejected the backslash path and never saw a second declaration.
- Commit `0eac705536d2ce517dec05604436d65e5d3e9e53` changes the fixture to write an actual NUL character and real line breaks. Expected diagnostics: two missing resources on separate source lines, without a crash.
- **NO EJECUTADO** after this fix: full Python test suite and complete resource audit; wait for CI evidence before marking PASS. Android physical: **NO EJECUTADO EN DISPOSITIVO**. No gameplay or visual changes.

2026-11-22 — PR #673: corregido `test_nul_in_external_resource_path_is_diagnostic_not_crash` para insertar `chr(0)` real en el fixture, en vez de los cuatro caracteres literales `\\x00`. Commit de prueba `b32035d0e0c44abb175ce10bd2beabe9e9a880c9`. La prueba ahora ejercita la ruta `ValueError` de `pathlib` prevista por el auditor; no se alteran reglas de juego. CI del nuevo commit: NO CONFIRMADO; Android físico: NO EJECUTADO EN DISPOSITIVO.

## 2026-11-22 — Resource auditor CI syntax regression
- GitHub Actions run 45086794087 FAILED before collecting tests: `SyntaxError` in `tools/test_check_resource_paths.py:213` (two adjacent expressions, not two literal strings, in NUL-path fixture).
- Fixed by explicitly concatenating the generated NUL-path declaration and the following missing-path declaration (`+`). Commit `7fa959763973f1ebb46456b5376938ca084859ee` on draft PR #673.
- Prior Android export and Godot headless checks on the preceding PR head passed (runs 45086794058 and 45086794065); those do **not** validate this new test edit.
- PENDING: rerun 16 Python tests and full resource audit on new commit; Android physical **NO EJECUTADO EN DISPOSITIVO**. Do not merge until CI green.

## 2026-11-22 — Resource path control-character validation (PR #673)
- `tools/check_resource_paths.py` now classifies ASCII control characters (including NUL, tab, DEL) in `res://` paths as `invalid resource path` before filesystem resolution. This is a static validation change, not gameplay or rendering.
- `tools/test_check_resource_paths.py` adds positive/negative coverage: invalid NUL/tab declarations must produce two diagnostics; a valid script path in the same scene must remain accepted.
- Commits: `29c1e41c` (auditor), `14f5ae1c` (regression). **CI for these commits: NOT YET VERIFIED**; run Python unittest and full project resource audit. **Android device: NO EJECUTADO EN DISPOSITIVO.**
