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

### 14 diciembre 2026 — Candidato limpio de integración de interfaz móvil

Main verificado en `66acf4a7a2bd46bf085473af66abae6e07bab840`. Candidato limpio `qa/mobile-safe-ui-clean-m06-20261214`, commit `c0c0811cc5f4b7cab3e60a9affaf8a56aac35f51`, árbol `36c6d2fc1b691fa4116bb25c56aa0e14b6b6c7d8`: un commit directamente sobre main, 35 archivos, cero commits detrás. Se seleccionaron blobs exactos de 19 clases UI, 11 pruebas del candidato consolidado, 4 archivos del adaptador/instalador y sus pruebas, y la prueba de transiciones cacheadas de `dbeda830fd618b9dfbefd5e4fff7b88d8ae1e5b3` (run 49388877255 SUCCESS). No se trasladaron workflows experimentales, documentos de QA, cambios de motor/exportación, modelos, sonido ni recursos de juego. El adaptador sigue siendo opt-in; la rama no constituye activación comercial ni se integra aún en main.

Validación separada `qa/mobile-safe-ui-clean-validation-20261214`: prueba nueva `tests/test_mobile_safe_no_adapter.gd` en ad3edf5a9863ccef20d4d3159b037cb2f6d68415, workflow 790f1ecc953169e02b963b23b6c5fbc533574386, run 49422138582 en cola. Comprueba equivalencia de los 35 archivos con sus fuentes, ausencia de cambios a project.godot/export_presets.cfg/exportación ordinaria, pruebas Java/instalador y 14 suites Godot (incluida ausencia del singleton, transiciones cacheadas y preservación de partidas). La nueva prueba no ha sido ejecutada todavía; no se afirma compatibilidad final de escritorio, Web o Android. El candidato limpio permanece separado de este workflow.

Coordinación: se revisó `qa/safe-ui-audio-reconciliation-20261214` (22672e50acd31f817907d697ec24f7fb7e752abe) y no se alteró su código ni rama; tampoco la rama naval. Los runs 49420904712 y 49421071238 seguían en cola en el último control. Siguiente paso: comprobar esos resultados y 49422138582; solo después decidir integración con la rama principal y preparar la combinación comercial de API36/ARM64/16KiB. No hay nuevo APK construido ni prueba física en esta ejecución.

### 14 diciembre 2026 — Auditoría independiente de la reconciliación Android/M08

Main observado `135c3c64c0ebbe2eb23ae12ec701fbb036c66882`, árbol `1992b99176f61b87dc3dafb127117f39e805324f`. Candidato `qa/mobile-safe-ui-clean-api35-m08-20261214` @ `4e98ff9e3f38843d6d58993e5727539c96ad82dd`, árbol `3e5b242f12a00710decf1d9be41ab97e83b6d5a3`, padre exacto main, 1 commit delante y 0 detrás. Comparación independiente de inventarios Git con el donante API35/36 `e2858ceda8129c1b0d20767278c3e155718f0477`: 35 rutas, 34 blobs idénticos, ninguna ausente. Solo cambia `scripts/ui/Battle3DMapView.gd`: blob candidato `1ce4c389c6910f3d7ec37b3697807a4ffedcb455`, donante `c76039caca1944b4fd77066a63fd5c4f25ba509a`. No hay cambios de exportación, modelos, reglas o sonido en ese delta.

Se recuperaron los cuatro textos completos del mapa (base M06 66acf4a7, donante e2858ced, main M08 135c3c64 y candidato 4e98ff9e). Una comparación independiente por funciones de nivel superior, normalizando únicamente líneas en blanco y comentarios finales entre funciones, verificó 107 métodos del candidato, sin nombres duplicados, sin conflictos y sin métodos divergentes respecto de la unión esperada. El preámbulo completo coincide con main y no había sido modificado por el donante UI. Siete métodos UI preservados: _ready, _reflow_3d_hud, _layout_3d_unit_detail, _layout_3d_building_card, _set_immersive_mode, _safe_3d_overlay_rect, _relayout_3d_safe_overlays. Nueve métodos M08 preservados: sync_live_battle, open_from_state, open_from_board, _confirm_3d_order, _refresh_from_board, close_view, _disconnect_m08_ai_events, _record_m08_ai_action, _play_m08_effects. La comparación por líneas detectó únicamente el traslado de las dos funciones UI auxiliares al final del archivo respecto a una composición textual mecánica; no se confunde igualdad semántica estructural con igualdad byte a byte del archivo ni con ejecución de Godot.

Control GitHub Actions: 49420904712 (recuperación runtime M06), 49421071238 (consolidado resize/API36), 49422138582 (compatibilidad sin adaptador), 49423093191 (ARM64/16KiB), 49423920267 (identidad plantilla ARM64), 49424434691 (delta recursos APK), 49425097290 (replay conjunto firmado), 49425801851 (API35/36) seguían todos en estado queued, sin conclusión. Se verificó adicionalmente que 49349685276 concluyó SUCCESS en la rama qa/m06-android-live-board-20261214 @ 7d684944; ese resultado no certifica el nuevo candidato M08. No se iniciaron compilaciones redundantes ni se fusionó main. Reanudar revisando estos ocho resultados y ejecutando validación específica sobre el candidato M08 exacto, antes de trasladarlo a main o activar la receta ARM64 siguiente. La certificación física y comercial sigue pendiente.

Se dejó preparada la receta separada `.github/workflows/mobile-safe-ui-m08-validation.yml` en commit `2a47f1a52925e06d048a4f4aa9e5dd9bdf58cda9`, blob remoto confirmado `f7208bf7b3edcd5197f0dae5e539a04a5122f09e`. Reutiliza las 14 suites UI, adaptador Java e instalador, fija checkout al candidato M08 exacto, recupera la prueba sin adaptador desde su commit inmutable, automatiza el inventario de 35 rutas y la unión de 107 métodos, añade las dos pruebas M08 confirmadas de movimiento y batalla real y exige cuatro PNG de 900x650 con huellas RGB diferentes. Solo se activa mediante push del marcador `tools/qa/activate_mobile_safe_m08_validation.json` con contenido exacto `{"source_commit":"4e98ff9e3f38843d6d58993e5727539c96ad82dd","scope":"native_qa_no_export"}`. No se ha creado el marcador: la cola previa sigue pendiente y esta receta no ha sido ejecutada ni certificada. La comparación independiente comprobó que el conjunto esperado del donante contiene 35 rutas. Revisar resultados anteriores y activar esta prueba si procede; no modifica exportación ni publica artefactos comerciales.

### 14 diciembre 2026 — Revocación de muestra Android durante transición de actividad

Rama aislada `qa/android-safe-insets-publication-lifecycle-20261214`, basada en candidato M08 exacto `4e98ff9e3f38843d6d58993e5727539c96ad82dd`. Defecto reproducido con el Java original (blob cf1ef8568317f6e78dba92ebe45f2f2fcf10ba56): si el foco desaparece durante la lectura de insets, la publicación puede aceptar geometría obsoleta; si se marca finishing/destroyed durante la lectura, el callback podía salir conservando la muestra anterior. La prueba original falló con AssertionError: stale sample after focus API35 (salida 1).

- `ab16ab18739de225236ebf754020d4ff8b54a32c`: corrige `tools/android/TarvokaSafeInsets.java`, blob ece3655ebd70b330f5a0a44eae92f5b8a0249df2. Dentro del bloqueo de publicación y solo si el lease sigue siendo propietario, revoca el snapshot al detectar finishing, destroyed o falta de foco. No altera la política de barras, el hilo de lectura ni los presets.
- `dea50d904bbf49c14bc8eae357848b5a80a7b210`: añade `tools/qa/test_safe_insets_publication.py`, blob 862fac0e78e5f3ad5b983653fbde616d4944a383, igual al archivo local ejecutado. JDK con dobles de Android/Godot: pérdida de foco, finishing y destroyed durante lectura, recuperación antes del siguiente sondeo, rechazo de muestra nueva y anterior, no registra falsos avisos, nueva captura y recuperación única. 6 escenarios API35/36 por modo normal y -O, 12/12 comprobaciones de escenario, stdout idéntico SHA256 90cbaabfa6d65a6c111705f34a536f3a2d6024be2a6437f00f6dc523d4fdba36; Java SHA256 aafa1da292d3de56fb4e47787a680800f867d591cdb09d09205b333a139c5671. El Java se reconstruyó completo desde GitHub, se cotejó el blob original antes de modificar y se confirmó el blob corregido remoto después. Avisos javac --release 8 esperados. Se trata de una regresión host determinista, no de prueba sobre Android físico ni de una garantía de ausencia de cualquier carrera de foco.

Los ocho runs anteriores seguían queued en el control; no se activó el marcador M08 anterior ni se modificaron fuentes fijadas, main, exportaciones o firma. Siguiente paso: repetir suite Java completa con la corrección, integrar solo tras validaciones pendientes y actualizar pins/recibos de futuras recetas si se adopta el nuevo blob. No reemplazar retrospectivamente los candidatos usados por workflows ya lanzados.

Validación ampliada: recuperado completo el test Java anterior `tools/qa/test_safe_insets_java.py`, blob original exacto 65072b3c8ece32fd4d63c0995e71353240e88616. JDK local javac 21.0.12.1, --release 8: 9/9 grupos normales y 9/9 optimizados con el Java corregido; stdout idéntico SHA256 39408f16a036cc1bc1281f4e8d8f78dbce94de6cb41a2e6d6e597aae3ee1b774. Total 30 grupos/escenarios positivos contando nueva prueba. Se ejecutaron además las seis variantes negativas por separado sobre el Java original; cada una rechazó la muestra obsoleta mediante su AssertionError específico (API35/36, focus/finishing/destroyed), no por error de compilación. Estas ejecuciones negativas usaron copias temporales del test para seleccionar un escenario.

Commit `49d5474aeff44af679ef4287346f18cf7e6e15f9`, blob bbaf47d7b946d6a2c84b32dae8ca570e0d6828b0: se actualizó exclusivamente la receta M08 aún no activada, conserva comprobaciones de la base limpia y exige delta de dos archivos, ancestría y blobs fijados. Añade repetición Java normal/-O, comparación de stdout y seis recibos de publicación. Nuevo marcador exacto (sustituye el anterior, que nunca se activó): `{"source_commit":"dea50d904bbf49c14bc8eae357848b5a80a7b210","scope":"native_qa_no_export"}`. La receta no se ha ejecutado; no se modifican los runs ya iniciados ni los pins de ARM64. El candidato corregido tiene exactamente dos commits adicionales y dos archivos cambiados respecto a 4e98ff9e, confirmado mediante comparación GitHub.

### 14 diciembre 2026 — Reconciliación aislada con integración A04 concurrente

Main avanzó durante la sesión de 135c3c64c0ebbe2eb23ae12ec701fbb036c66882 a `debfdd85556b605f05e8ede92ef83d8e881b6b2f`, árbol 424d4b9d7aef9236c91a41c7c8ab5dfda6f6ffdc, 79 commits y 19 rutas A04. No se modificó main desde este trabajo. Comparado con los 36 archivos del candidato Android corregido, solo se solapa `scripts/ui/Battle3DMapView.gd`.

Nueva rama `qa/mobile-safe-ui-clean-a04-lifecycle-20261214` @ `b28ef6f2c5bf6a989c3ea519c790dd4d074d170d`, árbol 32b205c24df3103f3caa5498031fd9de9a0d281e, padre exacto main A04. Se transfirieron 35 blobs exactos desde dea50d90 (incluida corrección Java y test) y se compuso solo el mapa 3D (blob d3b3c7993dd738dbad7e74c2764ca707417e1469). Comparación de 111 métodos, 7 modificaciones UI y 10 A04 sin conflictos, preámbulo exacto de main, sin métodos faltantes. A04 preserva sync_live_battle, open_from_state, open_from_board, _confirm_3d_order, _refresh_from_board, close_view, _disconnect_a04_ai_events, _record_a04_ai_action, _play_a04_effects, _resume_a04_wrecks. Se conservaron los modos originales de los 36 archivos. Verificado head remoto, delta 36 archivos y relación 1 delante/0 detrás del main A04. El primer intento de construir árbol excedió el límite de llamadas; se dividió en operaciones menores y se confirmó la persistencia del segundo intento.

Este nuevo candidato aún requiere pruebas Godot y Android; no se integra main. No cambiar pins de runs en cola. Antes de activar validación nativa final, adaptar receta M08 al candidato A04 y añadir pruebas confirmadas A04; revisar si main vuelve a avanzar. Los ocho runs previos seguían queued en el último control. Ningún APK o AAB nuevo construido.

Commit `7dc98c270e7dfc3f17473c44bca5220793528d01`, blob 172ca67ea84ef9ed8eada659baedbd72b004a157: receta aún no activada actualizada al candidato A04 b28ef6f2. Conserva las comprobaciones M08 y Java, exige padre A04, delta de 36 rutas, 35 blobs idénticos y unión de 111 métodos con los diez cambios A04. Añade pruebas nativas A04 shared_studio_tactical y confirmed_actions con recibos originales y conservación de evidencias. El marcador de activación vigente pasa a ser `{"source_commit":"b28ef6f2c5bf6a989c3ea519c790dd4d074d170d","scope":"native_qa_no_export"}`. No se ha creado: evitar repetir trabajo en cola y confirmar las validaciones anteriores. La receta y la reconciliación A04 son todavía pendientes de ejecución Godot; las pruebas Java host de la corrección sí están verificadas en el blob idéntico.

### 14 diciembre 2026 — Matriz independiente de validación nativa Android/A04/M08

Main comprobado `debfdd85556b605f05e8ede92ef83d8e881b6b2f`, candidato exacto `b28ef6f2c5bf6a989c3ea519c790dd4d074d170d`, sin cambios de juego ni exportación en esta ejecución. Ocho runs anteriores seguían queued; ninguno se canceló ni duplicó.

- `24d24799f13496c08b1ba901c9a43590dda28be5`: `tools/qa/run_mobile_native_matrix.py`, blob 67f78c6de393c24d74cce65c4cf24a66f6346c1b. 18 suites (14 headless + 4 gráficas), todas mediante el ejecutor aislado existente, recibos stdout exactos, timeout independiente de probe/script y timeout externo con grupo de proceso, registra todos los fallos sin impedir suites posteriores, evidencia exclusiva, SHA256 de cada log y JSON actualizado tras cada resultado. Conserva pantallas Xvfb 1280x960 M08 y 1280x720 A04 y el rechazo de ERROR gráfico.
- `0123a282706fb02078f58924171da33d2874f17e`: `tools/qa/test_run_mobile_native_matrix.py`, blob 02cac708dd4c91e8330034377146350866d9ecce. Fixtures host: 7/7 normal y 7/7 -O. Incluye éxito, rechazo de evidencia preexistente, continuación tras fallos, recibo ausente/parcial y probe ausente, fallo gráfico, plan inválido, error de lanzamiento y timeout exterior simulado. Ambos blobs coinciden con archivos locales ejecutados.
- Repetición local adicional con el ejecutor original completo `tools/run_isolated_godot_qa.py` blob 50cb585e8f1a9051938846895453613df5352999, reconstruido y cotejado, motor simulado y Xvfb real. 18/18 casos, 18 perfiles distintos, cero directorios residuales. JSON SHA256 86e1aba0c368ee6d6deb663d84b2b7c651cb748622bf586f651f2b6fd01c8c35. Negativo separado: recibo solo en stderr rechazado por runner original, error gráfico rechazado por matriz y A04 posterior aprobado en fixture; JSON SHA256 8c6a74fbef10b73dcd1ef85559f7a0b62ef3a1894b703aa0c61fca35985f40f0. No se trata de pruebas de motor Godot, juego o dispositivo físico.
- `23d61346dfdca5f4d3f911801370c484f056b98a`: workflow mobile-safe-ui-m08-validation.yml blob 6fb616e682e1aa8dae629fd05ee104ef44224a76. Autentica herramientas y prueba no-adapter por blob, ejecuta fixtures antes de Godot, conserva auditorías de transferencia y Java, usa matriz de 18 suites y verifica capturas M08 y A04 por separado aunque otro test falle. Añade comprobación A04 de nueve PNG y seis diferencias de pose con umbral original de 35 píxeles, sin exigir opacidad adicional no especificada por A04. Tiempo máximo de job aumentado a 150 minutos para cubrir presupuestos de probes + suites sin cortar evidencia. No se promete duración real. No se disponía de Godot ni ADB local; descarga directa no resolvió DNS.
- `163a46da06651e01b08ffeecf0026e339bf04c9f`: marcador de activación exacto creado tras comprobar main y rama. Se decidió activar esta única prueba nativa por corresponder al candidato A04/M08 más reciente y a corrección Java; no repite builds APK/AAB anteriores. GitHub confirmó run `49432984818`, estado queued, sin conclusión al consultar por commit push. No modifica main ni habilita adaptador en producción.

Siguiente paso: revisar 49432984818 y los ocho runs previos (49420904712, 49421071238, 49422138582, 49423093191, 49423920267, 49424434691, 49425097290, 49425801851). No repetir la activación mientras exista el run. Si concluye, autenticar matriz completa 18/18, recibos Java y evidencias M08/A04 sobre el candidato exacto, corregir resultados concretos y comparar main antes de decidir integración. Android API35/36, ARM64/16KiB y certificación física siguen pendientes.

### 14 diciembre 2026 — Confirmación del APK M06 y cruce independiente de recibos

La ejecución 49421071238 todavía figura queued, pero su job **build** 152121321934 concluyó SUCCESS (exportación 23:54 UTC del 14 diciembre). Verificado por API de jobs, logs completos y descarga de artefactos, no solamente estado agregado. El job runtime 152131316531 continúa queued. El driver 152120743706 de 49420904712 también está SUCCESS; quedan sus dos jobs runtime. Ninguna de estas pruebas certifica todavía el nuevo candidato A04/M08.

Artefactos reales recuperados y cotejados SHA256, tamaños y CRC completos:
- 16825620655, m06-resize-consolidated-immutable-apk, 37.358.932 bytes, SHA256 b5afdde92cf21aee994e9e01536e4f0f7a61a17c1a4766c6892aaffb036fa27c, siete archivos.
- 16823444656, m06-resize-consolidated-build-evidence, 26.814 bytes, SHA256 430853da2d5ecff3d7aebe0fbc29091b9ebfc1ef32037e04f563ced03aa74438, treinta archivos.

APK de QA 37.556.111 bytes, SHA256 4f02b01c8e87dff433986535fab78f5ab6d89c1cad858c3c697c7100e89ad0ce, fuente exacta 7a7ad67dc21abfbe5dbdb742b3f58a8aaaf5b131 y árbol 0928c3b96ab19ddc81765ff31877d5029f116d51. 1.421 entradas ZIP, 1.314 recursos según auditor de build, escena Main, nueve sprites HQ, sin fuentes Studio/QA según ese auditor. Dos ELF64 x86_64, SHA256 libc++ 22b0fa946465327af7ad84a32787595d03d2667b53f2304ec72f0a80b34fc393 y Godot e22959e2b4ef7b4cb8a1da646a6586020ba64fe87ee20b5304128fd0e956e80d. Manifiesto d15e90fa32c5b47a19e38bf83b3dc42afec183e34cca7dcf4cc8fb073e0defa0, paquete com.edwinrodri12.tarvoka.playableqa, target36, debuggable, sin permisos según el recibo binario. Firma CI reporta v1/v2/v3 verificadas, un firmante certificado SHA256 5979c4d0d726d2a2964f1179082fb7f21dc1d083ecc145964b2ea14bf5ab6dd0, v4 no verificada por ese transcript. Se conserva .idsig con SHA256 5041a4715062549fb7eda10461ac8458abedbeaa4bcb533afe0a4bc0ee7a4e45, no se afirma verificación v4 ni instalación. Las claves son desechables de QA, no comerciales.

Implementación complementaria a los auditores previos de delta y firma (no los reemplaza):
- `f4db7e0e76a4a369f479fe723cd87cd08293baa9`: tools/qa/audit_m06_build_pair.py, blob 60b985e0955d86bb6cd115e44ac40f62b95512a1. Vincula los dos ZIP fijados, fuentes y árbol, recibo payload, inventario exacto de APK, manifiesto, ELF y hashes nativos, Java Back y recibo de plugin, certificado DER incluido frente al transcript CI, nueve logs de suites Godot con probe y recibos exactos, 57 ejecuciones de casos host (incluida repetición normal/-O del instalador). No es verificación criptográfica independiente v2/v3 ni interpreta por sí mismo el manifiesto binario; coteja recibos existentes con bytes.
- `f970513eeda8cc85ae22112650cce44f6fbcd2aa`: tools/qa/test_audit_m06_build_pair.py, blob 9961516ef9bb81c079f94731ff89de62cd07e9b1. Pruebas sobre los dos ZIP reales y copias alteradas en memoria, 13/13 normal y 13/13 -O (26 casos, 24 negativos, 2 positivos). Mutaciones rechazadas: pin, árbol, referencia, inventario, falsa certificación en manifiesto, biblioteca, Back, plugin, transcript de firma, recibo de suite parcial, error de script y recuento host.

Ambos blobs publicados cotejados con git hash-object de los archivos locales ejecutados. Auditoría local Python normal/-O devuelve JSON idéntico SHA256 5a40f68047d73644bcef277d41f1f2b584f08faa8dd011e6c6d530137a68406f, cryptography 46.0.4. Ejecutar con los ZIP originales: `python3 tools/qa/audit_m06_build_pair.py <apk.zip> <build.zip>` y `python3 tools/qa/test_audit_m06_build_pair.py <apk.zip> <build.zip>`. Los archivos de artefacto permanecen referenciados por ID y hash; no se copian binarios al repositorio ni se crea otra compilación.

Se conserva sin cambios el candidato b28ef6f2 y la ejecución 49432984818 de matriz A04/M08. Próximo paso: consultar jobs individuales de las nueve ejecuciones, autenticar evidencia de runtime y matriz cuando concluya, corregir fallos concretos. No confundir APK M06 certificado estáticamente y en Godot headless con ejecución Android, API35, ARM64/16KiB, candidato A04/M08 ni aprobación comercial.

### 14 diciembre 2026 — Validación limpia de interfaz móvil completada

Run 49422138582, job 152125039393, commit 790f1ecc953169e02b963b23b6c5fbc533574386: SUCCESS confirmado por API y todos los pasos del job. Artefacto original 16830168916, 10.428 bytes, SHA256 3b71162d5be3b0e1913d37c2d28fdb706dc9b6418c87fe9f67d598bd21562eaa, descargado y comprobado localmente: 21 miembros, CRC completo, recibo validation-commit exacto y 35 rutas de transferencia. 14/14 suites Godot reales headless, cada una con exactamente un probe de perfil aislado, 46 líneas PASS de pruebas (excluidos probes), ningún SCRIPT ERROR, Parse Error o Assertion failed. También 8 grupos Java host más recibo de hash y 11/11 pruebas del instalador tanto normal como -O. La evidencia incluye navegación, HUD, menús, inspecciones 2D/3D, transiciones cacheadas, diálogos, autoridad de batalla y compatibilidad sin singleton.

Comparación de blobs Git entre el checkout validado 790f1ecc y el candidato A04 b28ef6f2: 32/35 rutas originales idénticas. Solo difieren Battle3DMapView.gd (c76039ca -> d3b3c799), TarvokaSafeInsets.java (2b3d2dc5 -> ece3655e) y test_safe_insets_java.py (08306847 -> 65072b3c). Los otros 13 scripts de la matriz headless son idénticos; el test no_adapter (1c28ac006f9c6d1e3abaa934257c0bf7881896d8) no está en el candidato de juego, pero se inyecta exactamente por blob desde ad3edf5a en la receta actual. Ejecutor aislado idéntico 50cb585e8f1a9051938846895453613df5352999. Esto reduce incertidumbre sobre transferencia de fuentes, no demuestra que el código combinado A04/M08 tenga el mismo comportamiento.

No repetir esta validación M06 limpia; la matriz específica 49432984818 del candidato consolidado ya está en cola. En el último control quedan ocho runs agregados pendientes (incluidos dos con jobs parciales exitosos). Próxima prioridad: recuperar resultados runtime existentes y la matriz consolidada, no lanzar builds equivalentes ni integrar anticipadamente. Sin APK nueva, sin cambios de main, sin activación comercial.

### 14 diciembre 2026 — Verificación criptográfica independiente v2/v3/v4 de tres APK M06

Main debfdd85556b605f05e8ede92ef83d8e881b6b2f y candidato A04/M08 b28ef6f2c5bf6a989c3ea519c790dd4d074d170d conservados. Ocho runs pendientes sin nuevos jobs completados durante el control, excepto éxitos parciales ya registrados. No se lanzó ninguna ejecución adicional ni exportación.

Se cerró una brecha de evidencia del APK M06: el recibo anterior cotejaba certificado y transcript, pero no verificaba la firma v4. Según la especificación pública https://source.android.com/docs/security/features/apksigning/v4, v4 es una firma externa sobre el árbol hash del APK completo. Se implementó un auditor deliberadamente estrecho, solo para el formato observado (v4 versión 2, RSA PKCS1 SHA256, bloque 4096, sin salt ni datos adicionales, un firmante, árbol completo, sin rotación). Reutiliza el auditor v2/v3 existente con blob exacto f9175863d19c3b8924682382953699a702631bce, desde 1e479791c27fe00d6548e2c10fc1cd5850e5f4ae; se confirmó su hash local y remoto, no se modificó su implementación.

- Commit 95c48d1d4c26d880773e87c54b24fede42eeb40f: tools/qa/audit_m06_idsig.py (459b8a69af01a37e2545c8b4f667e494faafb745), tools/qa/test_audit_m06_idsig.py (99dce2689ffd81749ab35ab7885668e82b932ea1), dependencia v2/v3 exacta. APK de artefacto 16825620655: SHA256 4f02b01c8e87dff433986535fab78f5ab6d89c1cad858c3c697c7100e89ad0ce. Recalculado árbol completo de 299008 bytes, 72+1 bloques, raíz 22f442533c702591c186fbd6246e92b6b3cd2cfffd98bb1b7d9ccbd9fe380a58. Firma RSA v4 válida y mismo certificado que v2/v3, ambos verificados criptográficamente. Digest interno 79f4f95afa223a8593a374dc0d6bb5bcbe7a191de9b7e11f938e2f1d2eec4d3c. Informe normal y -O idéntico SHA256 5491db478d9a685a601cc73751c3a453276989d8a91237de0c940556c7ac8e6a. 13/13 pruebas unittest normales y 13/13 -O; controles de mutación real de APK, tamaño, firma, digest, raíz, clave pública, árbol superior/inferior/relleno, versión, algoritmo, truncamiento y datos sobrantes, más guardas de enlace v2/v3 con resultados simulados. No usar esta prueba como sustituto de apksigner/PackageManager.
- Commit d30aea68cb887a8eef697c2e3fde139662492aef: tools/qa/audit_m06_idsig_set.py (70009ba2ea0d225988401c0f72d6fd022222faeb). Descargados artefactos originales HUD 16809955760 y MENU 16813166205, además de RESIZE 16825620655. Cotejados SHA256 externos, CRC completos, fuente, APK, idsig, referencias y certificado esperado. Nueve firmas criptográficas correctas (tres por APK), tres árboles de 299008 bytes, seis sustituciones cruzadas APK/idsig rechazadas (dos por raíz Merkle, cuatro por firma dependiente del tamaño), referencias de batalla iguales, tres certificados QA distintos sin rotación admitida. Repetición -O idéntica. Informe de conjunto SHA256 4e5ebff1cf0a1e448931f8ef6e429288e2361603e0b1bfd7fad811dc7df64593. No confundir firmas válidas con confianza comercial ni actualización compatible. Estos APK de mismo paquete con certificados distintos no son candidatos de actualización directa entre sí. Las pruebas de instalación deben seguir usando perfiles aislados y estrategia de instalación fresca de QA.

Reproducción: python3 tools/qa/audit_m06_idsig.py <resize.zip>; python3 tools/qa/test_audit_m06_idsig.py <resize.zip>; python3 tools/qa/audit_m06_idsig_set.py <hud.zip> <menu.zip> <resize.zip>. Dependencia cryptography. Los hashes de los cuatro archivos fuente publicados se verificaron contra los ejecutados localmente. Esta evidencia corresponde solo a los APK M06 de laboratorio; no demuestra v1, confianza de cadena, instalación incremental, funcionamiento Android, ARM64/16KiB ni aprobación comercial. No se añadieron APK al repositorio ni se crearon claves. Próximo paso: revisar jobs de los ocho runs pendientes, validar los artefactos de runtime y la matriz A04/M08 ya activada; no repetir la cola.
