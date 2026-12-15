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

### Corte de QA Android — 13 diciembre 2026

El PR #1730 quedó integrado en `fc0594315`, después de 12/12
workflows, 5/5 jobs Android y auditoría 49065312413. El runner común
conserva diagnóstico de timeout y falla incluso si existe un PASS
parcial. No cambia el juego.

**Órdenes tácticas reales:** [run 49067790565](https://github.com/edwinrodri12/Tarvoka/actions/runs/49067790565)
del PR #1732, head `18b23f1c`, 5/5 workflows. APK histórica
`854846c77e613c9e1018580c69a61e427c7506daa0feeb1a4b07e56e21b4026e`.
Referencia `a56c4180388b739c6bec6ad6b128095cc390fcfe3da37e0e173df6c55b4e67f6`.
Artifact 16656849927, 149 entradas, CRC íntegro, SHA-256
`0598f485c73e1d8239f1ebe4a4d8fbc79e09c220266ca7ba45db8e048fa55dd5`.
Descargado y comprobado: 14 taps, 15 checkpoints SHA exactos,
12 PNG finales, ningún slot manual, PID 6593 (inicio/reanudación)
→7891 (cold). A (1,2)→(2,2), B (1,5)→(2,5); X/Y sin cambios.
Preview/cancelación no escriben autosave; imagen pending A antes/después
de HOME idéntica byte por byte; cold descarta preview B sin confirmación.
Estados: baseline `1a3e3a6b2a5bf09da052755575eab69977de9ee4b44ad766194a02e390caf471`,
A `ed18a37a534b4ff9361436a57b188097b4ee0d250f5e2e1b4f299537a8f63b04`,
B `6d37ff4fa5efb9ec71f62a171636672a34a8af9cb1cec9d7c04f57be25245091`.
Preflight de instalación espera broadcasts idle y tres muestras estables;
no reinicia ni borra datos. Ejecución SwiftShader con un EGL_BAD_SURFACE
durante pausa, recuperado. No demuestra ausencia universal del defecto.

**Comparación EGL reproducible:** rama
`faro/android-battle-failure-diagnostics-staged-20261213` @`2f53511c`,
analizador y 6/6 tests locales, blobs exactos
`2d9b4601a6048eaf1ece1874e37608f6677f4fa1`,
`2fd27ca743b7b9646010441ac341ceaf3de2f404`.
Seis ZIP originales, mismo PID y orden de logs validado, RGB completo
de cada PNG (no sólo texto de rechazo):

| Artifact | Contexto | Muestras negras | EGL respecto a OnResume | Recuperación |
| --- | --- | ---: | --- | --- |
| 16655424253 | batalla offline #1729 | 25/25 | después | FAIL |
| 16656047308 | batalla normal #1729 | 25/25 | después | FAIL |
| 16655629374 | órdenes #1732 anterior | 25/25 | después | FAIL |
| 16655639517 | contraste SwiftShader #1734 | 0/2 | durante pausa | PASS |
| 16655967629 | contraste Lavapipe #1734 | 0/2 | durante pausa | PASS |
| 16656849927 | órdenes #1732 actual | 0/2 | durante pausa | PASS |

Correlación de seis muestras; no causa demostrada ni certificación
física. #1729 FAIL histórico permanece sin merge. #1734 no se fusiona
como workflow permanente. #1737 experimental: Java/AAR y ambas
plantillas Gradle compilan, pero run 49068350977 rechazó biblioteca
nativa distinta de la histórica aunque el par tenía recursos iguales.
ZIP 16658560788, CRC/SHA exacto
`b046059b07b04fa174e3a593f1487f0d78277cbcc4aab94d06220576e19dc7bd`,
18 entradas, parche 15 clases Java, transplant anterior no autorizado
para runtime. APK histórica 16655976064: 4 DEX, GL group 19 clases
en classes2.dex (212 clases totales), engine SHA
`e22959e2b4ef7b4cb8a1da646a6586020ba64fe87ee20b5304128fd0e956e80d`.
Nuevo aislamiento smali conserva bytes no-DEX históricos, los otros
tres DEX y clases no GL en DEX objetivo; valida grupo/ABI, roundtrip
y firma temporal. Runs 49076208697 y 49076505531 fallaron en CLI
baksmali antes del runtime. Head `0017a35d` separa preflight de ida/vuelta
histórica antes de compilar Java y usa aridad booleana separada.
Run 49076858422 pendiente. No modificar motor de producción ni
distribuir APK experimental.

**Sucesor permanente:** [PR #1741](https://github.com/edwinrodri12/Tarvoka/pull/1741)
head `95ae9540`, basado en main fc0594315, 17 archivos QA sin cambios
de juego, incorpora suite de órdenes a una APK del checkout actual.
Comparte gate de arranque, 47 checkpoints de red offline, evidencia
cruda de PID/foco/actividad por toque/cuadro y auditor de cinco
emuladores. Run 49076426022: 149/149 métodos preflight, referencias
nativas de batalla y órdenes aprobadas, export limpia.
Artifact build 16660695914 (10 entradas, CRC, SHA
`36d385c23accabdfa05e51af3827d9a728b554b7887ce03f8a4b82aad5a07df7`).
Artifact APK 16659569803 (8 entradas, CRC, SHA
`f9fb18d0d77421a60ff150d29d70326bbfffe448ce1d45e9639dbe373c75f25e`).
APK `c5d868feb0292c7bca5cd3fd1c8ba993784c3bc9af5ead8bc1dd1aedb9bd665d`,
checkout `cef08e84cf20ccce8f844040545781ac9181d129`.
1238 assets; ambos JSON de referencia fuera de APK, verificados
directamente en ZIP. Referencia pending exacta a la histórica.
Cinco emuladores y auditor pendientes al corte. No integrar hasta
confirmar todos los jobs, capturas, inventarios y ausencia de solapes.
Reconciliar rama de diagnóstico de fallos sólo después de resolver
este candidato, sin sobrescribir la suite ya certificada.

Recuperación de batalla activa demostrada en el escenario exacto anterior;
no certifica la firma persistente, ARM64 físico, actualización en teléfono
real o el conjunto de mapas/unidades.

### Revalidación del analizador EGL — 13 diciembre 2026

La rama de diagnóstico independiente
`faro/android-battle-failure-diagnostics-staged-20261213` @`ced0e03a`
conserva dos commits: `73c3a541` (inventario y consistencia de
capturas) y `ced0e03a` (controles negativos). El analizador exige
inventario exacto de intentos, detención tras dos READY consecutivos
y ausencia de PNG final sin ese par. Registra nombre, SHA-256 y estado
RGB de cada intento; un par sin PNG final sigue siendo incompleto.
El SHA del ZIP se calcula por streaming. Los blobs publicados coinciden
con los probados localmente: `00b6b679507a82a0e93c2c79f43e789415367e7d`
y `6e762021559a25f77eab5b9ab5085e9ff0028292`. 12/12 unittest
(6 anteriores y 6 nuevos) aprobados.

Se descargaron nuevamente los seis artifacts reales de la tabla
anterior. Los seis ZIP pasaron CRC y el analizador reforzado reprodujo
75/75 frames negros en tres ensayos fallidos y 0/6 negros en tres
recuperaciones, 81 muestras en total. Cada fallo tiene un
EGL_BAD_SURFACE tras OnResume; cada recuperación uno durante pausa
y ninguno después. No es un ensayo nuevo de emulador, ni causa
demostrada ni certificación de ARM64.

En el corte de esta revisión, run 49076426022 (#1741): build-once
PASS, cinco jobs de emulador todavía en cola; run 49076858422
(#1737): build-variants todavía en cola. No integrar ni relanzar
duplicados. La rama de consolidación paralela
`faro/android-full-lifecycle-consolidated-staged-20261213`
@`307876aa` añade evidencia por intento a la suite viva: preservar
su trabajo y comparar solapes antes de cualquier reconciliación.
El analizador histórico permanece separado. Próximo paso: revisar
los resultados de ambos runs, comprobar los artifacts de cualquier
FAIL o PASS y ejecutar el analizador actualizado en los ZIP nuevos
compatibles; sólo después reconciliar candidatos certificados.

### Contexto de recuperación y contraste de APK — 13 diciembre 2026

En la rama de diagnóstico aislada, head `0ae3fea4`:
`b4baeaac` añade `tools/qa/audit_android_resume_context.py`;
`0ae3fea4` añade `tools/qa/test_audit_android_resume_context.py`.
Blobs verificados contra los ejecutados localmente:
`673c5b3b84e938e28487c96fbb8de2858e95d120`,
`6767e880d51b2f97d79e5355ec9d8beef9d1fcb7`.
20/20 unittest, incluidos 8 métodos nuevos. El auditor compara los
guardados exactos con la referencia canónica, vincula PID del tap y
captura previa, comprueba los SHA declarados y no interpreta la falta
de checkpoint posterior como pérdida de partida.

Reevaluación directa de los seis ZIP (CRC correcto), agrupados por
APK y referencia: cuatro ensayos de batalla con APK 3ee524b2 y
referencia 1f244a0e (2 fallos, 2 recuperaciones); dos de órdenes
con APK 854846c7 y referencia a56c4180 (1 fallo, 1 recuperación).
En los tres éxitos los PNG previo/posterior son idénticos byte a
byte y los cinco guardados posteriores esperados coinciden con
la referencia (5/5). En los tres fallos no se archivó ninguno de
los cinco checkpoints posteriores esperados (no verificado).
Todos los guardados previos coinciden con la referencia.

Verificación adicional de artifacts 16654876092, 16655976064 y
16659569803: CRC de ZIP externo e interno correcto; SHA-256 real
de las tres APK coincide con el declarado (854846c7, 3ee524b2,
c5d868fe). 1320 entradas APK cada una, cuatro DEX idénticas
entre las tres y engine x86_64 SHA
`e22959e2b4ef7b4cb8a1da646a6586020ba64fe87ee20b5304128fd0e956e80d`.
Sin JSON de referencia dentro del paquete. Excluyendo META-INF,
1317 entradas por APK; diferencias de bytes exclusivamente en
assets (495, 507 y 498 entre pares en ese orden). No significa
que cada diferencia de exportación sea un cambio semántico.
La referencia de batalla es idéntica en las tres y la de órdenes
del candidato nuevo coincide con la histórica. No se ha probado
la firma criptográfica en esta revisión ni el runtime del candidato.

Al último corte el job pending-orders 150962308693 del run
49076426022 empezó; los otros cuatro emuladores aún en cola.
Build-variants de 49076858422 sigue en cola. La rama de
consolidación paralela avanzó a 651a4d2a; no modificarla.
Reanudar desde 0ae3fea4 y este registro, verificar los nuevos
artefactos y no fusionar hasta completar la certificación.

### Comprobación criptográfica offline de APK históricas — 13 diciembre 2026

Head de diagnóstico independiente `11adc5c3`: commits
`5426bb5d` (tools/qa/audit_qa_apk_signatures.py) y
`11adc5c3` (tools/qa/test_audit_qa_apk_signatures.py).
Blobs Git iguales a los ejecutados localmente:
`f9175863d19c3b8924682382953699a702631bce`,
`803255b2888fb33e89e7ac111cd2153825a21672`.
Usa Python cryptography para verificar RSA PKCS#1 v1.5 SHA-256
(2048 bits), clave pública DER del certificado, firma sobre signed
data v2/v3 y digest de contenido por bloques de 1 MiB, incluyendo
directorio central y EOCD ajustado. Rechaza layouts no soportados,
múltiples firmantes, rotación y algoritmos distintos del observado.

25/25 métodos unittest de los tres módulos de diagnóstico (5 nuevos,
incluidos seis subcasos negativos); las tres APK reales pasaron
ambas firmas y digest completo. Se probaron además seis mutaciones
reales en memoria (un byte de payload y otro de directorio central
por APK): 6/6 rechazadas por digest. No se modificaron archivos
originales. Los certificados de v2/v3 coinciden dentro de cada APK
y son distintos entre las tres:

| Artifact | APK SHA (prefijo) | Certificado SHA-256 |
| --- | --- | --- |
| 16654876092 | 854846c7 | 112b30d023a270ca8c3ecd56f1fb024a950b25de38b2c0acb6ca8a38ed9a4c87 |
| 16655976064 | 3ee524b2 | db4afab4ad380c2a5a6a3668e86a59d18e47230bcc8fbce79ceb8be40d12b89f |
| 16659569803 | c5d868fe | 798f6a6fda61b5e0db2676852956335e88333fea9bf8f1a8c46701d26403cdcf |

Esto confirma integridad criptográfica de los esquemas v2/v3
observados, no verifica v1, confianza externa, firma comercial,
aceptación por Android ni persistencia de identidad. Son paquetes
de QA con firmas efímeras distintas; no usarlos como pareja de
actualización. El verificador limitado no sustituye apksigner ni
se incorpora aún a CI. No se accedió a claves de producción.

En run 49076426022, job pending-orders 150962308693: preparación
y comprobación de APK y referencia PASS, fase de movimientos y
reanudación en curso; los otros cuatro jobs continúan en cola.
49076858422 build-variants en cola. No fusionar sin resultados
y evidencia real. Continuar desde 11adc5c3; preservar rama
paralela de consolidación @651a4d2a.

### Órdenes tácticas del candidato actual — evidencia verificada

Run [49076426022](https://github.com/edwinrodri12/Tarvoka/actions/runs/49076426022),
job pending-orders 150962308693: PASS. Artifact 16661646814,
217 entradas ZIP, CRC correcto, SHA-256
`d0baa080320f92f2edfab387393a4bd4ebd2ac1372d9f64d751d639cdd20a567`.
APK `c5d868feb0292c7bca5cd3fd1c8ba993784c3bc9af5ead8bc1dd1aedb9bd665d`,
fuente `cef08e84cf20ccce8f844040545781ac9181d129`,
referencia `a56c4180388b739c6bec6ad6b128095cc390fcfe3da37e0e173df6c55b4e67f6`.
Coinciden con APK y referencia del artifact independiente 16659569803,
incluidas ambas firmas RSA v2/v3 y certificado 798f6a6f. Se verificaron
localmente 15 checkpoints exactos, 14 coordenadas de toque, 28 PNG
de toque, 12 PNG finales, 24 intentos READY y seis REJECT, y 70
registros de foco/PID con lectura estricta de actividad y ventana
según el criterio de la rama paralela 651a4d2a. Se inspeccionaron
visualmente ocho capturas del tablero: selección, preview, reanudación,
confirmación, y relanzamiento sin selección previa.

PID 5010 conservado en HOME; 7719 tras force-stop. A (1,2)→(2,2),
B (1,5)→(2,5); X/Y no se mueven. Los tres estados SHA son idénticos
a los del ensayo histórico #1732. Pre-resume y post-resume PNG
idénticos: SHA 26ee33b65012cc494620ce90d4389705abf9381e0a626f3c80d8e5ec90cbed0c.
0/2 muestras negras, EGL_BAD_SURFACE durante pausa (1), después
de OnResume (0). No se grabó orden sin confirmar ni slot manual.
Tras confirmar A aparece tarvoka_autosave_v1.json.bak y permanece
hasta el final; se comprobó presencia, no contenido de esa copia.

Se extiende el auditor histórico aislado con --apk-archive:
`814a1f32` y `91a7b423` (head). Blobs verificados contra pruebas locales:
`3487467bd5c8c8b5be775d44c1406c78e72a2934`,
`26bd61d886a965a9195deae50106ff3c67c74288`. 26/26 métodos unittest,
incluidos casos de APK, commit y referencia incorrectos para ambas
clases de prueba. El modo nuevo exige verificación criptográfica
del APK real, coincidencia del commit y SHA de la referencia
independiente. 5/7 archivos históricos/nuevos cumplen este vínculo:
cuatro de batalla con APK 3ee524b2 y el nuevo de órdenes con c5d868fe.
Los dos ensayos históricos de órdenes (16655629374 y 16656849927)
mantienen sus diagnósticos previos, pero no pasan el vínculo completo
porque la APK histórica 16654876092 no archivó pending-reference.json
independientemente. No suplir esa evidencia con una declaración
del propio ensayo. Esta limitación es de procedencia documental,
no prueba de fallo táctico ni de firma.

Corte: build-once y pending-orders PASS; batalla offline,
lifecycle normal y offline en ejecución; batalla normal en cola.
Run experimental 49076858422 sigue en cola. No fusionar #1741
ni alterar la rama paralela hasta completar la suite y el auditor
independiente. Próxima prioridad: analizar los cuatro resultados
restantes y cualquier evidencia de recuperación/fallo, usando
el nuevo auditor donde el formato sea compatible. La prueba
sigue limitada a API 33 x86_64 y al escenario táctico certificado.

### Batalla offline del candidato actual — evidencia verificada

Run [49076426022](https://github.com/edwinrodri12/Tarvoka/actions/runs/49076426022),
job active-battle (offline) 150962308681: PASS.
Artifact 16661846643, 201 entradas, ZIP CRC correcto, SHA-256
`b849be763347792ab8b44a0614b1732ba466eaeb9411b5e23720c1586f4cb0b7`.
APK c5d868fe, checkout cef08e84, referencia de batalla
`1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5`.
El auditor de contexto @91a7b423 verifica ambas firmas y vínculo
con el artifact independiente 16659569803. Replay local complementario
(sin ejecutar de nuevo el emulador): 47/47 snapshots offline con SHA
y orden exacto, modo avión enabled, Wi-Fi 0 y Active default network none;
4 guardados primarios exactos a referencia, 6 checkpoints exactos,
8 taps/16 PNG de toque, 10 PNG finales, 20 READY y 4 REJECT,
50 registros de foco/PID con actividad y ventana inequívocas.
Se verificó ausencia de errores de script/crash/ANR del juego en logs.
Inspección visual de seis PNG confirma Centro de mando sin HUD
superpuesto, retorno al tablero y tres turnos con cambios de unidades/HP.

PID 4960 se mantiene tras HOME; 6147 tras force-stop.
Pre/post-resume PNG idénticos SHA-256
`252d7ad2ec847fb09b82a106a96acc635475e1b34703be970b3a269ca4309b07`.
0/2 muestras negras; un EGL_BAD_SURFACE durante pausa y ninguno
después de OnResume. Los guardados auto/manual conservan exactamente
los SHA históricos de tres turnos 1a3e3a6b, fedc1746 y 996cc7b3.
La ausencia de red se comprobó en los 47 límites de muestreo, no
continuamente entre ellos. No equivale a certificación ARM64 física.

**Proveniencia del checkout:** se comparó main-source.sha256 de ambos
artifacts actuales y el artifact de APK: los tres manifiestos son
idénticos. Se descargaron por API los 13 archivos enumerados desde el
commit exacto cef08e84cf20ccce8f844040545781ac9181d129 y se recalculó
SHA-256 de su contenido UTF-8: 13/13 coinciden, incluyendo project.godot,
Main.tscn, Main.gd, TouchBoard.gd, HomeMenu.gd, SettingsHomeScreen.gd,
SaveStore.gd y los seis archivos de pruebas/harness. No se certifica
todo el árbol por un manifiesto parcial.

Corte: build-once, pending-orders y active-battle offline PASS.
Lifecycle normal y offline en ejecución; active-battle normal aún
en cola. Experimental EGL 49076858422 en cola. La rama paralela
de consolidación avanzó a c7727d47 (fixture end-to-end).
No duplicar ese trabajo ni fusionar #1741 antes de la matriz completa
y audit-evidence. Reanudar con los tres resultados pendientes y sus
ZIP; si hay FAIL, conservarlo y diagnosticarlo sin marcar PASS.
El auditor histórico permanece en 91a7b423.

### Recuperación de menús normal y offline — evidencia verificada

Run [49076426022](https://github.com/edwinrodri12/Tarvoka/actions/runs/49076426022),
jobs 150962308658 y 150962308704: ambos PASS. Se descargaron y
comprobaron nuevamente los ZIP:

| Modo | Artifact | Entradas | SHA-256 |
| --- | --- | ---: | --- |
| Normal | 16660999907 | 151 | 911f89989b9ddb309cca4b1efb96c1c6ff90803263b3f70d24c74c11fc766ff9 |
| Offline | 16660774906 | 213 | d757f81958e773bd34928a5d50deaa5c6fec26c85a662f4b16da1d3bcf28ba83 |

CRC íntegro. Ambos vinculan exactamente commit cef08e84, manifiesto
de fuentes y APK c5d868fe del artifact firmado 16659569803.
Replay local complementario con Pillow: 63 intentos PNG (44 aceptados,
19 rechazados coherentemente con arranque/transición, ninguno RGB
totalmente negro), inventarios completos, tiempos ordenados, hashes
de los aceptados y deltas recalculados. 22 PNG finales de etapas y
44 muestras aceptadas reproducen las máscaras de identidad y cuatro
regiones HUD; informes menu-identity/menu-hud-clear coinciden.
Tres ciclos por modo con PID 3536→6967 y 4061→6022 (sólo cambia
al relanzar). Inicio/reanudar/volver/relanzar: SHA 29440df0; Ajustes:
SHA 2dbea0af, delta 0.52229; retorno delta 0. Los 21 registros
offline confirman modo avión enabled, Wi-Fi 0 y red default none
en los límites muestreados. Tiempos de espera de readiness resume
normal 8.963/8.787/9.871 s; offline 13.815/11.750/11.078 s.
No son tiempos de renderizado ni benchmark de FPS.

Se añade auditor específico de cronología EGL acumulativa en
rama aislada: `a61779aa` (audit_android_menu_egl_chronology.py),
`5eabb6f7` (test_audit_android_menu_egl_chronology.py), head actual.
Blobs publicados coinciden con probados:
`c0ba9ab25877c588277f1ac273625163989ef241`,
`6157913d991c0a50602ed68bf4838029a8d2c150`.
32/32 unittest (6 nuevos). Exige tres logs, historial acumulativo
sin truncamiento, orden de pausa/reanudación, PID original, par
de PNG READY y vínculo con APK firmada independiente. Cuenta cada
evento GLThread una sola vez incluso si se repite en los tres logs.
Sobre los dos ZIP reales: normal 0/1/1 errores durante pausa;
offline 1/1/1; cero después de OnResume; seis capturas resume
idénticas a Inicio. Correlación observada, no causalidad.
El auditor sólo cubre la estructura de tres ciclos exitosos.

**Integración:** #1741 sigue abierto, head 95ae9540, mergeable.
Comparación fc0594315..main f359aea2: 10 commits, único archivo
modificado docs/M03_CORVETTE_ART_V1.md (68 líneas de cambio).
No hay solape de producción según esa comparación; volver a
verificar el head real antes de fusionar. Rama paralela consolidada
avanzó a 98d8595b, preserva M03 y añade trabajo QA no duplicado.
Mantenerla intacta. Corte: 5/6 jobs actuales PASS; active-battle
normal todavía en ejecución, falta audit-evidence. Experimental
49076858422 build-variants en cola. No fusionar hasta comprobar
la matriz completa, evidencia, auditor y cambios concurrentes.
Reanudar desde 5eabb6f7 y este registro.

### Matriz de emuladores completa — batalla normal verificada

Run 49076426022, job active-battle normal 150962308678: PASS.
Artifact 16662070648: 147 entradas, CRC correcto, SHA-256
`f1d87d86ae3da1d25607d52b31fe5920a5413feae1598ed1542449e019787abc`.
Replay local complementario de ambos modos: 4 guardados primarios
y 6 checkpoints exactos por modo, 8 taps/16 PNG por modo, 10 etapas
finales y 20 READY en cada uno, 2 REJECT normal/4 offline,
48/50 registros de foco respectivamente. Recalculadas las huellas
de tablero y Centro de mando, cuatro regiones de HUD, deltas y SHA.
PID normal 6263→7209; previo/posterior al HOME idénticos, 0/2
muestras negras y un EGL_BAD_SURFACE durante pausa, cero posterior.
El modo normal no tiene snapshots de desconexión. Los 47 offline
conservan SHA y estado desconectado. Los 10 PNG finales por modo
son idénticos byte por byte entre ambas pruebas y los tres estados
de turno y guardado manual también. No es prueba de todos los
escenarios ni de determinismo general.

Se volvió a descargar artifact de build 16660695914 (10 entradas,
CRC, SHA 36d385c23accabdfa05e51af3827d9a728b554b7887ce03f8a4b82aad5a07df7).
Coinciden checkout, manifiesto de fuentes y SHA real de APK.
Inventario entries.txt = 1320/1320 entradas APK, 1238 assets;
sin battle-reference, pending-reference ni lifecycle-input.
Logs Godot 4.3 nativos PASS para referencias tácticas y navegación
opaca, capas del Centro de mando y aislamiento de perfil.
Todos los cinco emuladores del candidato y build-once PASS (6/6);
los cuatro workflows adicionales del head 95ae9540 también PASS.
El job audit-evidence 150972651362 todavía en cola en este corte.
No confundir replay local complementario con ejecución del auditor
oficial de CI. No fusionar #1741 hasta confirmar el último job y
revisar el main vigente. El experimento EGL 49076858422 continúa
en cola. Próximo paso: comprobar artifact final independiente,
comparar base/head sin solapes y proceder a merge seguro sólo
si la matriz completa es verde. Mantener 5eabb6f7 como head de
diagnósticos aislados y preservar las ramas paralelas.

### Recibo conjunto de procedencia y separación segura de diagnósticos

Se implementa `tools/qa/audit_android_suite_bundle.py` y su prueba
`test_audit_android_suite_bundle.py` en los commits `34a0be0d` y
`79ff8c62`, en la rama histórica de diagnósticos. Los blobs
`c4c4ae072f6542fb5e7fa34bd3a05a226a10642a` y
`6524634e6cf348cf23e7480e254888697c3bea21` coinciden con los
probados localmente. 41/41 métodos unittest únicos, 9 nuevos.
El auditor exige las siete funciones de artifact sin duplicar rutas
o contenido, CRC, un único commit/manifiesto, SHA de APK firmada,
ambas referencias con sus SHA, recibos y modos correspondientes,
inventario de APK exacto al build y ausencia de JSON de referencia
en el paquete. Rechaza estados FAIL, referencias autoconsistentes
pero ajenas al build, manifiestos divergentes y rutas ambiguas.

Sobre los siete ZIP reales de 49076426022 (APK/build/menús normal
y offline/batallas normal y offline/órdenes): PASS. 947 entradas
totales de los ZIP externos, 1320 entradas de la APK, 1238 assets,
13 fuentes declaradas, manifiesto SHA-256
`5bcc6751e0fa50f2549c4aebb344247f7fccf6876febeb36782d68647ca459e8`.
Recibo JSON local SHA-256
`92a05298ba3bf1c75433035daac13972540ceb006390255c46bfe2b78458a6bb`.
Esto acredita consistencia del bundle archivado, no sustituye al
auditor semántico de CI ni a la validación física. Las referencias y
el manifiesto se comparan, no se pretende que estén firmados por
Android fuera del APK. El recibo es reproducible con:

```sh
python tools/qa/audit_android_suite_bundle.py APK.zip \
  --build BUILD.zip --menu-normal MENU_NORMAL.zip \
  --menu-offline MENU_OFFLINE.zip --battle-normal BATTLE_NORMAL.zip \
  --battle-offline BATTLE_OFFLINE.zip --pending PENDING.zip
```

Requiere Python con Pillow y cryptography. Ejecutar las cinco pruebas
test_ correspondientes mediante unittest discover en un directorio
aislado que contenga sólo los diez archivos de diagnóstico.

**Separación de riesgo:** la comparación de la rama histórica con main
mostró cambios heredados experimentales de AndroidRenderLifecycle.gd,
Main.gd y harness. No fusionar esa rama completa. Se creó rama limpia
`faro/android-archive-diagnostics-clean-staged-20261213`
@`fe88d1eb83efe3ecb7b3f089890d40ac1bda7a25` con parent
f359aea28568af50e3dfe803ee5885bc9a591437 y tree
8b17202bcde66fa74865edc2aed9b2e28d383f68. Reutiliza los diez blobs
exactos de los cinco analizadores y sus cinco pruebas. Compare
confirma un único commit por delante de ese main y exclusivamente
diez archivos tools/qa añadidos, sin modificaciones de producción
ni workflows. Todos los blobs son iguales a los probados (41/41).
No abrir otro CI mientras siga en cola el gate de #1741; reconciliar
esta rama limpia tras el merge certificado y verificar ausencia de
solapes. La rama experimental y las ramas paralelas se conservan.

Corte: los seis jobs anteriores siguen PASS; audit-evidence
150972651362 y build-variants experimental 150962765708 permanecen
en cola. Próxima prioridad: recuperar el recibo del auditor de CI,
verificarlo contra el bundle y fusionar #1741 sólo si el resultado
es PASS y la base/head siguen compatibles. Después preparar la
integración de los diagnósticos limpios y el registro. No existe
todavía una certificación ARM64 física ni firma persistente.

### Contraste del recibo oficial CI preparado — 13 diciembre 2026

Se amplió únicamente la rama limpia
`faro/android-archive-diagnostics-clean-staged-20261213`:
`8d7ae150` añade audit_android_ci_receipt.py,
`522b550e` añade test_audit_android_ci_receipt.py y
`7f1662d1` añade ANDROID_ARCHIVE_DIAGNOSTICS.md (head).
Blobs de código/pruebas cotejados con git hash-object local:
`e08a76163f3248b32949290ebd10d02d73d1e50c`,
`438116c39ae20ae51173fb0ab27413b7af1417f3`.

Se ejecutaron realmente los 41 tests anteriores y el auditor de los
7 ZIP; PASS. Tras la ampliación, Python 3.13, Pillow 12.3.0 y
cryptography 46.0.4: 48/48 métodos unittest, 7 nuevos. El verificador
contrasta la estructura y contenido de los ocho informes esperados
del job audit-evidence: replay de menús, cuatro informes de
identidad/HUD, dos batallas y órdenes. Recalcula SHA de guardados
y checkpoints, SHA final de PNG, deltas de menús, coteja inventarios,
PID, referencias, modos, muestras y los cuatro recibos visuales byte
por byte. Rechaza inventario incompleto, informes extra, JSON con
claves duplicadas, constantes no finitas, cambio de tipo numérico,
estado FAIL, hashes incorrectos o diferencia de informe.

Preflight local de los siete ZIP reales del candidato: se pudieron
derivar los ocho informes esperados, 21 snapshots offline de menú,
48/50 focos de batalla, 70 focos y 15 checkpoints de órdenes.
Se ejecutó integración local con un ZIP TEMPORAL SINTÉTICO generado
a partir de esos valores (no es evidencia oficial): 8/8 informes
comparados; al cambiar los checkpoints de órdenes 15→14, el
verificador rechazó el ZIP. El archivo sintético se eliminó y no
se publica como resultado de CI. La validación del ZIP oficial
permanece pendiente porque audit-evidence aún está en cola. Si
surge una diferencia de deltas, repetir con Pillow 11.3.0 de CI
antes de atribuirla a una regresión.

Compare main f359aea2..7f1662d1: 4 commits por delante, 0 detrás,
13 archivos nuevos exclusivamente tools/qa (seis módulos, seis
pruebas y runbook). No se tocó ningún script de producción ni
workflow. No fusionar la rama histórica con cambios experimentales.
No lanzar CI redundante mientras esté pendiente el gate #1741.

Último corte: build y cinco emuladores PASS; audit-evidence
150972651362 en cola; experimental EGL 150962765708 en cola.
Reanudar en 7f1662d1, descargar playable-lifecycle-independent-audit
cuando exista, ejecutar audit_android_ci_receipt.py con los siete
ZIP originales y --ci ZIP oficial (comandos en el runbook).
Confirmar también conclusión real de GitHub, head de #1741 y
base vigente antes del merge. No confundir el preflight ni los
48 tests host con certificación CI/ARM64, ni con una corrección EGL.

### Aislamiento del laboratorio G11 y diagnóstico del bloqueo DEX — 13 diciembre 2026

Se ejecutaron de nuevo las 48 pruebas de diagnóstico de la rama
limpia 7f1662d1: PASS. No se abrió un PR redundante: los workflows
Godot headless y Android debug se activarían aun con cambios tools/qa.
El candidato 95ae9540 conserva sus seis jobs PASS, pero audit-evidence
150972651362 aún está en cola. No se fusionó.

**Defecto confirmado en APK real:** artifact 16659569803, APK
c5d868fe, contiene estas cuatro entradas de laboratorio no jugable:
- assets/.godot/exported/133200997/export-d79e18160de2aeeb4d1ac68f1dc01592-G11AndroidStressLab.scn
- assets/scripts/ui/G11AndroidPerfLab.gdc
- assets/scenes/G11AndroidStressLab.tscn.remap
- assets/scripts/ui/G11AndroidPerfLab.gd.remap

El auditor antiguo @f359aea2 aprobaba las 1238 entradas. Se reprodujo
el defecto con blobs exactos 04f73e58 y d1959788. El script de
laboratorio documenta que no se carga en la campaña normal; Main.gd,
UnitModels3D.gd y project.godot no contienen referencias a ambos
nombres. La búsqueda global de código de GitHub fue incompleta;
no afirmar un análisis exhaustivo de dependencias.

Corrección aislada: rama fix/android-g11-lab-export-isolation-20261213
@`4cd76887a0c587104bb3a3e1fab300d83e281976` (parent f359aea2).
Exactamente cuatro archivos:
- export_presets.cfg: excluye la escena y script dedicados.
- .github/workflows/g11-android-stress-apk.yml: restaura sólo
  esos dos filtros en el checkout efímero del paquete g11lab;
  verifica las cuatro entradas reales al exportar y se activa
  también al cambiar el preset en main.
- tools/audit_android_studio_boundary.py: detecta ambos nombres,
  escenas Studio compiladas .scn y referencias pending.
- tools/test_audit_android_studio_boundary.py: nuevos casos
  sintéticos de exclusión y recursos legítimos.

6/6 métodos unittest de boundary (uno nuevo con subcasos);
blobs publicados de Python idénticos a los probados
de99e51e1b9e3c4512f33e33fa15aece3e34a805 y
253aecde20c2621459aaf1c418365915947b0dd6. El auditor reforzado
rechazó el APK real exactamente por las cuatro entradas anteriores;
1234 restantes no activan el predicado. Preset local hash
5d9e778a754505b0261dfba28ad00a4e53b6d584. Se reprodujo el
fragmento shell del workflow publicado: 4/4 casos (correcto,
ausente, duplicado, reordenado); conserva el resto de exclusiones
y sólo el lab modifica paquete y escena principal. No se ha
exportado un APK nuevo ni se ha probado el arranque del lab.
#1741 modifica los dos mismos archivos de boundary para referencias
pending; reconciliar sus cambios tras integración, no sobrescribir.
No abrir otro PR de exportación antes de resolver ese solape.

**Experimento EGL:** run 49076858422 build-variants FAIL en
preflight, compare-runtime SKIP. smali/baksmali 2.5.2 ya funcionan
con booleanos separados, pero el round-trip de la clase no objetivo
org/godotengine/godot/utils/GLUtils.smali difiere. No se conserva
la diferencia en el artefacto 16662382745 (10 entradas, CRC PASS,
SHA b4f16cecf2eea04d1612937b60e537d8d5a91e2d18ee3afd06ad17a69dfef214);
smali-preflight.json está vacío. No se puede concluir que la
diferencia sea sólo textual o semántica. No se generaron variantes
ni se realizó prueba de runtime. Sin smali local; Maven no es
accesible desde el contenedor.

Commit experimental `5bc6d59a79f66b539075dce26293b3bf16afd7b3`
en #1737, únicamente repack, sus pruebas y workflow experimental.
Mantiene la igualdad estricta de clases; ahora --diagnostics-dir
conserva los bytes .before/.after, unified diff, SHA y report FAIL,
incluido inventario añadido/eliminado. 6/6 métodos unittest
(dos nuevos) con blobs exactos 6037affc5ab57ce394ec762d75eb29dd1a0eb044,
7edb6dbe2cf6da052b6cac602c4a36eee4c23422 y dependencia original
f6091c716165e673d216ce98bbcc89858dfad86e. Preflight pasa antes
de instalar SDK/NDK y descargar Godot/templates; usa los 18 JAR
Maven fijados con los SHA exactos del artifact anterior. Se verificó
que coinciden las 18 parejas nombre/SHA y orden del workflow.
Descarga y round-trip real aún pendientes. Nuevo run 49082137579
en cola, más tres workflows disparados por los triggers existentes.
Si vuelve a fallar, leer smali-preflight-diff/report.json y los
archivos before/after; sólo aceptar normalización si se demuestra
equivalencia sin ocultar cambios de instrucciones. No fusionar
motor experimental ni distribuir APK de prueba.

Punto de reanudación: 7f1662d1 (diagnóstico limpio), 4cd76887
(fix export), 5bc6d59a (EGL). Prioridad inmediata: recuperar
audit-evidence oficial 49076426022, contrastar con los siete ZIP
y concluir #1741 si es seguro; después reconciliar fix G11 y
certificar ambas exportaciones. Revisar el nuevo preflight EGL
sin repetir descargas pesadas. Main no cambió, no hay certificación
ARM64 física ni firma persistente.

### Integridad de remaps de la APK y reconciliación G11 — 13 diciembre 2026

Rama fix/android-g11-lab-export-isolation-20261213 actualizada
a `9f4e2d1cb549f1bfdb002e5d4e6cdc62d35b5d0c`, parent 4cd76887.
Sólo modifica tools/audit_android_studio_boundary.py y su prueba.
Blobs exactos probados localmente:
`bb89798320119ce5013f56c6f06531ad495b6d4e`,
`782436eb932d6d622eb8e0fc3933e17fdca5d7c0`.
8/8 métodos unittest del auditor (2 nuevos).
Se verifica todo .remap/.import dentro de una APK jugable:
metadatos UTF-8 acotados, sección remap única, claves de path no
duplicadas, rutas res:// relativas inequívocas, sin traversal,
sin destino prohibido ni encadenamiento de remaps, destino real
no vacío dentro del inventario. Admite variantes de textura y
el NUL final observado en .import. Se conserva el modo ZIP de
datos de proyecto anterior; no se generaliza el parser al editor
ni se afirma que parsea recursos binarios Godot.

Reproducción directa sobre tres APK reales archivadas:
16654876092, 16655976064 y 16659569803. Cada una contiene
616 metadatos remap/import; al omitir los dos pertenecientes al
laboratorio G11 (y distinguir sus otros dos archivos), los 614
metadatos legítimos de cada APK resuelven a destinos presentes,
no vacíos ni prohibidos: 1842/1842 comprobaciones. No se generó
una APK corregida ni se modificaron los originales. El auditor
completo sigue rechazando las cuatro entradas de laboratorio
en esas APK históricas. Se conserva City3DPerfProbeV7, cuyo
script declara mediciones opcionales en la batalla 3D real;
no se excluyen otros recursos de diagnóstico sin demostrar
su aislamiento respecto del juego.

**Reconciliación:** se reconstruyeron localmente los dos archivos
base @f359aea2 y los del candidato @95ae9540, cotejando sus cuatro
SHA Git remotos:
04f73e58 / d1959788 (base), 7823a156 / 95aa1448 (candidato).
Se unificó la edición de referencias pending exactamente como
#1741 y se mantuvieron los nuevos controles separados. La prueba
`git merge-file -p` con los tres archivos exactos terminó 0/0;
ambos resultados fueron idénticos byte por byte a los blobs
probados de 9f4e2d1c. No se ha realizado merge remoto.
Compare main..rama G11: 2 commits por delante, 0 detrás, sólo
cuatro archivos del fix original. Revalidar al cambiar main o
#1741, probar exportaciones jugable y g11lab antes de integrar.

**Bloqueo medido:** consulta GitHub Actions de repositorio:
436 workflows queued y 21 in_progress en ese corte. No es el
número de jobs ni prueba de una cuota específica. Consulta por
las cinco ramas propias: sólo cinco runs en cola, todos del
head vigente (49076426022, y 49082137513/579/546/532);
ninguno obsoleto de un head anterior. No se cancelaron jobs
ajenos ni se abrió otro PR que aumentara la cola. El auditor
oficial 150972651362 y nuevo preflight 150979325233 todavía
sin resultado. Conservar los gates, no marcar CI PASS por la
reproducción host. Reanudar en 9f4e2d1c, 7f1662d1 (diagnóstico
limpio) y 5bc6d59a (experimento EGL). Prioridad: recuperar
recibo oficial de #1741 y diferencias GLUtils si existen,
verificar y fusionar sólo lo certificado. No se ha certificado
hardware ARM64, actualización persistente ni corrección EGL.

### Comparación ARM64 real y bloqueo comercial de páginas 16 KiB — 13 diciembre 2026

Se descargaron los artifacts ARM64 del run 49076426005
(export-android-debug 150961405684 PASS, mismo checkout cef08e84):
16659944199 TARVOKA-Android-debug-arm64 (ZIP SHA-256
22e84085add9ed2899c6127ea217e6b3d75f5fa3dabf386a5c9421e9aa2a2c7d)
y 16660158269 TARVOKA-Android-debug-identity (ZIP SHA
0cd92b4da622cad6a79723e2625404fbac180d128932fc01c28b51d2aa81fa99).
CRC de ZIP externos e internos correcto. APK real 31,607,364 bytes,
SHA-256 05af80cfa672244390b5341281976b4ed15c831d48a0eb8b71837dc1d32fdb8c,
certificado f614d1738cd090f9dd610e588304be897203d97cb99eb58e5b7014105260f4e1.
Recalculadas firmas v2/v3 RSA/SHA-256, ambas PASS, y tamaño/SHA/cert
idénticos al recibo público. El recibo declara com.edwinrodri12.tarvoka,
0.1.0, versionCode 1, landscape, ARM64 y modo ephemeral. No se
repite aapt ni apksigner oficial local; no hay hardware físico.

**Comparación cruzada** con APK x86_64 c5d868fe (16659569803):
1320 entradas en cada APK, 1238 rutas de recursos iguales.
Cuatro DEX idénticos. En cada ABI dos bibliotecas ELF64 ET_DYN,
machine 183 ARM64 y 62 x86_64, nombres libc++_shared y libgodot_android.
SHA raw distinto en 469 recursos, distribuido así:
- 769/1238 recursos idénticos byte por byte.
- 402 GDC difieren exclusivamente en bytes 12–15 del payload interno
  descomprimido. Los otros 148 GDC son idénticos sin normalizar.
- 14 .import difieren exclusivamente en la línea UID; uid_cache.bin
  difiere en IDs, pero ambos caches contienen las mismas 14 rutas
  y cada UID coincide exactamente con su import en su propia APK.
- 52 .scn difieren únicamente en un sufijo de cinco caracteres
  PackedScene_XXXXX. Se clasifica la diferencia, no se afirma que
  se haya cargado ni demostrado equivalencia semántica en Godot.

Verificado contra código fuente oficial tag 4.3-stable:
modules/gdscript/gdscript_tokenizer_buffer.cpp blob e53bc5bc41ae1526e571932c67da88948d543aaa
(TOKENIZER_VERSION 100, lector lee palabras 0,4,8,16 y comienza
identifiers en 20; escritor reserva 20 bytes sin escribir palabra 12).
core/io/resource_uid.cpp blob c14121a53b3e92776b0280a9bdf069a17800847d
(base 34 y cache u32 count, u64 ID, u32 length, bytes de ruta).
550/550 payloads GDC coinciden tras normalizar sólo esa palabra.
Reporte local /tmp/tarvoka-cross-abi.json SHA
33fbd3cedc85df63a08d52d6549c0031b66b4dd65e40b6e86af7a68e46a381d3.
No se modificaron los APK ni se ocultó una divergencia de instrucciones.

Se repitió la comprobación de remaps con blob bb897983 del fix G11
sobre ARM64: 614/614 referencias legítimas válidas, incluyendo 50
escenas CampaignChapter01..50. Se confirmó la misma fuga de cuatro
entradas G11. La nueva exportación sin laboratorio sigue pendiente.
No se afirma jugabilidad de los 50 capítulos por su presencia.

**Bloqueo P0 comercial 16 KiB:** inspección real de program headers:
libc++_shared.so tiene 3 PT_LOAD con p_align=0x1000;
libgodot_android.so tiene 4 PT_LOAD con p_align=0x1000.
Confirmado independientemente con GNU readelf -lW en los dos ELF
extraídos temporalmente. 0/7 segmentos cumplen 16 KiB; ambos .so
comprimidos DEFLATE (alineación ZIP directa no aplicable).
No es un defecto de firma o de ZIP; no basta modificar p_align
ni empaquetado. Auditor local devuelve FAIL, CLI Python -O exit 1.
Reporte /tmp/tarvoka-16k-alignment.json SHA
975e5f042ad4e7c45b8c285238f29c83cd94d32288dbe1ba6ac58b0170cf8ecb.
No se afirma que falle en todo teléfono, ni se conoce el estado
de un AAB final; no hay prueba real de runtime 16 KiB.

Guía Android oficial vigente:
https://developer.android.com/guide/practices/page-sizes
exige 16 KiB para apps Play orientadas a API 35 o posterior.
Godot 4.5 incorpora soporte nativo:
https://godotengine.org/releases/4.5/#android
Conservar baseline aprobado Godot 4.3; evaluar backport aislado de
plantilla compatible (ambas bibliotecas) frente a actualización de
motor aislada. No cambiar versión en main sin validación. Comprobar
ELF/AAB/APK generadas con tooling oficial y runtime en entorno de
16 KiB (getconf PAGE_SIZE=16384), repetir gates de Godot y ARM64.

**Persistencia:** rama limpia faro/android-archive-diagnostics-clean-staged-20261213:
a893072a añade audit_android_cross_abi.py y test correspondiente,
blobs e345c612de64509174596456e3b890375cd2f8f9 y
8ff14a886964d5acde516409db41c1778fb3389c (7 métodos nuevos).
4933c4a3 añade audit_android_16k_pages.py y test correspondiente,
blobs ae41edf471348b670f619779dca6cd387a4162bd y
8575d0010b91bc5bdf493a9e6890662b327ec106 (6 métodos nuevos).
Blobs exactos cotejados con git hash-object antes de avanzar refs.
61/61 unittest locales en conjunto de 8 módulos, PASS; la prueba
real de alineación deliberadamente FAIL, no un fallo de unittest.
a9e191b7 actualiza runbook ANDROID_ARCHIVE_DIAGNOSTICS.md,
blob dae098a20a02bd7a2883bdd3afe981b4927b68dc.
Compare main..head: 7 commits, 0 detrás, 17 archivos añadidos
exclusivamente tools/qa, sin modificaciones de producción ni CI.

Corte: main f359aea2 intacto, 6/6 trabajos previos PASS,
audit-evidence 150972651362 todavía queued; EGL nuevo
150979325233 queued. No más CI redundante durante bloqueo.
Reanudar desde a9e191b7, fix G11 9f4e2d1c, EGL 5bc6d59a.
Tras auditor oficial y reconciliación, cerrar #1741 y abordar
prioritariamente plantilla 16 KiB / ARM64 / exportación comercial.
No se ha corregido todavía el motor ni validado actualización
persistente; nueva APK comercial no certificada.

### Integración certificada #1741 y ensayos comerciales aislados — 13 diciembre 2026

**Gate Android cerrado.** Run 49076426022, audit-evidence
150972651362 terminó SUCCESS. Artifact oficial 16663357626
(playable-lifecycle-independent-audit) SHA-256
c9cc2ebbac4e6f8157d7601e65cf6e62ea93b338b046140f3b9ad81c7c54ea37.
Se ejecutó realmente audit_android_ci_receipt.py @a9e191b7
contra los 7 ZIP originales y este octavo ZIP oficial: PASS, 8/8
informes coincidentes. Recibo local /tmp/tarvoka-ci-final-replay.json
SHA-256 76909e0ef0b4c8785e267ad453ed8331751239b4ed1e615fa9ca95a5517f2135.
Checkout cef08e84, APK c5d868fe, hashes de los 7 ZIP coinciden.
Los 7 jobs de la matriz y los 5 workflows de #1741 completos SUCCESS.
Se comparó fc0594315..main f359aea2: único archivo ajeno al PR
docs/M03_CORVETTE_ART_V1.md. Head 95ae9540 verificado.
Primer merge devolvió 405 por estado draft; se marcó ready y se
repitieron las comprobaciones. Merge protegido por expected_head_sha,
GitHub SUCCESS: `152393b8dd1d9369fa3798370fb965f15c036dbf`.
Verificado PR merged=true, main en ese SHA, exactamente 17 archivos
del candidato, y blob M03 7ea0a1f876819fe6a205dd9c92ea05b2013c0c7c
idéntico antes/después. Post-merge push runs 49084188294 (Godot
headless rules), 49084188225 (G15 native QA) en cola.
Esto no corrige EGL universal ni certifica una APK comercial.

**SDK comercial confirmado:** lectura local directa de AXML binario
de ambos APK originales (sin aapt local, parseo ad hoc con límites de
chunks y stack). ARM64 16659944199: manifest SHA
85ae274b693756026f7fdc2c6b112aa9afd7ff3bc6b8aa0e5bc826225f5e1ab3,
com.edwinrodri12.tarvoka; x86_64 16659569803 manifest SHA
7a9e7d8fc548dbd16a72a80fc3e948c1be8b0714663258bd8ea720bdf009d344,
com.edwinrodri12.tarvoka.playableqa. Ambos minSdk 21, targetSdk 34,
debuggable=true, extractNativeLibs=true. Son builds de QA, no release.
Google Play para nuevas apps de teléfono exige API 36 desde
31 agosto 2026; 16 KiB por sí solo no basta:
https://support.google.com/googleplay/android-developer/answer/11926878
https://developer.android.com/guide/practices/page-sizes

**Ruta A, backport nativo conservando 4.3:** se cotejaron upstream
Godot PR #105611 (NDK/sysroot), #106152 (Gradle/SDK), #106358 (r28b)
y sus archivos exactos en tag 4.3-stable commit 77dcf97d82cbfe4e4615475fa52ca03da645dbd8.
Rama `faro/android-16k-native-backport-staged-20261213`
@`365c981151960b33727c1aad43374db2d6f7b064` (parent a9e191b7).
prepare_godot43_android16k.py verifica source HEAD, los tres blobs,
clean tracked state y anchors únicos; cambia NDK 23.2→28.1.13356709,
ruta libc++ LLVM sysroot Linux, flag max-page-size=16384 sólo ABI 64.
No toca API SDK ni código TARVOKA. Es una adaptación experimental,
no un cherry-pick completo ni un motor compilado. audit_godot43_native_16k.py
verifica ambos ELF reales y rechaza librerías faltantes/extras.
Blobs exactos probados:
f5da578a3fe76e4635e4bc7e7665b410be246e28,
e5936d6861388fe7b3934e80b017066d1b9af8a9,
7f095941f12b5c10d0dccc052324b0b859148bf6,
eaaded7236e561ee634825edf283357671a20468.
7/7 unittest locales (5 preparación, 2 par ELF), cuatro anchors
cotejados 1/1 cada uno contra fuentes oficiales. Compilación real
de dos pares de pequeños ELF AArch64 con clang/LLD local:
4 KiB 6/6 segmentos p_align=4096, auditor FAIL exit 1;
16 KiB 6/6 p_align=16384, PASS exit 0. Son muestras de enlazado,
NO Godot ni libc++ reales; no se publica como plantilla.
Sin NDK/SCons ni acceso git público local. Workflow experimental
android-godot43-native-16k-trial.yml con único push branch-scoped,
preflight antes de descargar NDK, build SCons arm64 debug sin
Gradle/APK, readelf y hashes de ambas bibliotecas, conserva logs.
Run 49084100411 job 150985451206 queued. Sólo un workflow activado.

**Reconciliación G11 y diagnósticos:** rama
`faro/android-release-qa-integration-staged-20261213`
@`7fd32cc68319e39795d14e9510e3dd523bf2b40e` (parent main
152393b8, padres adicionales a9e191b7 y 9f4e2d1c).
Compare confirmó 22 archivos esperados, 17 diagnósticos/doc,
3 blobs exactos del fix G11, workflow G11 con push branch-scoped
y Android debug workflow con push branch-scoped y 8 módulos host.
Verificadas ausencias de solapes en tools/qa y blobs actuales
de main equivalentes a la reconciliación previa. Repetidas
localmente 61/61 diagnósticos y 8/8 boundary (los métodos de
boundary desde su directorio tools; primer intento de discover
desde directorio padre encontró 0 tests, corregido).
Se activaron exactamente dos workflows por push, sin PR adicional:
49084337401 Android debug (job 150986213277) y 49084337413 G11
stress lab (150986213294), ambos queued. Validar ambas APK reales
y el aislamiento antes de merge; no fusionar aún. No se incluyó
ningún cambio experimental de EGL o motor.

**Ruta B, alternativa oficial API 36:** fuentes tag 4.6.3-stable
35e80b3a8822a9df9be390814b62f44c0a9c69e8 declaran compileSdk 36,
targetSdk 36, buildTools 36.1.0, NDK 29.0.14206865; mínimo 24
en esa versión vs 21 actual (impacto de compatibilidad a valorar).
Se verificaron hashes de release oficial godotengine/godot-builds:
desktop 71,806,687 bytes SHA256
d0bc2113065e481c9c2c2b2c37daa4e8be3fe9e27f0ab9ab0b6096e9a37907f3;
templates 1,255,918,323 bytes SHA256
3fbe2c0e2dec9d537ab9ec97bcf8da91dcf23357fc51f67092dd068d839290a8.
No se descargaron plantillas aún. Rama independiente
`faro/android-godot463-compatibility-staged-20261213`
@`1ff7575f61c8687f5bad3f49da4caa650072834f` parent 152393b8,
sólo 3 archivos: compare_android_engine_references.py, test y
workflow android-godot463-compatibility-trial.yml.
3/3 pruebas locales, blobs 72a83839d36b674cf551772ed59414e4be0a4cf5
y 85b2f6a426eb8b3f47a2d97cb97d046cbded63dd. Sobre las dos
referencias 4.3 reales, auto-comparación 7 estados y 22 taps PASS;
alteraciones de taps deliberadas FAIL. Esto prueba comparador,
no ejecución de 4.6.3. El trial descarga sólo binario desktop
oficial con SHA verificado, reimporta checkout desechable,
ejecuta contratos con perfiles aislados, exige recibos exactos
y compara estados y coordenadas físicas redondeadas con artifact
certificado, guarda cambios de importación. Run 49084582833 queued,
sólo un workflow. Si PASS, ensayar exportación API 36/16 KiB en
rama separada; si FAIL, diagnosticar antes de migrar. No se cambia
versión del motor en main ni se promete equivalencia visual.

Corte de esta ejecución: 79 métodos unittest locales realmente
aprobados (61+8+7+3, 10 nuevos); más 6/6 segmentos de cada par
de muestras ELF con el resultado esperado. Main 152393b8,
#1741 merged. EGL 49082137579 job 150979325233 queued.
Nuevos gates 49084100411, 49084337401/413, 49084582833 queued.
Reanudar con sus artefactos y resultados; no repetir builds
ni añadir más matrices mientras estén pendientes. Conservadas
ramas paralelas de otros agentes. La corrección 16 KiB/API36,
exportación comercial AAB, ARM64 física y actualización con
firma persistente siguen pendientes; no se han certificado.

### Preflight comercial AAB y verificación de certificado de subida — 13 diciembre 2026

Se añade rama independiente
`faro/android-commercial-preflight-staged-20261213`, parent
7fd32cc68319e39795d14e9510e3dd523bf2b40e (candidato de exportación
G11 y diagnósticos). No se abre PR ni se modifican workflows.
Commits:
- 0e8c0d3d421deb67b124e2f1e2b621a69237c2ce: auditor preflight
  comercial y sus pruebas. Blobs ef00693cbf9a016b84c258cb73fa7c6ef3c25d03
  y 61e82c9665f8be4d6f7b36e6ef4311d83e5489b0.
- 1f237fc3764c59dd5b69f9b8797dde626b9aa5aa: verificador Java
  VerifyAabUploadSignature.java y sus pruebas. Blobs
  2a6d23496989d6867f1a36f63c48572bc7edd7d7 y
  cc1385f2f565024e782332ace972601e85af194e.
- ad500858309733cfd3882264f43534de33448ae7: runbook actualizado,
  blob ab576d8a02e28e4268259f70fce208713a3c0743.

Los cuatro blobs de código/pruebas se cotejaron con git hash-object
local antes de publicar. Se ejecutaron 61/61 diagnósticos previos,
7/7 nuevas pruebas Python de preflight y 6/6 de firma JDK:
74/74 métodos en esta ejecución. La revisión de APK usa lectura
AXML real UTF-8/UTF-16, tipos y límites de chunks, no un dump
desvinculado. Gate de política comprueba package, versionCode
ascendente respecto al código anterior suministrado, targetSdk>=36,
minSdk válido, no debuggable/testOnly. Para AAB exige bundletool
con SHA fijado, validate y dump manifest/config del mismo archivo,
ambas bibliotecas base ARM64, ELF PT_LOAD de 16 KiB y configuración
explícita PAGE_ALIGNMENT_16K/64K. Se verifican hashes antes y después.
Es gate conservador del proyecto, no soporta fallback comprimido ni
ABIs fuera de ARM64/x86_64; AAB con tales formatos requiere revisión.
No certifica APKs generados ni runtime. Las pruebas AAB Python usan
ZIP sintéticos y salida bundletool simulada, no un AAB Android válido.

Resultado real sobre ARM64 artifact 16659944199, APK SHA
05af80cfa672244390b5341281976b4ed15c831d48a0eb8b71837dc1d32fdb8c:
preflight FAIL, exit 1 tanto normal como Python -O, JSON idéntico.
Motivos target_sdk_below_36, debuggable, native_alignment, not_aab.
Recibo local /tmp/tarvoka-release-preflight.json SHA256
c5d1740fe5c8ebfca344330171cf44c42d86b0b84248eea01c501c4b8e35492e.
Lectura AXML de x86_64 16659569803 confirma package separado
com.edwinrodri12.tarvoka.playableqa, versionCode 1, minSdk21,
targetSdk34, debuggable true. No ejecutar gate ARM64 sobre ABI x86.
Estos FAIL comerciales esperados no invalidan la certificación QA.

La firma JDK verifica con JarFile y lectura completa cada entrada
de payload, exactamente un signer, certificado SHA-256 esperado
suministrado independientemente, sin duplicados, rutas ambiguas,
entradas añadidas sin firma ni metadatos AAB obligatorios sin firma.
Los seis tests generaron un JAR con extensión AAB de laboratorio
firmado realmente mediante keytool/jarsigner RSA 2048 y tres
archivos de payload; PASS. Rechazados certificado distinto, ZIP
sin firma, payload alterado, entrada nueva sin firma y duplicado.
Clave temporal eliminada al cerrar test; ninguna credencial
TARVOKA generada, consultada o modificada. No es un AAB válido
para Android, no valida confianza de certificado ni Play-managed
app signing. Comprobación del certificado de subida real pendiente.

Se consultó metadata oficial de google/bundletool releases/latest:
1.18.3, asset bundletool-all-1.18.3.jar 32,520,401 bytes,
SHA256 a099cfa1543f55593bc2ed16a70a7c67fe54b1747bb7301f37fdfd6d91028e29.
El runbook documenta URL, pin y comandos de ambos gates, cuyos
recibos deben tener el mismo SHA exacto del AAB. No se descargó
ni ejecutó el JAR bundletool ni existe AAB comercial real. Próximo
paso tras compilación compatible: exportar AAB, ejecutar gates
estáticos y firma, generar APKs con tooling oficial, comprobar
instalación/actualización y runtime 4/16 KiB. Mantener separadas
identidad de subida, QA y Play app-signing. Política confirmada
https://support.google.com/googleplay/android-developer/answer/11926878
y https://developer.android.com/guide/practices/page-sizes.

Corte: main 152393b8 intacto; post-merge G15 49084188225 SUCCESS,
headless rules 49084188294 queued. Las cinco ejecuciones de
exportación/compatibilidad/EGL 49084100411, 49084337401,
49084337413, 49084582833, 49082137579 siguen queued.
No lanzar otro CI ni duplicar compilaciones mientras continúe
bloqueo. Reanudar en ad500858, junto con las ramas de ensayos
365c9811, 7fd32cc6, 1ff7575f y 5bc6d59a; certificar artefactos
cuando existan y reconciliar sólo cambios validados. No declarar
el videojuego listo para Play ni certificar hardware físico.

### Resultado de exportación G11 jugable y resolución del preflight GLUtils — 13 diciembre 2026

**Exportación ARM64 corregida:** run 49084337401, job
150986213277 SUCCESS sobre 7fd32cc6. Logs CI confirman
31 tests identidad, 8 ELF, 8 boundary y 61 diagnósticos PASS,
12 PNG launcher verificados, apksigner PASS, 1234 recursos
legítimos, 614 remaps/imports resueltos, no fuentes studio/QA.
Descargados y auditados localmente:
- 16663979221 TARVOKA-Android-debug-arm64, ZIP SHA256
  1e8ada920bdad7864117760919d4c31fa4e126cd1675e9ee268396a85a71a8de.
- 16664720619 TARVOKA-Android-debug-identity, ZIP SHA256
  4bee16c95ab332102ae63341e1324e90097e3a662f061380474743780277d2ac.
CRC externo/interno correcto. APK SHA
61948a7cc3651b7aeb68401a7052e9a579ad4102f083312bf79d3ab707c79929,
31,594,669 bytes, certificado SHA
ba1235b9f71e9b11ecba832e695d89c8756478940706913c4831b1413e652bf9.
Firma v2/v3 RSA/SHA256 recalculada localmente PASS. Identidad,
tamaño y SHA coinciden con recibo @7fd32cc6, modo ephemeral,
physical_android_validation=false.

Auditor boundary exacto blob bb897983 sobre APK nueva PASS:
1234 recursos, 614 remaps/imports. Comparación de inventario
con ARM64 anterior 16659944199: 1320→1316 entradas totales;
exactamente las cuatro entradas G11 previstas desaparecen,
sin ninguna añadida. Las cuatro DEX y ambas bibliotecas ARM64
son idénticas byte por byte, ningún otro archivo fuera de assets
y META-INF cambia. Comparación en memoria de recursos comunes
(no modificar APK firmadas), mediante audit_android_cross_abi:
671 exactos, 497 GDC difieren sólo en palabra no leída de
encabezado interno 4.3, 14 import UID, 1 cache UID, 51 sufijos
PackedScene. Todas las rutas legítimas permanecen. No se afirma
equivalencia visual o runtime general. APK nueva sigue target34,
debuggable, ELF 4KiB, no AAB: nuevo preflight comercial FAIL
esperado. Certificado efímero distinto; no prueba de actualización.
G11 lab dedicado 49084337413 aún queued; no integrar el candidato
completo antes de certificar que el lab mantiene sus 4 recursos.

**EGL:** run 49082137579 FAIL en preflight DEX, compare-runtime
SKIP, los 18 hashes Maven PASS. El gate temprano evitó descargar
plantillas/NDK. Artifact 16663963811 (13 entradas, CRC correcto)
SHA256 6f54d492117e242dacb197ff93bedfaf2bb8b1e943e08d2897f38baebdecb6bd.
Se comprobó el único diff real y sus 3 hashes:
GLUtils.smali antes f10ae56e572276b9cd13bdbd059ed97bd6a23af7ff033904aa644d5474fb67d9;
después 9b0df71d43c03d07b39b9f60bf66862407748cee3d3b6732e03cb3a96db8922c;
diff 3c9ff38ee56243092fd0d9489ae803b427287abea1592dd24a3cea51b4793a76.
Única diferencia exacta: .field public static final DEBUG:Z = false
pasa a .field public static final DEBUG:Z. No clases añadidas
ni eliminadas, instrucciones/otros bytes de la representación
iguales. AOSP DEX static_values_off define cero/null por defecto
para campos estáticos omitidos; VALUE_BOOLEAN 0 = false.
https://source.android.com/docs/core/runtime/dex-format
Por ello la diferencia observada tiene la misma inicialización
en DEX. No se generaliza a otros campos/clases/versiones.

Commit experimental 3828ef3fa3402c19a0358f4e1f78e5c7d8baa392
en #1737, dos archivos repack y tests, blobs
5b12f981625fed4f8852a476be9e54fd3fcfee0d,
ec2187f4f9e577d3b3b2f04cc351298edce90e17.
Admite exclusivamente la ruta GLUtils y ambos SHA exactos,
y exige que la sustitución de una sola línea reproduzca todos
los bytes del after. Se usa para el preflight y control histórico,
se registra la equivalencia en recibo; mantiene comparación
control vs patched de todas las clases no-GL estrictamente exacta,
igualdad de inventarios y todos los otros rechazos. 8/8 métodos
unittest (2 nuevos); replay de los bytes reales del artifact PASS,
mutación de un byte/salto de línea rechazada. No se ejecutó
smali local ni se certificó el roundtrip nuevo. Nuevo run
49085897370 job 150991135217 queued, otros workflows de PR
49085897319/342/312 también queued. No merge del experimento.

Total comprobado esta ejecución: 82 métodos unittest locales
(74 preflight/diagnósticos + 8 EGL; 15 nuevos), además de
replay de APK y firma reales. Main 152393b8 intacto.
Punto de reanudación ad500858 (preflight comercial), 3828ef3f
(EGL), 7fd32cc6 (exportación jugable PASS). Pendientes en cola:
49084337413 G11 lab, 49084100411 native 16KiB,
49084582833 Godot 4.6.3, 49085897370 EGL y
49084188294 reglas post-merge. Esperar resultados de esos gates
antes de otra integración; no duplicar pruebas ni lanzar más
CI sin nueva evidencia. Sin AAB, ARM64 física o corrección
universal EGL certificada.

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
