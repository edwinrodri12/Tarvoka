# TARVOKA — relevo técnico y criterios de publicación (2026-12-15)

**Estado: candidato técnico, no apto aún para publicación.** Mantener Godot 4.3 como motor de producción hasta aprobar expresamente otra versión. Este registro no autoriza publicar, gastar, eliminar ramas ni desinstalar aplicaciones con datos de jugadores.

## 1. Referencias y evidencia de origen
- main: b24c4c41435103534de470ebf3cb578387591f3c.
- Integración jugable: integration/qa-playable-43-b24c4c4, 9e48d969a1fb2a6cad1dc5582354b7ca14fb4e3d, 25 commits por delante y 0 por detrás de main al consultar. El último commit registra evidencia; fuente de compilación anterior: a5ee51f110031b57f413bb0bff557370e89beabb.
- Registro rector de esa ejecución: docs/REVISION_INTEGRAL_43.md; consultar además BACKLOG.md, NEXT_RELEASE.md, ANDROID_SIGNING.md y los registros propios de cada frente. Las 107 pruebas seleccionadas favorables y 192 capturas son evidencia histórica de Codex, no nuevas ejecuciones de este agente ni certificación exhaustiva. Se documentan 50 escenas de campaña, 29 roles del visor, 43 temas y 67 recursos SFX (18 bucles).
- APK auditada: com.edwinrodri12.tarvoka, v0.1.0, versionCode 1, minSdk 21, targetSdk 34, ARM64, 116592994 bytes, SHA256 10e440ee50c39fb2bda646d2c61e574d55db64af011028fb8df17f1ba7715728. Firma debug; no prueba física nueva. libgodot_android.so y libc++_shared.so: PT_LOAD mínimo 4096; el requisito estricto de 16 KiB falla. Un nuevo zipalign no corrige segmentos ELF.
- No se localizaron ejecuciones push/PR para el SHA 9e48d96 en la consulta realizada. No inferir que no existan resultados para otros commits.
- Herramientas disponibles aquí: Python y Git; sin motor Godot, SDK/adb, KVM ni checkout conectado a GitHub por red. Se trabajó mediante API de archivos/commits y copias locales verificadas por hash. No se compiló APK/AAB ni se ejecutó dispositivo.

## 2. Cambios de este frente, aislados sobre 9e48d96
Rama qa/release-readiness-20261215. Sin modificar main ni integración.
- 11a758020a3762a1bbcec31c9df894462cec265b: tools/verify_android_release_bundle.py; validación ZIP/AAB, identidad, SDK, versión, no depurable, permisos, bibliotecas ARM64, PT_LOAD de 16 KiB, PAGE_ALIGNMENT_16K, bundletool validate y recibo SHA256. No acredita firma comercial, instalación, prueba física ni aprobación Play.
- 745f7ef9d51d9956e749cd67e8dfebbd228bad40 y 11d3372dc58138b9acd1ef9b756264ce1d658731: tools/test_verify_android_release_bundle.py, 15 casos sintéticos; ajuste de warning.
- 8eb89b41d8f83c7242592ca48cb249183e384cb1: tools/prepare_android_release_experiment.py; genera preset temporal Gradle API 36, APK/AAB, ARM64, min SDK explícito, versionCode mayor, sin sobrescribir origen/destino ni copiar credenciales. No altera el preset comercial.
- 5e216399e9554ea91921f5b5637056b64574661a: tools/test_prepare_android_release_experiment.py; 10 casos.
- bd98dd5db0cccaf3cc62d7e2c5b8f439fdfe7264: .github/workflows/android-release-preflight-fixtures.yml, CI de host manual/PR por rutas, permisos de lectura, sin secretos. Ejecución remota no certificada.
- Validación local real: 25/25 pruebas nuevas, con warnings de deprecación convertidos a errores; hashes Git de los scripts coinciden con los blobs remotos. No sumar a las 107 pruebas de Codex como una única ejecución. El workflow también ejecutará la suite ELF anterior, no incluida en esas 25.

## 3. Requisitos externos consultados (2026-12-15)
- Google Play: nuevas apps y actualizaciones ordinarias target API 36 desde 2026-08-31; confirmar excepciones y cambios justo antes de publicar: https://support.google.com/googleplay/android-developer/answer/11926878
- 16 KiB: https://developer.android.com/guide/practices/page-sizes ; comprobar ELF y empaquetado, también APK entregados desde AAB; preferir AGP 8.5.1+ y NDK r28+ cuando corresponda.
- Godot 4.5 incorporó compatibilidad Android 16 KiB: https://godotengine.org/releases/4.5/ . Godot 4.8 estable publicado 2026-12-10, documentación SDK 36 / NDK r29: https://godotengine.org/download/archive/4.8-stable/ y https://docs.godotengine.org/en/4.8/tutorials/export/exporting_for_android.html . Versión reciente = candidato, no decisión definitiva. Comparar una versión estable intermedia compatible si 4.8 regresa; no reutilizar templates incompatibles con la versión del editor. Opción alternativa: recompilar 4.3 y todas sus dependencias con toolchain compatible, medir coste/mantenimiento.
- Cuenta personal nueva (si aplica, creación posterior al 2023-11-13): prueba cerrada con al menos 12 testers inscritos 14 días consecutivos antes de solicitar acceso a producción: https://support.google.com/googleplay/android-developer/answer/14151465
- Seguridad de datos: https://support.google.com/googleplay/android-developer/answer/10787469 ; AAB/firma: https://support.google.com/googleplay/android-developer/answer/9859348 . No rellenar declaraciones sin auditar comportamiento real y SDK.

## 4. Coordinación: fotografía parcial de ramas/PR, no fusionar por antigüedad
Consultar de nuevo antes de integrar: hay agentes activos y los SHA cambian. Las cifras de solapamiento indican archivos comunes, no conflictos comprobados.
- #1843 IA: ai/initiative-experiments-20261215, e6444054e80e0a38d982f972990e090ab8dc2fe1; borrador sobre integración; 6 archivos, sin coincidencia observada con diff main..integración. Laboratorio aislado, no adoptar cambio de reglas sin aprobación.
- #1842 arte: art/visual-reconciliation-codex-20261215, 2c670dd1fd7f01de7dd343bc827e1f81a95ad28f; sobre integración, 4 archivos, dos coincidencias (BastionStudioAdapter y prueba inventario); conservar rutas y probar visor en GL.
- #1840 hotfix A03, fedf6b1c9bb334dc057895e27e53f3ab0d8180f1, 1 archivo ya tocado en integración; comparar contenido de tests/test_a03_loitering_art_v1.gd, no reaplicar automáticamente. Integración tiene 6f5a0a3 y 9d43882.
- #1839 Android claridad 3D, dbe695f2a1095522d4b47295b8f22e53398f94ce; 37 archivos, 33 coincidencias; conflictos potenciales Main.gd, TouchBoard.gd, Battle3DMapView.gd y BattleTerrain3D.gd. Alto riesgo de perder ajustes de UX/audio/guardado.
- #1838, #1775, #1776 audio/SFX/créditos: contrastar 3507c1a (selección de aea98653208e16279b4ba3b8452a6952a6da0892). #1823 área segura/back y #1762 aislamiento HUD/guardados: conservar semántica de entrada y progreso. #1787 naval: revisión de contratos M04 antes de adoptar.
- qa/audit-converged-3d-api36-build-20261215, 5c2e125c76d20b4db7cdd386a54c5448dc52aaa0: divergente +26/-25 respecto a integración; flujo .github/workflows/audit-a03-converged-3d-api36-build.yml, 4.3/SDK36/NDK28.1 y QA x86. Aprovechar evidencia de manifiesto, gestos, insets y tools/android/TarvokaSafeInsets.java. tools/prepare_android_api36_lab.py fijado en 3511a6809193cc6b8f57a8337776ef6498859328. No equivale a ARM64/16K.
- integration/ost43-api36-session-review-20261215, 59289ab8e63470a9f6a6c565e95f8cbf5911828d: divergente +456/-25; pendiente certificado conjunto; seleccionar cambios y pruebas, NO merge masivo.
- build/android-playtest-20261215, b7c2f26fd0aa84c14e3ecf95551963f882da551d: divergente +1/-25, flujo debug.
- build/android-full-playtest-20261215, 740ef0a5b75a742ce3daed8d7fcc254efd9b5e5f: +141/-25. docs/ANDROID_FULL_PLAYTEST_20261215.md registra compilación local a2d9014ca89b784eeb9e810693e471a2de9538bc, árbol 3578412945f56582a07acb09fd84022f328328d4; APK 116782437 bytes, SHA256 f38a8d3be7066e8537eaa881dd5a92f514844e2450e66d490a534b6ac2322e08, API34/debug; 180 iteraciones Linux, no prueba física. Originales musicales no están todos en Git según ese registro; recuperar bundle exacto 138 archivos SHA256 0b5f49f6d2f5ede6c9d90d59b9ccf1ff6083103b695de7deb4cd5ee7d75bb7f6, run 49477025525 / artefacto 16848339213 (comprobar vigencia). No confundir source kit con masters; verificar 43 OGG y derechos. No reemplazar APK auditada por este build sin identificar SHA.
- UX: ux/player-experience-20261215 estaba inicialmente en 9e48d96. Reconsultar sus commits, arte, audio, IA y online al iniciar Codex. La rama base solo acredita online deshabilitado y mapas locales TV1; no declarar backend público funcional.

### Método seguro de consolidación
1. git fetch origin; git status --short; git log --graph --oneline --decorate --all; guardar SHA completos de cada candidato y registrar alcance/propietario.
2. Crear rama staging nueva desde el último candidato consensuado; no usar main de destino ni reescribir otras ramas. git merge-base, git cherry -v, git diff --name-status base..rama, comparar blobs y patch-id. Revisar solapamientos de Main, export_presets.cfg, project.godot, SaveStore/SaveCodec, UI de batalla, audio, visor y workflows.
3. Revisar merge-tree en copia descartable; adoptar commits seleccionados con git cherry-pick -x cuando proceda; abortar si el conflicto no es interpretable. Registrar commits omitidos y motivo. No hacer checkout global de archivos activos de otro frente. Conservar PR y ramas aunque exista equivalente.
4. Primero fixes de arranque/guardado/importación, después contratos y código de gameplay/UX, arte y audio con sus dependencias; IA experimental detrás de opt-in; online separado hasta pruebas de contrato y seguridad. Reejecutar pruebas de integración por cada grupo; auditoría de recursos al final. La migración de motor se evalúa aparte sobre la integración congelada para evitar confundir regresiones.
5. Incorporar únicamente los commits nuevos de qa/release-readiness-20261215 (no reimportar los 25 de base), si otro frente ya actualizó staging. Mantener registro reproducible de SHA, comandos, logs, estado, pruebas omitidas.

## 5. Orden de ejecución para Codex
P0.1 Reproducir bloqueo 4.3: guardar recibos de APK, manifest, ELF, zipalign y SHA exacto; conservar fallo estricto como evidencia, no desactivar gate.
P0.2 Congelar copia y ensayar motor compatible + templates idéntica versión + JDK/SDK/NDK/AGP documentados. API36, ARM64, AAB no comercial y APK de laboratorio. Verificar compatibilidad de minSdk real (no cambiar soporte definitivo sin evidencia). No editar project.godot ni recursos originales de main; registrar cambios automáticos de importación y diferencias.
P0.3 Correr regresión de arranque, SaveCodec/SaveStore, UI/back/insets, 3D GL, audio lifecycle, 50 capítulos, multijugador local y mapas; comparar 4.3 vs candidato usando los mismos datos y seeds. Revisar Android 16 edge-to-edge/orientación landscape, gestos, tamaños de pantalla y reanudación. Reutilizar pruebas API36 ya existentes.
P0.4 AAB y splits: target >=36 efectivo, PT_LOAD de cada .so >=16384, PAGE_ALIGNMENT_16K, zipalign de APK finales, firma/manifest/versionCode, CRC y auditorías de assets. Instalar/executar en ambientes 4K y 16K sin modo de compatibilidad que oculte defectos. Ninguna plantilla se declara compatible solo por número de versión.
P0.5 Salvaguarda de datos: commits 58baee3, 2cb998d y 74db486 ya trabajaron almacenamiento. SaveStore verifica bytes en staging .tmp, respalda .bak y preserva datos inaccesibles; revisar contratos de reset vs rotación, recuperación, errores de I/O, versiones y límite de escritor único. No afirmar resistencia a corte de energía/fsync sin evidencia. Revalidar versión A→B con mismo firmante, package y versionCode ascendente, fixtures de partidas manual/auto, preferencias, campaña, slot antiguo, archivo truncado/BOM/NUL, recuperación y reanudación. Rechazar actualización de firma diferente; no usar desinstalación como solución.
P1. Medir y optimizar (ver protocolo abajo); eliminar solo recursos demostrablemente no referenciados en export final. Nombres Studio no significan descartables; auditar referencias y licencias. Las 43 OGG suman 78.5 MB de masters: candidato a optimización tras aprobación auditiva y comparación A/B; no destruir originales. No rebajar calidad artística sin pruebas.
P1. CI por capas: fixtures host baratos, Godot headless, GL/Xvfb, export debug no estricto explícitamente etiquetado, gate release estricto independiente, device QA. Conservar logs y recibos incluso al fallar; vincular artefacto a SHA fuente, engine, template, SDK, fingerprint público y hash. Repetir los 107 seleccionados y ampliar casos faltantes, no contabilizar éxitos sin logs.
P1. Consolidación y preparación legal/comercial con los demás cinco frentes; no publicar.

## 6. Comandos orientativos (desde checkout aislado)
```sh
cd tools
python3 -W error::DeprecationWarning -m unittest -v test_verify_android_native_elf test_verify_android_release_bundle test_prepare_android_release_experiment
cd ..
# Crear preset en un archivo nuevo; revisar diff; instalarlo SOLO en copia experimental.
# Ejemplo minSdk 23 y versionCode 2 de laboratorio, NO aprobación de soporte/version comercial.
python3 tools/prepare_android_release_experiment.py --source export_presets.cfg --out export_presets.experimental.cfg --target-sdk 36 --min-sdk 23 --version-code 2 --format aab
python3 tools/verify_android_release_bundle.py --help
# Ejecutar con binario exacto de Godot compatible; preparar dependencias antes.
godot --headless --path . --script res://tools/export_unit_atlas.gd
godot --headless --path . --script res://tools/bake_sfx_bank.gd
godot --headless --editor --path . --import --quit
godot --headless --path . --export-debug Android build/TARVOKA-debug.apk
python3 tools/verify_android_native_elf.py build/TARVOKA-debug.apk --require-16k
zipalign -v -c -P 16 4 build/TARVOKA-debug.apk
aapt dump badging build/TARVOKA-debug.apk
apksigner verify --verbose --print-certs build/TARVOKA-debug.apk
python3 tools/audit_android_studio_boundary.py build/TARVOKA-debug.apk --apk --project . --require-m04-motion
python3 tools/music/verify_ost43.py --apk build/TARVOKA-debug.apk --receipt build/music.json
python3 tools/audit_sfx_pack.py --generated assets/generated/sfx_pcm_v32 --apk build/TARVOKA-debug.apk --reference docs/sfx_pcm_v32_reference.json --output build/sfx.json
java -jar bundletool.jar validate --bundle=build/TARVOKA.aab
java -jar bundletool.jar dump config --bundle=build/TARVOKA.aab
java -jar bundletool.jar dump manifest --bundle=build/TARVOKA.aab --module=base
python3 tools/verify_android_release_bundle.py build/TARVOKA.aab --bundletool bundletool.jar --receipt build/release-preflight.json
# build-apks --device-spec y extract-apks: revisar todos los splits realmente instalados.
# No enviar credenciales por argumentos de logs o al repositorio.
adb shell getconf PAGE_SIZE
adb shell dumpsys meminfo com.edwinrodri12.tarvoka
adb shell dumpsys thermalservice
```
El comando estricto falla de forma esperada con el APK histórico 4.3. No declarar rojo de release como fallo de funcionalidad debug ni viceversa. El auditor ELF de APK monolítica requiere runtime; adaptar auditoría por conjunto para splits (lib puede estar en split ABI, no en base). Verificar todos los splits con apksigner y zipalign; no basta universal APK. bundletool y SDK de versión fijada y verificable.

Pruebas Godot relevantes (ver precondiciones exactas del registro original): test_save_store.gd, test_save_recovery.gd, test_display_preferences.gd, test_display_preferences_invalid_version.gd, test_mobile_safe_cached_transitions.gd, test_android_active_battle_reference.gd, test_android_pending_order_reference.gd, test_ost43_lifecycle.gd, test_ost43_prologue_route_races.gd, test_sfx_unified_actual_main.gd, test_engine_legal_notices.gd, test_3d_multiturn_hotseat.gd, test_studio_model_inventory.gd. Usar godot --headless --path . --script res://tests/<archivo> cuando la prueba lo permita; las visuales requieren GL/Xvfb real, sin sustituir por headless. Aislar XDG y fixtures, no usar guardados personales. Audio: TARVOKA_QA_SOURCE=SHA completo y TARVOKA_QA_ORIGINAL_OST=1 según registro; originales y receipts exactos. Revisar mensajes PASS/errores y código de retorno, no solo exit 0.

## 7. Protocolo físico y rendimiento (pendiente de ejecución)
Matriz: ARM64 gama baja/media/alta, Adreno y Mali, Android mínimo realmente soportado, API34/35/36, al menos un entorno 4 KiB y uno 16 KiB (identificar con getconf PAGE_SIZE; emulador complementa pero no sustituye dispositivo físico). Cortes de red, Wi-Fi/datos y modo avión, navegación gestual y botones, pantallas diferentes. Registrar build SHA, hash APK/splits, modelo, GPU, OS, page size, ajustes y temperatura ambiente.
- Instalación limpia, 10 arranques fríos y 10 cálidos; inicio hasta primer frame interactivo, no solo am start -W. Menús, carga 2D/3D, 50 capítulos automatizados y muestra física por bioma, mapas grandes, cada clase de unidad y efectos, batalla de 30 minutos, salida y vuelta.
- Home/back, multitarea, notificaciones, bloqueo/desbloqueo, suspensión, cambio de orientación si aplicable, presión de memoria, cierre de proceso de fixture, reabrir desde pausa y en turnos humanos/IA. Confirmar/cancelar órdenes pendientes, consumo de movimiento/ataque exactamente una vez, audio sin duplicación, guardados antes y después.
- Actualización A→B: mismo firmante/package, código creciente, backup/exportación de fixtures, comprobar hashes/estado semántico y progreso antes/después; probar recuperación controlada de corrupción y almacenamiento lleno en entorno descartable, no en teléfono personal. No borrar datos reales.
- Capturar P50/P95 de arranque/carga, frame times CPU/GPU y FPS, PSS/RSS y tendencia en 30 min, energía/temperatura/thermal throttling, ANR/crashes y tamaño APK/AAB/descarga por ABI e instalado. Perfetto/FrameTimeline, SurfaceFlinger y monitores Godot; dumpsys gfxinfo por sí solo no representa necesariamente los frames GL. Usar misma escena, semilla, perfil, duración y dispositivo A/B. Logs sin tokens, chat ni datos de usuarios.
- Gate propuesto (no medido ni aprobado como presupuesto de producto): cero crashes/ANR reproducibles, corrupción/pérdida de datos, órdenes duplicadas o regresiones bloqueantes; 30 FPS sostenidos como mínimo de perfil bajo (P95 frame <=33.3 ms como objetivo), objetivo 60 en medio según perfil, no degradación >10% de P95 vs baseline equivalente sin justificación. Sin crecimiento continuo de memoria en ciclos repetidos ni throttling que vuelva injugable. Fijar presupuestos de RAM, arranque y batería después de baseline real. No inventar métricas.
- Priorizar perfilador: draw calls/instancing, texturas, sombras/partículas, nodos y recursos retenidos, audio y cargas perezosas medidas, UI y transiciones, IA y cachés. Cambiar una variable por experimento y conservar calidad/legibilidad.

## 8. Firma y tienda — sin publicación
- AAB release + Play App Signing: distinguir clave de subida de la clave de firma de distribución. Generación y custodia fuera del repo, secretos protegidos de entorno, nunca en PR, logs, recibos o artifacts; respaldos cifrados y plan de recuperación. ANDROID_SIGNING.md ya describe debug persistente opcional en main manual; configuración efectiva no confirmada. PR usa temporal. No migrar datos borrando una app de firma incompatible. Verificar fingerprint y versión con tools/check_android_update_compatibility.py y recibos reales; ensayar canal interno solo con autorización.
- versionCode ascendente para releases y versionName acordado. Definir manifest final y mínimo SDK; permisos mínimos; inventario de dependencias y licencias de engine, fuentes, modelos, sonidos, bibliotecas; créditos accesibles offline. Dos pistas con aprobación artística registrada, 41 pendientes; no declarar derechos sin cadena de titularidad. Mantener original y atribución.
- Privacidad: mapa de datos locales/servidor, telemetría/crashes y terceros reales; propósito, conservación, eliminación, seguridad, menores y contacto; política pública coherente con Data safety, formularios de contenido, anuncios, acceso a app, permisos, clasificación IARC. Si hay cuentas: eliminación de cuenta/datos y mecanismos de comunidad/reportes/bloqueo según funcionalidad. Si online deshabilitado, no prometer características ni declarar datos sin evidencia. Revisar backend TLS, auth, límites, integridad/antitrampas y reconexión en frente online.
- Materiales: título y descripción corta/larga localizados, icono 512x512, feature graphic 1024x500, capturas reales landscape sin mock engañoso, ficha de soporte, privacidad, edad objetivo y categoría. Comprobar requisitos actuales en Play Console y requisitos de cuenta/testers. Ningún alta, compra, envío ni publicación autorizados aquí.

## 9. Inventario de aceptación y estado
| Gate | Estado | Evidencia de cierre requerida |
|---|---|---|
| Referencias e integración base | auditadas parcialmente | revisar nuevos SHA y PR, conflictos resueltos por archivo, suite conjunta |
| API36/16K ARM64 | bloqueado en APK histórica | AAB + splits reales, ELF/ZIP/config, ejecutar 4K/16K |
| Herramientas preflight | implementadas, 25 pruebas host favorables | CI real y recibo AAB real |
| Migración Godot | candidato, no aprobado | comparación 4.3/candidato con regresiones y rendimiento, decisión explícita |
| Guardados/actualización | protección previa, física pendiente | fixtures A→B en dispositivos, recuperación de fallos, firma compatible |
| Rendimiento/arranque/batería | sin baseline físico nuevo | mediciones A/B y objetivos acordados |
| CI integral | pruebas parciales históricas | runs por SHA y gates de release verdes |
| Audio/licencias | incompletas | originales verificados, 41 aprobaciones pendientes, derechos/privacidad |
| Online/comunidad | no certificado comercial | servidor/seguridad/carga/reconexión y flujos finales |
| AAB/firma | pendiente | AAB firmado de manera autorizada, cert y actualización verificada |
| Google Play | no iniciado | fichas legales, materiales, cuentas, pruebas exigidas, permiso del propietario |

**Punto exacto de reanudación:** recuperar esta rama, ejecutar las fixtures y registrar CI; congelar 9e48d96 y preparar un ensayo 16K/API36 aislado con motor/templates compatibles; auditar el AAB y los splits antes de considerar motor definitivo. En paralelo, refrescar los cinco frentes y seleccionar sus commits sin modificar ramas ajenas. Esta fotografía de coordinación no pretende cubrir todos los PR históricos ni sustituye un checkout completo.

## 10. Ensayo de plantilla separado y actualización de coordinación
- Rama **experiment/android-16k-godot48-20261215**, desde el commit de relevo 5caca00c691309fe11592c19e2e0caed6e31639f; commit 3c56a9df9914a985f6f32cb4f4d018e50fda9df6 añade .github/workflows/android-godot48-template-probe.yml.
- Descarga del AAR oficial GDScript release 4.8: https://github.com/godotengine/godot-builds/releases/download/4.8-stable/godot-lib.4.8.stable.template_release.aar . SHA256 oficial a7e308917ebb6e39ef584d4d36b06cd7b5c8cd8b74bb42e9973eb1c079a9c6d9 (https://github.com/godotengine/godot-builds/releases). Descarga directa del entorno falló; no se han inspeccionado los ELF reales.
- CI acotada por rama y ruta, sin credenciales, verifica digest, CRC, nombres y PT_LOAD de cada .so JNI ARM64, produce recibo y no conserva binario. La ausencia de libc++_shared en AAR se declara explícitamente, no equivale a fallo si el runtime nuevo es estático; el AAB final debe justificar cualquier cambio de dependencia frente al baseline (preflight actual exige ambos). No verifica targetSdk ni alineación ZIP de APK, ni ejecución real. Primera consulta de runs push del commit: sin ejecuciones visibles; comprobar posteriormente y si no existe, lanzar manualmente por CLI con acceso autorizado o reproducir comandos en Codex. No se ha iniciado una migración del proyecto.
- Actualización de revisión PR: #1838 audio/ost43-main-candidate-20261214 es borrador sobre main y toca export_presets, project.godot, Main.tscn, TouchBoard, audio, visor, herramientas de exportación; #1775 qa/release-audio-credits-integration-20261213 es borrador sobre main y comparte audio, créditos, escena principal y diagnóstico lifecycle. #1823 qa/api36-safe-ui-back-main-m06-20261214 es borrador apilado sobre qa/api36-safe-embedded-dialogs-20261214 (no cherry-pick sin revisar padres), afecta Main, HomeMenu, SavedMatchesMenu, StoryChapterMenu y pruebas UI. #1762 faro/visual-chrome-qa-profile-20261213 toca únicamente tests/test_visual_chrome.gd; evaluar con guardados aislados. No fusionar automáticamente.
- Segunda ejecución local de las 25 fixtures nuevas: 25/25, con warnings de deprecación como errores. main e integración seguían en la relación original 25/0 tras registrar el relevo. No se han modificado sus archivos.

- Actualización CI: GitHub registró el run 49628589855 para el SHA 3c56a9df9914a985f6f32cb4f4d018e50fda9df6: https://github.com/edwinrodri12/Tarvoka/actions/runs/49628589855 . Estado consultado: queued, conclusión nula. No interpretar como aprobado. Codex debe recuperar el recibo real o diagnosticar el fallo antes de elegir plantilla.

## 11. Continuación: prueba de plantilla real y cadena AAB → splits → dispositivo
- **PASS real de plantilla, 2026-12-15**: run 49628589855, job 152843111318, commit 3c56a9df9914a985f6f32cb4f4d018e50fda9df6. Se verificó el AAR oficial GDScript release Godot 4.8 SHA-256 a7e308917ebb6e39ef584d4d36b06cd7b5c8cd8b74bb42e9973eb1c079a9c6d9. Registros: jni/arm64-v8a/libc++_shared.so, 1374336 bytes, PT_LOAD mínimo 16384; jni/arm64-v8a/libgodot_android.so, 65168288 bytes, PT_LOAD mínimo 16384. CRC correcto, sin bloqueos. cpp_runtime_present=true, elf_probe_passed=true, release_certified=false. Artefacto 16922860098, SHA-256 del ZIP 350a99979cc8c968f63cb0caea4126fa551de048f996d59b0389b008ff933a8e, expira 2026-12-29. https://github.com/edwinrodri12/Tarvoka/actions/runs/49628589855. No declara APK/AAB ni migración aprobados.
- 300e1f710c916635302bef276398bdec8e59cc0f / b9a75bca2fe87ad9bf92ac25a98bd8fca361d3e8: tools/verify_android_release_splits.py + test. 21 casos nuevos favorables; valida identidad, versión, SDK, certificado esperado mediante apksigner, ZIP/ELF 16 KiB, CRC, SHA exacto de cada biblioteca contra el AAB auditado, base sin nativos y conjunto de splits sin duplicados. Base-only; rechaza features nativas hasta definir su política. No demuestra que la selección de splits sea completa, ni la procedencia de recursos no nativos; usar bundletool exacto y conservar recibo de generación.
- f2ad23afbb7a02cc227e85e543cccdaa79281098 / 9ea026df27bf953a9db1f19681d34b823848cd3d: tools/verify_android_installed_splits.py + test. 14 casos favorables con ADB simulado. Solo lectura; exige dispositivo explícito, ABI ARM64, página 4096/16384, compara dos lecturas de hashes de todos los APK instalados; no expone serial ni ruta del dispositivo en recibo. No prueba instalación, ejecución, rendimiento o hardware físico frente a emulador. Si el dispositivo deniega lectura de APK, queda bloqueado: no usar root ni desinstalar.
- b0a21dc9445441fb4f425c26e00c91bf81c3aaf3: actualizada CI host. 60 casos locales (25 previos + 35 nuevos); los hashes Git de las cuatro nuevas fuentes/test coinciden con los blobs remotos. SDK y ADB simulados; no sustituye evidencia real.
- Ejemplo (solo laboratorio, no claves comerciales): generar APKS con bundletool build-apks --bundle=build/TARVOKA.aab --output=build/device.apks --device-spec=device.json, firmar con identidad de QA explícita; extraer mediante bundletool extract-apks --apks=build/device.apks --output-dir=build/splits --device-spec=device.json. Conservar SHA-256 del jar, AAB, APKS y device.json. Verificar la firma esperada del conjunto, no asumir que coincide con la clave de subida de Play.
```sh
python3 tools/verify_android_release_splits.py --bundle build/TARVOKA.aab --aab-receipt build/release-preflight.json --expected-signer "$PUBLIC_CERT_SHA256" --aapt "$SDK_BUILD_TOOLS/aapt" --apksigner "$SDK_BUILD_TOOLS/apksigner" --zipalign "$SDK_BUILD_TOOLS/zipalign" --out build/split-preflight.json build/splits/*.apk
# Tras instalación autorizada en dispositivo de laboratorio (NO borrar datos):
python3 tools/verify_android_installed_splits.py --split-receipt build/split-preflight.json --adb "$ANDROID_HOME/platform-tools/adb" --serial "$QA_SERIAL" --expected-page-size 16384 --out build/device-installed-16k.json
```
- Referencias: https://developer.android.com/tools/bundletool ; https://developer.android.com/guide/practices/page-sizes ; https://docs.godotengine.org/en/4.8/tutorials/export/exporting_for_android.html .
