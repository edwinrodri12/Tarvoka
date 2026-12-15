# TARVOKA — Firma persistente de APK de depuración

## Estado
El flujo de GitHub Actions admite **dos modos**:
1. En `pull_request` y en despachos no autorizados para `main`, genera una firma de depuración **efímera**. Sirve para comprobar exportación, **NO** para actualizar encima de una APK instalada con otra firma.
2. En `workflow_dispatch` ejecutado desde la rama `main`, usa **firma persistente** solo cuando se han configurado los tres secretos completos; si los tres faltan, usa la firma efímera y lo anuncia en los logs. Una configuración parcial provoca fallo explícito.

No se almacena ningún archivo JKS/P12, contraseña o clave privada en Git. El flujo verifica el alias/contraseña, comprueba APK firmada/ARM64 e imprime **solo la huella pública SHA-256** del certificado. El almacén temporal se borra del runner.

## Configuración manual requerida (NO realizada por CI)
Conservar una copia privada y duradera de la clave fuera del repositorio; si se pierde, no será posible firmar futuras actualizaciones compatibles. Usar JDK/keytool para generar una clave nueva con alias único y contraseña fuerte. La contraseña de la clave debe coincidir con la del almacén para este flujo de exportación debug.

Ejemplo interactivo (no escribas contraseñas en argumentos de línea de comandos):

```bash
keytool -genkeypair -keystore tarvoka-debug.jks -alias tarvoka-debug -keyalg RSA -keysize 3072 -validity 10000 -dname "CN=TARVOKA Debug,O=TARVOKA Development,C=US"
```

En GitHub, abrir los secretos de **Actions** del repositorio y configurar:
- `TARVOKA_DEBUG_KEYSTORE_BASE64`: contenido íntegro del archivo keystore codificado en base64, en una sola línea (ejemplo Linux: `base64 -w 0 tarvoka-debug.jks`). **Tratar como secreto**, nunca subirlo a commits, issues, logs o mensajes.
- `TARVOKA_DEBUG_STORE_PASSWORD`: contraseña fuerte del almacén (y de la clave).
- `TARVOKA_DEBUG_KEY_ALIAS`: alias de la clave (p. ej. `tarvoka-debug`).

Los valores solo se usan al ejecutar manualmente el workflow `TARVOKA Android debug APK` seleccionando **main**. No están disponibles para el código de los PR. Tras la ejecución, comprobar en el log `Debug signing identity mode: persistent` y guardar la huella pública del certificado; repetir manualmente y verificar **la misma huella**. Solo entonces considerar la firma estable en CI.

## Límites
- **Sin secretos configurados, la firma persistente NO está activa**. Que el pipeline pase en `pull_request` solo demuestra la ruta efímera.
- La primera APK firmada con una clave **nueva** puede no instalarse encima de una APK previa con firma efímera, aunque el `applicationId` coincida. Una desinstalación podría borrar datos `user://`. Confirmar la política de respaldo/restauración antes de migrar dispositivos.
- Firma de depuración para pruebas, **no** equivale a la firma/publicación comercial en tiendas.
- Falta prueba Android física: actualizar en el mismo dispositivo entre dos compilaciones manuales firmadas con la misma clave, manteniendo partidas y autoguardado.

## Procedimiento de comparación de actualizaciones (QA integrado)

Este procedimiento complementa, no reemplaza, la prueba de actualización física.
Estado comprobado el 10 de diciembre de 2026: las siguientes piezas ya están
integradas en main. Los resultados corresponden al candidato exacto de cada PR.

| PR | Commit de integración | Evidencia |
| --- | --- | --- |
| [#1606](https://github.com/edwinrodri12/Tarvoka/pull/1606) | `d0ad3200` | 28 pruebas de identidad y firma única; exportación real |
| [#1601](https://github.com/edwinrodri12/Tarvoka/pull/1601) | `5ee309bc` | 14 pruebas del comparador de metadatos |
| [#1608](https://github.com/edwinrodri12/Tarvoka/pull/1608) | `e7c4c9a7` | 9 pruebas de procedencia y revalidación de recibos |
| [#1613](https://github.com/edwinrodri12/Tarvoka/pull/1613) | `fce4a37c` | 5 comparaciones con firmas reales SDK; [run 48599854555](https://github.com/edwinrodri12/Tarvoka/actions/runs/48599854555) |
| [#1614](https://github.com/edwinrodri12/Tarvoka/pull/1614) | `873b6f92` | 16 pruebas del informe con evidencia exacta; [run 48599023040](https://github.com/edwinrodri12/Tarvoka/actions/runs/48599023040) |
| [#1617](https://github.com/edwinrodri12/Tarvoka/pull/1617) | `1c34f3c9` | 11 pruebas de procedencia/dispatch; [run 48600194759](https://github.com/edwinrodri12/Tarvoka/actions/runs/48600194759) |
| [#1618](https://github.com/edwinrodri12/Tarvoka/pull/1618) | `ed1710e0` | 8 pruebas ELF y cabeceras AArch64 de las dos bibliotecas reales; [run 48600467347](https://github.com/edwinrodri12/Tarvoka/actions/runs/48600467347) |
| [#1620](https://github.com/edwinrodri12/Tarvoka/pull/1620) | `3df347af` | 9 pruebas SDK, 35 pruebas combinadas, exportación real y 5/5 CI; [run 48603930541](https://github.com/edwinrodri12/Tarvoka/actions/runs/48603930541) |
| [#1625](https://github.com/edwinrodri12/Tarvoka/pull/1625) | `b469e84c` | 31 pruebas de identidad, 10 SDK y 6/6 CI; [exportación 48614236008](https://github.com/edwinrodri12/Tarvoka/actions/runs/48614236008) confirmó la coincidencia con el certificado preparado |

La certificación de los PR #1613/#1614/#1617/#1618 fue 15/15 flujos de CI.
Las suites sucesivas de cada familia se amplían, no son casos independientes
para sumarlas sin deduplicar. Las APK de fixture firmadas son no jugables.
La exportación real comprueba `libc++_shared.so` y `libgodot_android.so`,
pero una cabecera ELF válida no prueba carga en dispositivo.
Nada de lo anterior acredita una clave persistente configurada, una
comparación manual de dos builds de entrega ni la migración de partidas.

### Preparación de los artefactos

1. Ejecutar `TARVOKA Android debug APK` manualmente en main para cada una de
   las dos revisiones que se quiera comparar. Usar la clave persistente
   autorizada si se pretende actualizar sin desinstalar. No compartir secretos.
2. En ambas ejecuciones exitosas, comprobar que existan los artefactos
   `TARVOKA-Android-debug-arm64` y `TARVOKA-Android-debug-identity`.
   Descargar y conservar ambos juntos, etiquetados por ID de ejecución e intento.
   El pipeline los retiene durante 14 días; un artefacto expirado no es
   recuperable por el comparador.
3. No confundir una APK de un PR con una entrega apta para actualizar. Las
   exportaciones de PR normalmente tienen una identidad efímera diferente.
   No usar un recibo de otra APK aunque proceda de la misma revisión.

### Comparación offline

Extraer los ZIP en carpetas separadas, por ejemplo `previous/` y
`candidate/`. Desde la raíz del repositorio:

```bash
python3 tools/check_android_update_compatibility.py \
  --old-apk previous/TARVOKA-debug.apk \
  --old-receipt previous/TARVOKA-debug.identity.json \
  --new-apk candidate/TARVOKA-debug.apk \
  --new-receipt candidate/TARVOKA-debug.identity.json
```

El comprobador exige que el tamaño y SHA-256 de cada APK coincidan con su
recibo de CI. Evalúa el identificador de paquete, el certificado y la versión:

| Código de salida | Interpretación y actuación |
| --- | --- |
| 0 | Metadatos compatibles; pasar a pruebas físicas, no declarar actualización verificada. |
| 1 | Incompatibilidad detectada: revisar `PACKAGE_CHANGED`, `CERTIFICATE_CHANGED` o `VERSION_DOWNGRADE`. No desinstalar ni forzar instalación. |
| 2 | Evidencia inválida, incompleta o contradictoria. Recuperar los artefactos correctos y repetir la comparación. |

Dos APK con igual versión pueden ser compatibles a nivel de metadatos.
Si `same_apk_bytes` es verdadero, no se han comparado dos binarios diferentes.
Los campos `previous_evidence` y `candidate_evidence` del informe conservan
SHA-256, tamaño, paquete, versión, certificado público, commit, ejecución e
intento de cada binario. Guardar el informe junto a ambos recibos y APK.
El comparador offline valida metadatos/bytes, no vuelve a verificar
criptográficamente la firma. Ningún resultado certifica que el sistema de
guardado migre correctamente.

### Comparación en GitHub Actions

En Actions, abrir `TARVOKA compare Android release artifacts`, elegir
`main` e introducir los IDs numéricos de dos ejecuciones manuales de
exportación exitosas y distintas. No introducir IDs de artefacto ni de job.
Un despacho desde una rama distinta de main o con IDs inválidos/iguales
falla explícitamente antes de la descarga; no es un resultado compatible.
El flujo comprueba repositorio, rama, SHA, intento y procedencia de cada
recibo; después vuelve a verificar las firmas y los manifiestos con las
herramientas Android SDK antes de ejecutar el comparador. Conserva el
informe de compatibilidad cuando el resultado es 0 o 1. Un fallo de
procedencia, descarga, firma o evidencia detiene el flujo antes de aceptar
el par. No publica una nueva APK ni usa la clave privada.
Desde #1620, ambas APK descargadas deben superar además la verificación de
cabeceras ELF. Desde #1625, la exportación exige que la firma de la APK
coincida con el SHA-256 del certificado público DER obtenido de la clave
preparada antes de Godot. La comprobación se ejecuta antes de publicar el
recibo, tanto para el modo efímero como para el persistente si se configura.

### Validación de persistencia en emulador (integrada y certificada)

El [PR #1627](https://github.com/edwinrodri12/Tarvoka/pull/1627) se integró
en `a1770340` tras 4/4 flujos CI. Dos APK de QA x86_64 de la misma revisión,
versiones 1 y 2 (0.1.0 → 0.1.1), con paquete independiente
`com.edwinrodri12.tarvoka.updateqa` y una clave descartable común, se
instalaron en Android API 33. El [run 48614826271](https://github.com/edwinrodri12/Tarvoka/actions/runs/48614826271)
(job 149396693010, artefacto 16439291428) certificó la actualización sin
desinstalar, las cuatro huellas de archivos intactas antes del primer
arranque v2, lectura de la partida manual/autosave/backup/preferencias,
acción legal y relanzamiento exacto.

El [PR #1631](https://github.com/edwinrodri12/Tarvoka/pull/1631) se integró
en `3403d357` tras 4/4 flujos CI. El [run 48618870401](https://github.com/edwinrodri12/Tarvoka/actions/runs/48618870401)
(job 149411330086, artefacto 16440127328) confirmó los dos rechazos reales
del instalador: `INSTALL_FAILED_UPDATE_INCOMPATIBLE` y
`INSTALL_FAILED_VERSION_DOWNGRADE`. Después de cada rechazo se verificaron
la versión instalada y los cuatro hashes de datos; además se repitieron
los dos installs compatibles, la acción y el relanzamiento.

No se borraron datos ni se desinstaló el paquete. Los artefactos contienen
recibos, logs y hashes de QA, no partidas personales ni claves.
El preflight local previo de ADB simulado no equivale a evidencia Android;
los resultados de arriba sí provienen del emulador ejecutado por CI.
Estos ensayos no prueban migración entre revisiones distintas, ARM64 físico
ni persistencia de la clave de entrega.

### Frontera de recursos de APK (integrada)

El [PR #1634](https://github.com/edwinrodri12/Tarvoka/pull/1634) se integró
en `dc4334eb` con 4/4 CI y cinco pruebas del auditor. El
[run 48620412153](https://github.com/edwinrodri12/Tarvoka/actions/runs/48620412153)
confirmó 964 recursos de la APK jugable, y
[48620412140](https://github.com/edwinrodri12/Tarvoka/actions/runs/48620412140)
960 entradas del ZIP de datos de Godot: escena Main, nueve sprites HQ,
sin las fuentes de estudio ni ejecutores QA prohibidos. El flujo de
exportación bloquea la publicación del recibo si falla el auditor.

### Migración entre revisiones (integrada y certificada en emulador)

El [PR #1635](https://github.com/edwinrodri12/Tarvoka/pull/1635) se integró
en `bd97c9de` tras 5/5 flujos CI del candidato `38e231dc`.
El [run 48633987159](https://github.com/edwinrodri12/Tarvoka/actions/runs/48633987159)
(job 149465211943, artefacto 16450104872) comparó dos árboles separados:
histórico `02a385a37ba5cfc8c756a7c9b329e92f8c637623` (4 dic)
y checkout de integración real `4dbca72fe3c007e88fd13bb7a286f2458e7a80fc`
(merge de `f936b404` con el head `38e231dc`). SaveStore, SaveCodec y
BattleSession difieren; los cuatro blobs de núcleo, incluida
DisplayPreferences, se cotejaron con main antes del merge.

Android API 33 x86_64 ejecutó ambos paquetes de QA firmados con la misma
clave descartable: cuatro archivos conservaron exactamente sus bytes
antes de abrir v2, las partidas se decodificaron, se ejecutó una acción
desde el autosave recuperado, se guardó y relanzó sin alterar la partida
manual ni las preferencias. Se verificaron también las revisiones
incluidas en los recibos del runtime. Diez pruebas Git de fixture pasaron.

La primera ejecución `79c88a41` tuvo dos fallos conservados:
- [48620952560](https://github.com/edwinrodri12/Tarvoka/actions/runs/48620952560):
  falta de icono en el proyecto histórico; no llegó a instalar v1.
- [48620952241](https://github.com/edwinrodri12/Tarvoka/actions/runs/48620952241):
  aceptó inesperadamente el downgrade con el transporte incremental.
  Artefacto 16443241793. No se borra esta evidencia negativa.

El preparador copia el icono tracked del candidato exclusivamente a las
copias descartables, con hash verificado. El fallo de sintaxis del intento
[48633475795](https://github.com/edwinrodri12/Tarvoka/actions/runs/48633475795)
se corrigió y se validó con diez fixtures exactas. El instalador utiliza
`--no-incremental --no-streaming` en QA, registra diagnóstico de versión
y datos si acepta inesperadamente una instalación incompatible.
Tres ejecuciones posteriores certificaron ambos rechazos y datos intactos
con este transporte: [48633475846](https://github.com/edwinrodri12/Tarvoka/actions/runs/48633475846),
[48633986908](https://github.com/edwinrodri12/Tarvoka/actions/runs/48633986908)
(misma revisión) y 48633987159 (dos revisiones distintas).
Esto certifica el procedimiento ensayado, no demuestra que el transporte
incremental sea la causa ni garantiza el comportamiento de todos los
instaladores o revisiones.

### Arranque jugable y recuperación gráfica (defecto abierto)

El [PR #1645](https://github.com/edwinrodri12/Tarvoka/pull/1645) exporta
Main original, sin reemplazar la escena, en paquete aislado x86_64.
Se conservan las evidencias negativas del 10 y 11 de diciembre (EST):

| Run / candidato | Evidencia real |
| --- | --- |
| [48637186152](https://github.com/edwinrodri12/Tarvoka/actions/runs/48637186152) / `4d63716b` | CI verde con heurística débil; artefacto 16451512128 mostró aviso inmersivo sobre el menú y 69% negro en resume. No certificó recuperación visual. |
| [48639514129](https://github.com/edwinrodri12/Tarvoka/actions/runs/48639514129) / `c78d7bb2` | Fallo del comprobador de foco (windows-only no expone mCurrentFocus), artefacto 16452023193. Se corrigió para consultar DisplayContent. |
| [48641010585](https://github.com/edwinrodri12/Tarvoka/actions/runs/48641010585) / `15fa4c8b` | Foco/actividad correctos; ambas aperturas en frío aún mostraban splash de Godot, resume completamente negro. Artefacto 16454037198. |
| [48917164132](https://github.com/edwinrodri12/Tarvoka/actions/runs/48917164132) / `76b35ffd` | 11/11 fixtures Python, exportación y arranque visual PASS parcial (dos frames de menú a 18.130/24.309s de muestreo); resume FAIL en ventana de 120s, 22/22 PNG idénticas y negras con PID 2727 conservado. Artefacto 16591039291, 62 archivos, CRC ZIP válido. |

El último log de recuperación registró OnResume, BufferQueue abandonado,
EGL_BAD_SURFACE (0x300d) y aviso GLSurfaceView. El renderer Compatibility
usa ANGLE/SwiftShader bajo el emulador API33 x86_64 con
`-gpu lavapipe` (gfxstream, gles_mode_selected:swangle).
No atribuir causa exclusivamente a Godot, a Main o al driver, ni inferir
que afecta a un teléfono ARM64 físico. El menú inicial limpio mostró
también una pequeña superposición de indicadores tácticos en el
encabezado, registrada para el frente UI/HUD sin modificar sus fuentes.

El gate corregido espera hasta 120s por fase, exige dos frames consecutivos
de tamaño constante, mismo PID y foco, sin aviso y con contenido en
ambos bordes. Conserva todos los intentos, recibos y logs; no cambia
el motor, no reinicia el proceso para fabricar una recuperación.
Las otras tres CI del candidato 76b35ffd pasaron. No integrar #1645
hasta certificar recuperación visual y revisar capturas reales.

### Control diferencial y repetibilidad de recuperación

El [PR #1649](https://github.com/edwinrodri12/Tarvoka/pull/1649)
(`9f260705`, base rama #1645, no main) pasó 4/4 CI.
Su [run 48917861448](https://github.com/edwinrodri12/Tarvoka/actions/runs/48917861448)
(job 150449288938, artifact 16591487842, checkout real 116a701a)
ejecutó una escena mínima Godot 4.3, sin lógica de juego ni shaders,
con el mismo renderer, viewport, ABI y backend ANGLE/SwiftShader.
Se verificó CRC del ZIP y tres capturas 2280×1080 con 12/12 sectores,
3/3 sectores por borde y 0% negro. PID 3688 en launch/resume,
4812 en relaunch; readiness 10.551/8.345/8.101s.
No hubo EGL_BAD_SURFACE en sus logs de proceso. El control mínimo
funcionó; no acredita recuperación del juego ni excluye un problema
intermitente del backend bajo carga.

El [PR #1655](https://github.com/edwinrodri12/Tarvoka/pull/1655)
(`a1b79411`) fijó exactamente el checkout fallido `ba571f4a4837ab051aa504f74c190a21f4ecd85e`.
Sólo en una copia descartable se añadió un autoload que registra
notificaciones, Engine.get_process_frames, frame_post_draw, visibilidad
y viewport; solicita una invalidación visible una única vez después
de 30s de resume. No modifica Main, TouchBoard ni SaveStore.
El [run 48920227049](https://github.com/edwinrodri12/Tarvoka/actions/runs/48920227049)
(job 150457306340, artefacto 16593415225, harness checkout 102cecb7)
aprobó launch/resume/relaunch (17.921/6.288/12.196s).
ZIP CRC válido, 63 entradas, tres PNG 2280×1080 del menú completo
con el mismo SHA-256 b5ed04f35c7f7dd7f320031ccaae6980ab72a111fdae7b8d914d9242832102ed.
PID 3493 conservado, relaunch 5371. El log contiene EGL_BAD_SURFACE
en la transición, pero posteriormente OnResume y nueve avances
de proceso y nueve post_draw durante 6867ms; árbol no pausado y
Main visible. No se ejecutó redraw_requested. Este PASS demuestra
que la variante instrumentada pudo recuperarse, no que la sonda
repare el defecto ni que un único éxito certifique repetibilidad.

La rama `faro/android-resume-probe-analysis-staged-20261211`
(`794b9fb4`) conserva el analizador de telemetría y 9/9 fixtures
locales exactas. Ejecutado sobre el artefacto real, devolvió
SHORT_ENGINE_OBSERVATION, visual_readiness PASS, process_frame_delta 9,
post_draw_delta 9, intervention null. Los contadores no prueban
presentación por sí mismos. La rama `6ace8f86` prepara un control
adicional que oculta sólo main_layout bajo la portada opaca, sin
detener lógica/IA, sin editar producción; no ejecutado.
Las muestras EGL app_time_stats sugieren una carga de render mayor
en Main (arranque, media ponderada 2605.45ms sobre 11 muestras)
que en stock (156.35ms sobre 67 muestras), con ventanas y workloads
distintos. No son FPS ni medida comparable de rendimiento físico.

El [PR #1657](https://github.com/edwinrodri12/Tarvoka/pull/1657)
(`165da8d9`) prueba tres ciclos sin sonda, con navegación Ajustes/Inicio
por coordenadas del emulador 2280×1080. 7/7 fixtures locales de transición,
7/7 casos host simulados y 7/7 de la suite reutilizable staged
`7a24d652` completados por lotes (el límite local anterior se resolvió).
El [run 48921258745](https://github.com/edwinrodri12/Tarvoka/actions/runs/48921258745)
(job 150460757006, artifact 16593466779) falló en primer resume:
22/22 PNG negras, PID 2390, mismo SHA que el fallo original.
No llegó a pulsar Ajustes. Se conserva el FAIL.

### Control de visibilidad y corrección localizada (11 dic EST)

El [PR #1659](https://github.com/edwinrodri12/Tarvoka/pull/1659)
(`6ace8f86`) pasó 4/4 CI. Su [run 48922095338](https://github.com/edwinrodri12/Tarvoka/actions/runs/48922095338)
(job 150463529613, artifact 16594092603) ocultó únicamente main_layout
bajo HomeMenu en la sonda descartable; log menu_visible=true,
layout_visible=false, process_mode=0. Fuente ba571f4a, harness be1cac4e.
ZIP CRC válido 68 entradas; PID2557 conservado, relaunch4610.
Readiness launch/resume/relaunch 29.632/11.283/27.310s.
Delta proceso/dibujo 16/16 en 10264ms, intervención null.
Tres PNG del menú idénticas SHA-256
29440df04ffe6aa00d4e38559412e9822b1edeac05d0baeb06ee1dc7020e0ae4.
Al comparar con #1655, únicamente cambiaron 27288/2462400 píxeles
(1.108187%), todos en bbox [297,105,669,180) del encabezado. Se
eliminó la superposición de indicadores tácticos, resto RGB idéntico.

El [PR #1660](https://github.com/edwinrodri12/Tarvoka/pull/1660)
(`ec330e7f`) eliminó la sonda y aplicó sólo una conexión
visibility_changed a Main en copia descartable del mismo ba571f4a.
Git blob original ce2bb908, modificado 1734cefa, diff conservado;
6/6 fixtures Git exactas y test headless de tres navegaciones con
estado/proceso inalterados. Dos flujos nativos en el mismo head/harness
1a87c926, misma fuente y configuración de emulador:

| Run | Resultado |
| --- | --- |
| [48923846723](https://github.com/edwinrodri12/Tarvoka/actions/runs/48923846723) | Sin parche FAIL: 23/23 muestras negras idénticas, PID3221, EGL_BAD_SURFACE, artifact 16593854478 (64 entradas CRC válido). |
| [48923846857](https://github.com/edwinrodri12/Tarvoka/actions/runs/48923846857) | Sólo visibilidad Home PASS: 3/3 resumes 10.856/10.865/11.138s, tres aperturas Ajustes y retornos, PID2769 conservado, relaunch6825. Artifact 16595495168 (133 entradas CRC válido). |

Las capturas reales de los tres ciclos confirman portada y Ajustes.
Los PNG resume/return/launch/relaunch conservan SHA 29440df0;
Ajustes 9860045b en los tres ciclos, diferencia 0.5212 y retorno 0.
Persistieron algunos avisos EGL_BAD_SURFACE en logs acumulados de
los ciclos 2/3, sin pantalla negra persistente ni fallo de navegación.
El resultado A/B respalda una mitigación reproducible en este entorno,
no prueba la causa interna del driver ni certifica ARM64 físico.

Las capturas de Ajustes revelaron que el cambio exclusivo de Home
no eliminaba la superposición del HUD al pasar a otra pantalla.
El [PR de producción #1664](https://github.com/edwinrodri12/Tarvoka/pull/1664)
(`d38a5650`, base 19fa1011) amplía la autoridad a ocho pantallas
opacas (Home, Settings, Credits, Story, Saves, Skirmish, Faction, Arsenal).
Conserva Command/Results/Objectives como overlays parciales que necesitan
mostrar batalla; sin polling, cambios de estado, reglas o proceso.
Extiende test oficial de navegación y casos de visibilidad simultánea,
retorno al tablero y arsenal desde batalla. Los cambios de #1597
en Main son de otras secciones: comprobar antes de merge.
[PR #1668](https://github.com/edwinrodri12/Tarvoka/pull/1668)
(`d2950ac2`) prueba exactamente el candidato de producción d38a5650
con harness histórico separado, sin parchear Main; resultados pendientes
al corte. No integrar #1664 hasta certificar regresiones y capturas de
Ajustes sin HUD. No declarar #1645 resuelto sólo por prueba histórica.

### Modo offline (candidato)

La rama dependiente `faro/android-playable-offline-staged-20261210`
(`e152fd43`) añade modo avión sin default network antes/después de
arranques, diagnósticos de memoria y gráficos y espera visual acotada.
22/22 métodos de host locales con ADB simulado (18.021s),
script/helper/test blobs exactos. Las siete pruebas enfocadas del helper
de readiness (incluidas capturas reales rechazadas) pasaron localmente;
las 11 fixtures del candidato activo pasaron en CI. El modo offline
no se ha ejecutado en Android. Reconciliar tras certificar recuperación.
No cambiar Godot 4.3, renderer de entrega ni mecánicas por un fallo de QA.

### Recuperación de menús y modo offline (integrados, 12 dic EST)

El [PR #1664](https://github.com/edwinrodri12/Tarvoka/pull/1664) se integró
en `0e11025b`. El candidato `2e5bd6c2` pasó 20/20 workflows de CI
sobre la campaña actual; el tree de producción `f59b8731` coincide
exactamente antes y después de integrar. El cambio oculta el tablero/HUD
sólo bajo pantallas opacas, sin alterar el estado de batalla.

El [PR #1674](https://github.com/edwinrodri12/Tarvoka/pull/1674) se integró
en `0e89b5ae` tras 4/4 workflows. El tree integrado `186c7e9d`
coincide con el head `cb59078f` y el merge de prueba `8be0b9be`.
El [run 49048222073](https://github.com/edwinrodri12/Tarvoka/actions/runs/49048222073)
ejecutó una sola APK de QA y tres jobs exitosos (build-once, normal y offline).

| Modo | Resumes de mismo proceso (s) | Ajustes y retorno |
| --- | --- | --- |
| Normal | 11.152 / 10.376 / 11.397 | 3/3, delta retorno 0.0000 |
| Offline | 12.118 / 11.716 / 10.861 | 3/3, delta retorno 0.0000 |

Los logs confirman relanzamiento en frío, seis ciclos completos y
comprobaciones de red desconectada en el modo offline. La prueba es
Android API 33 x86_64 en emulador, no teléfono ARM64 físico.
Los deltas son comparaciones de imágenes reducidas, no métricas de FPS.

El [PR #1707](https://github.com/edwinrodri12/Tarvoka/pull/1707)
certificó un auditor independiente sobre los cuatro artefactos reales
del run anterior 48926469568: [replay 49048538516](https://github.com/edwinrodri12/Tarvoka/actions/runs/49048538516),
artifact 16648373591, checkout `a1ece5c5`, APK SHA-256
`50ab02ee95dc39b4ca0ae85191ce8ad85e4b06dfc20ccb78350c69ae466cb3a8`.
Pasaron 2 métodos unittest (13 alteraciones negativas), seis ciclos,
PID, SHA de capturas y 21 snapshots offline. El auditor no sustituye
la inspección visual semántica ni acredita gameplay.

### Auditoría independiente y batalla activa (continuidad)

El segundo replay independiente de #1707, run
[49049544442](https://github.com/edwinrodri12/Tarvoka/actions/runs/49049544442),
aprobó checkout `8be0b9be`, APK SHA-256
`be085ffad3fe09c7aa292f13b6a2bf681641a2b1f9d3a775c279c032a1eaf943`,
artifact 16649325956. Seis ciclos, PID preservado durante resume,
21 snapshots offline y retorno visual delta 0. El ensayo temporal
se cerró sin merge; sus dos blobs se preservan en #1712.

El gate permanente [#1712](https://github.com/edwinrodri12/Tarvoka/pull/1712)
head `fe29580b` pasó 4/4 workflows y los cuatro jobs reales de
[49049670135](https://github.com/edwinrodri12/Tarvoka/actions/runs/49049670135),
incluido audit-evidence (checkout `4048401b`, APK SHA-256
`58b60cd30b4450fefca9f250d6383e7ec6d1c38b71a50ff53d069d5460b3ada2`).
Se reconciliaron exactamente sus tres archivos sobre main
`ec8fa5c5`, preservando campaña/M03 sin solape, head `18004c8d`;
el run 49059302218 terminó normal PASS y offline FAIL por un
diálogo de ANR del lanzador Android, no de TARVOKA.
Artifact 16654240688 (22 archivos, CRC válido):
`mCurrentFocus=Window{f1982b2 u0 Application Not Responding:
com.google.android.apps.nexuslauncher}`, mientras mFocusedApp era
TARVOKA y PID 3843. El auditor se omitió por el fallo de infraestructura;
no convertir este run en PASS ni descartar el diagnóstico.

El [PR #1716](https://github.com/edwinrodri12/Tarvoka/pull/1716)
consolidó #1711 y #1712 sin perder sus dos blobs exactos, sumando
identidad de Inicio/Ajustes, rechazo de HUD superpuesto y manifiesto
de nueve fuentes. Se integró en `51d47e0e` tras 4/4 workflows
y 4/4 jobs de [49059233454](https://github.com/edwinrodri12/Tarvoka/actions/runs/49059233454);
checkout `a68da54c`, APK SHA-256
`87d80740fda65c96c5fbff9c5c8c89c4af1e4710bee48f87eedf6c21e7e57d77`.
Seis ciclos y 21 comprobaciones offline, reproducción de ambos
informes visuales y coincidencia de manifiestos. #1712 se cerró
sin merge redundante, conservando sus pruebas y el FAIL histórico.

El ensayo [#1710](https://github.com/edwinrodri12/Tarvoka/pull/1710)
conserva dos fallos diagnósticos. El run 49049440564 falló antes
del emulador por un objeto de merge temporal no descargado; se corrigió
la comprobación con el tree durable idéntico. El run
[49049584752](https://github.com/edwinrodri12/Tarvoka/actions/runs/49049584752)
sí aprobó importación, referencia Godot, entrada al tablero y primer
turno táctico real: autoguardado SHA-256
`1a3e3a6b2a5bf09da052755575eab69977de9ee4b44ad766194a02e390caf471`.
Falló al esperar el guardado manual. El ZIP real 16649231467
(CRC correcto, 28 entradas) confirma que el tap desktop x2135/y61
activó vista 3D en vez de Centro de mando (menú derecho en Android 2D).
El cambio de cámara produjo un falso positivo de delta 0.919375;
el archivo de guardado manual no existía. No atribuir este FAIL
a pérdida de guardados de producción.

Head `612626a8` corrige la posición Android 2D a x2216/y60,
registra capturas y coordenadas de cada tap, rechaza texto de error
de cat como JSON y exige huellas de HUD/mapa para rechazar ambos
modos de batalla como Centro de mando. El
[run 49059251980](https://github.com/edwinrodri12/Tarvoka/actions/runs/49059251980)
pasó 4/4 workflows, job 150906677456 PASS, con la misma APK
inmutable `be085ffad3fe09c7aa292f13b6a2bf681641a2b1f9d3a775c279c032a1eaf943`
del candidato certificado previo.

| Etapa Android real | Resultado |
| --- | --- |
| Primer turno + manual | Ambos SHA-256 `1a3e3a6b2a5bf09da052755575eab69977de9ee4b44ad766194a02e390caf471` |
| HOME y reanudación | PID 3642 conservado, capturas pre/post idénticas |
| Segundo turno | Auto SHA-256 `fedc1746e38e6ef9d3fbc7adc0c7aa8bd510e7e36bb38e00c7c5265344fbb712`, manual intacto |
| Force-stop y relanzamiento | PID 7300 nuevo, portada idéntica, checkpoint restaurado |
| Tercer turno | Auto SHA-256 `996cc7b38026758e4c0e84d68345d57d4673ff03dc9d955f9217d02a2e8fcd9c`, manual intacto |

ZIP 16652728937, SHA-256
`208adf2050a61fa49b9a5af58ebf8f4b86b3c83f2ad4f91ec25f8bdb3102282a`,
82 entradas CRC íntegro. Inspección local independiente: 4 archivos
de guardado exactos a la referencia Godot, 20 muestras aceptadas, diez
capturas finales, ocho taps y 16 imágenes de antes/después. Capturas
revisadas visualmente: Centro de mando auténtico, recuperación en el
tablero y unidades/HP diferentes después de los turnos. Es un escenario
clásico de entrenamiento, no certificación de toda la campaña o 3D.

El [PR #1721](https://github.com/edwinrodri12/Tarvoka/pull/1721),
head `9a0111ac`, prepara la suite permanente sobre #1716: tercera
ejecución de emulador con la misma APK, seis checkpoints adicionales,
auditor independiente de partida activa y fixtures negativos. Distingue
Inicio/Centro de mando mediante el título y franja de reanudación;
registra foco estable y clasifica explícitamente ANR del juego o del
sistema, sin cerrar diálogos ni relanzar automáticamente. Ocho archivos
QA, no cambios en las mecánicas. El build 49061746147 aprobó 96
métodos, pero su inventario contenía `assets/lifecycle-input/battle-reference.json`.
No integrar esa revisión aunque los tres emuladores y auditor pasen.
El head `062a328b` trasladó la generación fuera de res:// antes de
exportar, añadió el auditor de frontera y preservó los 24 cambios M03.

El [run 49062245636](https://github.com/edwinrodri12/Tarvoka/actions/runs/49062245636)
aprobó 101/101 métodos de prevalidación, recibos Godot, 5/5 jobs
y 5/5 workflows; APK SHA-256
`854846c77e613c9e1018580c69a61e427c7506daa0feeb1a4b07e56e21b4026e`.
Checkout `1e3fcaea` y head `062a328b` comparten tree
`da0523833aac4c83445aa1f7c516b4bc557eb3db`. Se integró #1721 en
`d2bcb29b`; única diferencia respecto al candidato certificado:
23 líneas documentales de M03, sin recursos ni scripts modificados.
#1710 se cerró sin merge redundante.

Artefactos descargados y verificados localmente, CRC y SHA-256
exactos a sus recibos:
- 16654970949, inventario: 1238 recursos, ninguna ruta de QA prohibida.
- 16654577823, batalla: 93 entradas, PID 3434→7171, tres turnos.
- 16654348891, auditoría: diez frames, ocho taps, seis checkpoints.
- 16654776520, offline: 21/21 snapshots de red, validados además
  por el nuevo lector de red.

### Siguientes regresiones

El [PR #1724](https://github.com/edwinrodri12/Tarvoka/pull/1724)
head `3a862ea6` aborda la superposición de cuatro indicadores
tácticos sobre el Centro de mando, observada en 16652728937.
Mantiene el tablero vivo y su proceso, sitúa el comando por encima
de capas z5/16/20 y restaura z0 ante pantallas opacas. Añade receipt
headless y comprobación de las cuatro regiones en ambas imágenes
aceptadas, reproducida por el auditor.

El [run 49063933909](https://github.com/edwinrodri12/Tarvoka/actions/runs/49063933909)
aprobó 102/102 métodos de prevalidación, 21/21 workflows y 5/5 jobs,
incluido el auditor independiente. El head `3a862ea6` y checkout
`4ee33018` tienen tree idéntico `196f1c150225fb7aa4cbd180e9328b7fa4369b27`,
conservado en merge `52dc924c`. APK SHA-256
`9da743f32ea6ec0958debcab1baf11b7cee682f73feb7506c81f96ef4b4e6785`,
1238 recursos limpios, PID 3467→7081, guardados exactos.
Artifact 16654823420, 94 entradas CRC íntegro, SHA-256
`cd10d542c256b48013efb73995928cb6136bec1cb474cea8660e2914bc837be4`.
Artifact auditor 16656010092, 6 entradas, SHA-256
`bfe56f40adf2bb014750c2c9f5c02b146cfe08f5b412f366e0e3f7cf139114b4`.
Ambos descargados y comprobados localmente.

| Región HUD | Retención anterior | Retención corregida |
| --- | ---: | ---: |
| Siguiente unidad | 89.04% | 1.97% |
| Atención | 100% | 0% |
| Riesgo | 98.69% | 0.41% |
| Alertas | 96.23% | 0.74% |

Recalculado localmente sobre las dos imágenes aceptadas de cada ZIP
16654577823 y 16654823420; retención cromática de píxeles distintivos,
no porcentaje de calidad visual. Inspección visual confirma que ya
no se dibujan los cuatro botones encima del Centro de mando.

El [PR #1729](https://github.com/edwinrodri12/Tarvoka/pull/1729),
head `295a8b6b`, integra candidato offline sobre #1724 y preserva
nueve archivos M03 del merge #1725. Matriz de batalla normal/offline
con una APK, 47 snapshots de red con SHA y orden exacto durante
turnos, taps, guardados y restauración, rechazo de reconexión y auditoría
de inventario. Los dos blobs del módulo de red coinciden byte a byte
con los ejecutados localmente (5/5), y el lector aceptó 21 snapshots
reales de la suite anterior. [Run 49065028896](https://github.com/edwinrodri12/Tarvoka/actions/runs/49065028896):
111/111 métodos de prevalidación, importación, referencia Godot y
exportación limpia de 1238 recursos aprobados; cuatro emuladores y
auditor pendientes al corte. No es certificación de batalla offline.

El ensayo temporal [#1727](https://github.com/edwinrodri12/Tarvoka/pull/1727)
head `9e7dbbe7` recupera la APK inmutable del run 49062245636,
usa worktree exacto `062a328b` y añade referencia nativa independiente:
14 taps, dos movimientos, 15 checkpoints de autosave, cancelar preview,
confirmar tras HOME sin cambiar PID y descartar orden B no confirmada
tras force-stop. Run 49064895142: fuente e importación aprobadas, pero
referencia nativa excedió 150 s antes del emulador. ZIP 16656115263
(7 entradas, CRC/SHA exactos) sólo conserva probe de aislamiento,
no el stdout parcial del proceso bloqueado. No atribuir a fallo de
producción ni afirmar que se ha ejecutado movimiento real.
Head `03ae93df` añade trazas de fase, watchdog de 45 s y recuperación
de stdout/stderr parcial en wrapper sin modificar el runner histórico;
run 49065356665 pendiente. Rama dependiente
`faro/android-pending-order-audit-staged-20261212` @`5ff795e2`
añade auditor de guardados, taps, 12 etapas, PID y listados de archivos
de app; rechaza texto de error de ls como ausencia del slot manual,
diez fixtures pendientes de ejecutar. No promover hasta resolver
la referencia y confirmar ejecución Android.

El [PR #1730](https://github.com/edwinrodri12/Tarvoka/pull/1730)
head `2db63409` corrige el runner común para conservar hasta
65536 caracteres de cada stream cuando vence timeout, identificar
fase y rechazar cualquier PASS parcial. Run 49065312245: 15/15
unittest (incluidos tres nuevos), cuatro suites Godot reales y
siete archivos simulados de jugador sin cambios. Otros workflows
pendientes de validación.

Recuperación de batalla activa demostrada en el escenario exacto anterior;
no certifica la firma persistente, ARM64 físico, actualización en teléfono
real o el conjunto de mapas/unidades.

### Validación final de actualización en dispositivo (pendiente)

La prueba debe hacerse con un perfil de QA o dispositivo de prueba, no con
partidas valiosas sin respaldo verificable. Una vez disponibles dos APK
diferentes con identidad compatible:

- Instalar la primera y crear una partida manual y un autoguardado.
- Registrar facción, turno, unidades, posiciones, recursos y preferencias;
  cerrar por completo y volver a abrir para confirmar el estado de partida.
- Instalar la segunda **como actualización**, sin desinstalar la primera.
  Si Android rechaza la instalación, conservar la primera y registrar el
  error; no usar flags de downgrade ni borrar los datos para forzar éxito.
- Comprobar que ambas partidas se conservan, recuperar la partida, ejecutar
  una acción legal, guardar y volver a abrir. Anotar versiones, hashes,
  modelo del dispositivo, resultado y cualquier defecto.

La compatibilidad de metadatos, el éxito del pipeline y la verificación de
firma no prueban por sí solos que Android acepte la actualización ni que
se conserven los datos. No marcar estos requisitos como aprobados hasta
contar con evidencia física.

### 14 diciembre 2026 — Puente de interfaz móvil M06 al candidato ARM64/API36/16KiB

Main observado sin cambios: `66acf4a7a2bd46bf085473af66abae6e07bab840`. Candidato de juego limpio `c0c0811cc5f4b7cab3e60a9affaf8a56aac35f51`, 35 archivos. La rama de ensayos de AAB ARM64 anterior `bbf4c214e6bb9dc4a5930b01233a70dc441d0998` está 294 commits detrás del main actual; no se fusiona ni se reutiliza su código de juego. Se reutilizan exclusivamente herramientas de empaquetado/auditoría mediante checkout independiente fijado a ese commit, y los artefactos nativos verificados del motor Godot 4.3. La rama `qa/api36-arm64-safe-ui-release-bridge-20261214` no modifica main ni las ramas paralelas.

Cambios:
- 340870cf1c57afad1d9651c81ebcb29f81486cea: dos helpers históricos exactos de preparación y Back (blobs b8af77ecd2534c5a32784dd51ceb2840effcdfd2 y b90c00c70e118c52b9889e3f6de6d2c42bc3e55f).
- b450d93a9f61b6bcb18a46e818535278e6a5fb92 y 6d23e99fe9692e2e7656ca500972ace771ac59f9: nuevo `tools/qa/prepare_arm64_safe_ui_template.py`, blob final 4473d769492fc23e35117ddb8835f0f3aa03873b. Extrae plantilla release autenticada a directorio desechable, comprueba bytes nativos, aplica Back y adaptador transaccional, conserva los dos AAR y el preset original; revierte el directorio propio ante errores y no elimina un recibo ajeno si falla el instalador. No es protocolo de recuperación ante SIGKILL o adversario concurrente.
- d8efd78b303d8c75225a473af9088206242af370: siete pruebas de fixtures, blob d41a3073d9a1cc5c3b6b77c29b430df0e9d616db. Localmente se reconstruyeron y cotejaron los blobs exactos del preparador, pruebas e instalador (3861b68342f5d6b526da38550a7804724c86fd0b); las funciones de los helpers históricos se reprodujeron desde sus cuerpos recuperados. Python normal y -O: 7/7 cada uno. Prueban preservación de AAR/preset, registro Back y adaptador, pin incorrecto, ZIP inseguro, rollback por nativo/anchor incorrecto, evidencia/directorio preexistente y fallo de instalador. Los AAR de fixtures son sintéticos, no compilaciones Android.
- 5d8849e327140767b1776d01e0eb75f15ad09ced: auditor DEX exacto reutilizado, blob 0d1656f3301f5bf38de1e673f7be923b7182d951.
- 627db019aeaf759c79eee35acd62845dd66f7ffd: workflow `.github/workflows/api36-arm64-safe-ui-release-bridge.yml`, ejecución 49423093191 en cola al comprobar. Exportación release de QA no depurable, min23/target36, ARM64, paquete separado .releaseqa, sin claves comerciales. Valida procedencia oficial, pin nativo, firma QA, AAB/asset pack, bundletool, universal APK, alineación ZIP/ELF, conservación de assets/DEX, registro Back y presencia real del plugin y anotación UsedByGodot. Desactiva inmersión exclusivamente en el preset temporal QA y restaura el preset original; no se instala ni publica en Play.

Validación local adicional sobre artefacto real 16718311941: ZIP de 23.296.539 bytes, SHA256 0dc5ef2ab44a3380a4e0a48e636df27f61b99d0a7abcdb575bfcdc1e042326be, dos entradas únicas y CRC completo. libgodot_android.so 61.661.584 bytes SHA256 c2c8243baf79e1e247c004108f90372317c5e392b9d1414814b58524b3c904d0; libc++_shared.so 9.236.352 bytes SHA256 77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754. ELF64 little endian, e_machine=183 en ambos, 4 PT_LOAD por biblioteca, p_align=16384 en los ocho, offset/vaddr congruentes módulo 16384, tamaños dentro del archivo. Esto confirma insumos nativos estáticos, no el AAB nuevo ni runtime ARM64 físico.

Último control intermedio: 49420904712 driver SUCCESS y dos runtimes en cola; 49421071238 build en progreso; 49422138582 native en cola; 49423093191 en cola. Siguiente paso: verificar resultados de las cuatro ejecuciones; si el puente AAB pasa, autenticar artefacto y su inventario real de bibliotecas, DEX, manifiesto y empaquetado, y planificar prueba de dispositivo sin confundirla con el runtime x86. La versión comercial sigue pendiente de validación física y aprobación de producción.

### 14 diciembre 2026 — Siguiente candidato consolidado API35/36 + ARM64 estricto, sin nueva cola

Candidato limpio de juego `qa/mobile-safe-ui-clean-api35-20261214` fijado a e2858ceda8129c1b0d20767278c3e155718f0477: dos commits y dos archivos respecto de c0c0811cc5f4b7cab3e60a9affaf8a56aac35f51, los blobs exactos del adaptador API35 (cf1ef8568317f6e78dba92ebe45f2f2fcf10ba56) y sus pruebas (65072b3c8ece32fd4d63c0995e71353240e88616). No workflows adicionales ni cambios de mecánicas/exportación. Se revisaron los 14 nombres de suite y todos los recibos literales del workflow de rama limpia 790f1ecc: existen en sus respectivas fuentes, comprobación estática, no ejecución nueva en Godot.

Rama de empaquetado `qa/api35-36-arm64-safe-ui-release-next-20261214` a partir de 006deb59719250f6e25100ffe66995b0eaa13c93. Commit 4c4d07cef91fb325e85d5023c7e2a53b19da4ee7 transfiere atómicamente cuatro blobs verificados: dos anteriores API35 y preparador ARM64 de doble pin 6ca40b60d2f54848752ba31c3cc8b59e5e78c969 con pruebas eb496b1c888a4375660e287331cbfd5ad6ee5283. Sin fusionar ramas antiguas ni alterar candidatos ya exportados. Commit 962fcfa985ba2283e7fd6ba2470fd77833019d55 cambia receta de release a activación manual únicamente, fija checkout del juego a e2858ced, actualiza pins y añade regresiones Java/API35 y preparador estricto normal/-O. El workflow permanece preparado, no lanzado; puede requerir habilitación de trigger en la rama cuando se decida ejecutar, ya que workflow_dispatch depende del registro en la rama por defecto.

Verificación local conjunta en un directorio nuevo: cuatro blobs exactos y el instalador transaccional 3861b68342f5d6b526da38550a7804724c86fd0b cotejados. Nueve grupos Java PASS por modo y once métodos de preparador PASS por modo (40 ejecuciones de grupos/métodos). Los dos helpers históricos locales son reproducciones de las funciones usadas, no blobs completos idénticos (07141963501bbf9d044abd477c34e69c5c8854b0 y b5ff06f82bfa54e6b80e653c66f64f4c46bf36a9); la receta remota exige los dos blobs completos originales, de modo que el resultado local no sustituye al CI. JDK --release 8 emite avisos de obsolescencia; no fallos.

Commit 07a63c9d903f3b750760f4c277fd72228b8159e0: nuevo `tools/qa/test_arm64_safe_ui_real_inputs.py`, blob exacto local/remoto 78e465ad056c303af4301fdd26098e8bcb73fade. Ejecutado con el archivo real 16718311941 SHA256 0dc5ef2ab44a3380a4e0a48e636df27f61b99d0a7abcdb575bfcdc1e042326be y el adaptador API35 exacto, sin mock de los dos pins ni instalador. Construye un AAR y una plantilla **sintéticos mínimos** con 70.897.936 bytes auténticos de dos ELF, verifica instalación de los bytes Java reales, plugin y Back, conserva ambos AAR y preset fixture, rechaza un byte alterado del ELF libc++ y comprueba rollback. No se ejecuta Gradle ni Android. Dos casos normal/-O (4/4), JSON idéntico SHA256 78c58175a6b47db174c4c7dd10f59ecb9d63e7be8a698a621364cbe97a90a652. AAR fixture SHA256 525a5068a274e89a0a6bed670f7c9a07d15c35a9cc5e28602b2c8b21fe9a14c0. Commit 8a42bd8e532562b0f47843a7c1417990298bd23a añade esta prueba al workflow manual previo a preparación oficial, compara ambos JSON y exige hash exacto.

Se confirmó persistencia de la auditoría binaria de manifiesto en rama qa/api36-m06-manifest-identity-20261214 @22e7a690e7bd357c52b30ae086668fd62703ccd2 (3 commits, 3 archivos; 20/20 tests previos), no se repite. Las ejecuciones pendientes previas mantienen sus fuentes y no se cancelan. Próximo paso: consultar 49420904712, 49421071238, 49422138582, 49423093191, 49423920267, 49424434691, 49425097290 y 49425801851; corregir solo fallos reales, activar la siguiente receta cuando sea útil (no automáticamente ahora), confirmar runtime API35/36 y validar AAB antes de decidir integración. Main no modificado; ningún nuevo APK ni AAB se ha compilado en esta ejecución, no hay aprobación comercial.

### 14 diciembre 2026 — Repetición exacta y regresión de puente Back de la próxima receta ARM64

En la misma rama de preparación, sin activar nueva compilación. Se reconstruyeron localmente los dos helpers **completos**, no las reproducciones reducidas previas. Los ocho archivos usados por la prueba conjunta coinciden con sus blobs publicados: prepare_android_api36_lab.py b8af77ecd2534c5a32784dd51ceb2840effcdfd2; prepare_android_api36_x86.py b90c00c70e118c52b9889e3f6de6d2c42bc3e55f; Java cf1ef8568317f6e78dba92ebe45f2f2fcf10ba56; pruebas Java 65072b3c8ece32fd4d63c0995e71353240e88616; preparador ARM64 6ca40b60d2f54848752ba31c3cc8b59e5e78c969; pruebas preparador eb496b1c888a4375660e287331cbfd5ad6ee5283; instalador 3861b68342f5d6b526da38550a7804724c86fd0b; prueba real de inputs 78e465ad056c303af4301fdd26098e8bcb73fade. Ejecutadas nuevamente 44/44 comprobaciones (9+11+2 por modo normal y -O). JSON de la prueba de ELF reales y plantilla sintética byte a byte idéntico a evidencia previa 78c58175a6b47db174c4c7dd10f59ecb9d63e7be8a698a621364cbe97a90a652; stdout Java 7eb7cfeab14e0fa1a500ae6eaf49205b621cfe16de46463105ac5c31e07753d8. Se elimina exclusivamente la limitación de que los dos helpers previos eran reproducciones parciales, no las restantes limitaciones de fixtures o Android real.

- 3a8c54e2c2ac07d5d6522c9d70414dedaca93a83: `tools/qa/test_safe_ui_back_bridge_host.py`, blob 22f8cf8ca9a2829933b4c2ed8b4d6da8fe605a40, cotejado local/remoto. Compila el Java generado por el helper exacto sobre una actividad fixture con anchors históricos y dobles Android/AndroidX/Godot. Verifica API23/32 legado, API33/34/35/36 una devolución de llamada por Atrás, API35 sin política de barras API36, rechazo tras pérdida de foco/finishing/destroyed/controller ausente, y recuperación de foco sin duplicar callback. Tres grupos por modo (6/6), stdout idéntico SHA256 4ee6f8602a447079da8f67ed5be5cb458b1c757447449f6e397b58d4abcf3b60. Java generado fixture SHA256 19940e0d6e15eaac75386d5b486e3e2206477108d380333645882f661756ccd3.
- 827ce7281bd10475e854662f973003e9a00285a1 añade prueba y comparación de recibos a receta siguiente.
- e5d96aa2da44d66d493cf2614731e0cc65fc41e1 corrige la activación: workflow_dispatch aislado puede requerir registro previo en la rama por defecto. Ahora solo se dispara por push en esta rama que cambie `tools/qa/activate_m06_api35_arm64_release.json`; el archivo debe contener exactamente source_commit e2858ceda8129c1b0d20767278c3e155718f0477, release_tools_commit bbf4c214e6bb9dc4a5930b01233a70dc441d0998 y scope isolated_arm64_qa_no_distribution. Los cambios ordinarios no lanzan otra compilación. El marcador no se crea en esta ejecución.
- 136600aa73e56e1bdb8bf664614e88cf0c699dcf: `tools/qa/test_safe_ui_back_bridge_mutations.py`, blob fc9b490293a2dcf7955d15e27e7970ba3999ef9c exacto; tres modificaciones temporales del generador (política de barras API35, doble despacho real por un loop que conserva el conteo textual, eliminación de guard de foco) rechazadas por el test Java, SHA256 del stdout 9c5c1718b99aa38c8b137764b57b7173f5b27a76292a763ee4359ebdaaabbc36. Se comprobó además que el helper rechaza un segundo call textual antes de compilar. 0a54303564ac1e8a3e88922761fd8729a32b0701 exige las tres mutaciones y su recibo antes de futura exportación.

Los 50 grupos/casos positivos de host y tres negativos son pruebas locales, no una nueva compilación Android ni validación AndroidX real. Se conservan los avisos javac --release 8 por compatibilidad. No hay Godot o ADB/emulador instalado en el entorno local. No se cambia código de juego, firma ni plantilla original, no se publican APK/AAB. Main observado 66acf4a7a2bd46bf085473af66abae6e07bab840. Próximo paso: revisar los ocho workflows previos, actuar sobre resultados concretos, y solo entonces crear el marcador cuando proceda la siguiente compilación. No se promete ejecución en segundo plano.

### 14 diciembre 2026 — Geometría medida API35 y selección segura de acciones para futura prueba Android

Rama aislada `qa/api35-system-bar-runtime-policy-20261214` desde e4d2f19db4cc174ec360bda4f8b61460a9c38e94. Main observado 66acf4a7a2bd46bf085473af66abae6e07bab840. Revisión de harness certificado 444ce076acd88b087918b6bdac55a3108fcba1e6: android_pending_order_trial.py y audit_android_pending_order.py requieren API36 para gestos; android_nav_visible_guard.py exige barra superior oculta, inferior visible; startup, HUD y menús necesitan parametrización explícita de SDK. Esto es correcto para ese ensayo histórico pero no debe extenderse sin adaptar a API35, que mantiene política de barras del sistema. No se modifica el harness histórico ni se crean nuevos workflows.

- a0898b1a9d04636ce3212ccfd8730f2aecf6effc: `tools/qa/android_system_bar_policy.py`, blob 184ea7b7286676f6ec5430f47b53971835149232. Control de geometría específico del emulador horizontal 2280x1080: API36 conserva status oculto/nav visible; API35 acepta estado real de status visible u oculto, nav visible, y admite ausencia de sideHint solo si rectángulo confirma borde. Rechaza datos ambiguos, acciones dentro de barras o sin margen 8, snapshots nativos que invaden ambas barras y controles fuera de su área protegida. No generaliza a otros tamaños/dispositivos ni afirma que el formato real API35 ya esté comprobado.
- 50b250a903e4ac771f1f61203701c58f6723cc5f: `tools/qa/test_android_system_bar_policy.py`, blob d54d1acb7846dc518f34bec0f3fa1f8694054ec0. Archivo real histórico 16806958283 del run 49382385984, ZIP 37.644.510 bytes, SHA256 4f5699b61622e14f3e274765d5d1fb9d68e37cbf51bcaab6b117c29c9940835a, 434 miembros únicos, CRC completo. Relectura independiente 42 fases de acciones tácticas, 42 de rutas de menú, 18 fases HUD y 133 rectángulos de controles; todos pasan. Se conserva igualdad exacta de barras con recibo histórico. Al modificar solo la visibilidad superior de copias de dumps para fixtures API35, 7 de 14 coordenadas históricas de menú se rechazan correctamente; no son fallos observados en API35 real. Nueve métodos PASS normal y -O (18/18).
- 06edfbf01050abcc774e0f5ac58c5d1384835c67: `tools/qa/android_safe_menu_action.py`, blob 19965c7bb6ddcfedd79de9f03b6b1b7f8abaab8e. Selector puro separado, basado en recibos de geometría real: valida proyección, raíz opaca, inventario, controles mínimos 44 lógicos, recorte, área de scroll y estado desactivado; elige centro de zona visible o desplazamiento con ambos extremos seguros. No emite comandos ADB. El caller todavía debe exigir PID/foreground/estabilidad y revalidar justo antes de dispatch.
- 0952b34a057aefe40d0a42fcb033199926cc09c6: `tools/qa/test_android_safe_menu_action.py`, blob 261dc096968813fdcc2590f66a9005f24c759a7d. Reproduce exactamente 28 decisiones before/dispatch de 14 toques reales en los ocho menús, vuelve a leer logs con vínculo mismo PID/native snapshot. Fixtures API35 independientes comprueban posición nueva, rechazo de coordenada superior obsoleta, proyección, inventario, botón desactivado/pequeño y scroll recortado. Seis métodos PASS normal y -O (12/12).

Los cuatro blobs coinciden con git hash-object de los archivos locales realmente ejecutados. Total 30/30 ejecuciones de métodos, las muestras históricas se repiten por modo y no cuentan como ejecuciones nuevas de Android. Reproducción local: `python3 tools/qa/test_android_system_bar_policy.py RUNTIME_ARCHIVE` y `python3 tools/qa/test_android_safe_menu_action.py RUNTIME_ARCHIVE`, ambos también con -O. La política nueva y el selector están preparados, aún no conectados al ensayo completo API35. Próximo paso cuando proceda: parametrizar harness y sus replays con SDK real comprobado, validar arranque, gestos y HUD en API35/36, usar geometría actual para nuevos toques y mantener igualdad de estados/slots y guardas de foco/PID. No rebajar la prueba API36 ni reutilizar las coordenadas archivadas como autoridad API35.

Al último control, los ocho runs pendientes siguen en cola en sus etapas restantes; el build consolidado y driver están aprobados. Sin Godot/ADB/emulador local, sin nuevas compilaciones o activación del marcador ARM64, sin cambios a main ni mecánicas, sin aprobación comercial. No se afirma validación de dispositivo API35.

### Actualización concurrente de main — M08 y nueva rama limpia móvil

Durante la comprobación final, main avanzó de 66acf4a7a2bd46bf085473af66abae6e07bab840 a 135c3c64c0ebbe2eb23ae12ec701fbb036c66882 (48 commits, 27 archivos; integración M08 V1.7/V1.3 aprobada por Edwin, con checks finales todavía pendientes según mensaje del commit). No se escribe en main. La comparación con el candidato móvil e2858ceda8129c1b0d20767278c3e155718f0477 detectó un único archivo coincidente, scripts/ui/Battle3DMapView.gd. Comparación de funciones sobre tres blobs (base 28d9e8fbfa68d2bcbd736880d497b0a950b130fb, M08 48610b6876d6021ee178c247c0d8ebd9908dd7d9, móvil c76039caca1944b4fd77066a63fd5c4f25ba509a) detectó cambios disjuntos: M08 conserva sus cambios de preámbulo, sincronización, apertura/cierre, efectos y eventos; móvil conserva _ready, _reflow_3d_hud, _safe_3d_overlay_rect, _relayout_3d_safe_overlays, _layout_3d_unit_detail, _layout_3d_building_card y _set_immersive_mode. Se construyó blob combinado 1ce4c389c6910f3d7ec37b3697807a4ffedcb455 y árbol 3e5b242f12a00710decf1d9be41ab97e83b6d5a3. Una llamada de agrupación superó el límite de herramientas; se recuperó dividiendo el trabajo en tres lotes, sin actualizar refs parciales.

Nueva rama limpia `qa/mobile-safe-ui-clean-api35-m08-20261214`, commit 4e98ff9e3f38843d6d58993e5727539c96ad82dd, un commit por encima y cero por detrás del nuevo main en la última comprobación. Transfiere 34 blobs del candidato móvil y combina solo el archivo compartido por funciones. Verificación posterior: exactamente los mismos 35 paths del candidato original, blob combinado exacto, 107 funciones únicas y preservación byte a byte de los bloques de funciones y preámbulo seleccionados; ninguna diferencia en los otros 26 paths entrantes de M08. No equivale a validación semántica, compilación o ejecución Godot. No se cambian workflows de main, assets, mecánicas ni preset. Las pruebas pendientes conservan fuente anterior a M08 y no certifican este nuevo candidato. Siguiente paso: validar la rama combinada con suites móviles y M08 en Godot, además de API35/36 real y AAB, antes de proponer integración. La receta ARM64 anterior permanece fijada a e2858ced y requiere actualizar su pin solo cuando se decida probar el candidato nuevo. No activar ni duplicar compilaciones pendientes ahora.
