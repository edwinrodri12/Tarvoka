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


### Native Godot 4.3 16 KiB backport and signed APK pair — 13 December 2026

The isolated native build 49084100411/job 150985451206 on
365c981151960b33727c1aad43374db2d6f7b064 is SUCCESS. Godot 4.3 source
77dcf97d82cbfe4e4615475fa52ca03da645dbd8, NDK 28.1.13356709,
SCons 4.8.1, three pinned engine source adaptations, 13m14.97s native
build. Both original artifacts independently downloaded and checked
(CRC intact and ZIP SHA-256 equal to CI):
- native 16664693809:
  caa1a42b5d26470c4ed990fe955318beff7b160bd0ba245297243f00b9d950c4
- evidence 16664867938:
  958e4d86037e6dd21de5cdd4c1c8d00dbe4e07b24b06f8a6c3116ca7f7fea2dc

Local independent ELF header/program-header reader matches every field
in the CI alignment receipt, including full p_align congruence and
file bounds. Old archived playable APK has seven PT_LOAD segments at
4096; rebuilt pair has eight at 16384 (four per library).
libgodot_android.so 66,277,936 bytes SHA
87909a92a5f320f6bf612901cc372307f9e5fb723c881065d86e0b5e57c616e8;
libc++_shared.so 9,236,352 bytes SHA
77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754.
Independent readelf: exact same 37 JNI exports and SONAMEs;
Godot DT_NEEDED inventory identical, libc++ adds libm.so only.
This is static evidence, not ABI/runtime certification.

Next experiment on faro/android-16k-apk-pair-staged-20261213
(parent 365c9811): prepare two unsigned APKs from historical playable
artifact 16663979221, APK SHA
61948a7cc3651b7aeb68401a7052e9a579ad4102f083312bf79d3ab707c79929.
Both have stored native libraries (unlike historical compressed
libraries) and are repacked in the same manner. Control preserves
all original payload; backport changes exactly both pinned native
libraries. Independently verified 1311 unchanged non-signature,
non-native entries (including DEX, manifest and assets), no additions
or removals in payload. Local unsigned pair SHA-256:
control a9cce9e0f1754da086c03574c781e8d156a609f7a6c9e8008fbcd51ddfa8ed67;
backport 201daeaff8806478dafa0a1f59e3f2790a9434108365e220ad6aa59a7ab639f8.
These are local unsigned outputs, not the future CI signed hashes.

Code 6daa834fe5c1b903a21117c7a77facb5534fb46f,
tests 33c9d350a73a1337bfb07b2b4d375d2a82be05a1;
local git hash-object matches published blobs
8f0947f54e8f9d0694aaaf0262e255f763484b34 and
197ae3810c63e7feec85efc3dcd29b9b4720d2ee.
6/6 new unittest methods PASS in Python and -O, rejecting changed
DEX/assets/manifest, wrong control/native, extra or missing libraries,
compression, duplicate paths and changed inventory. 18 previous
release and engine comparator tests re-executed in both modes,
24/24 in each. The actual unsigned APK replay passed separately.

Workflow 78310e3dc28de9d4704c890f19acbe57076e089c
(blob 1fde8e129d0db202fff0c01f0ce65fc74512c4cb) uses Android SDK
build-tools 35.0.0 zipalign -P 16, same disposable signing key and
apksigner for both variants; demands exact payload after signing,
same verified v2 certificate, 16 KiB stored offsets in both, expected
ELF FAIL for control and PASS for backport. Run 49087671028 queued.
No local SDK zipalign/apksigner execution or signed APK claim.
The APKs retain the original production package name and debug/API34
manifest to preserve the experiment. They are NOT for distribution or
installation over a player's existing game. No production signing
credentials accessed. Use only a clean disposable ARM64 test device
or emulator for subsequent runtime experiments, never a personal
profile or an existing installed game; confirm page size and disable
compatibility fallback before claiming native 16 KiB runtime.

At this checkpoint main remains 152393b8; #1748 integration CI,
Godot 4.6.3 real-save migration 49087244657 and EGL 49085897370 queued.
Post-merge rules 49084188294 still in progress. Next: review signed
pair receipts, compare both APKs on 4 KiB runtime first and backport
on a true 16 KiB runtime; no production engine switch, API36 Gradle
upgrade or commercial AAB until the relevant gates. Avoid duplicate
builds of the same pinned native inputs.


### Matched native linkage — 13 December 2026

The post-merge main rules run 49084188294/job 150985735514 is SUCCESS.
Main remains 152393b8. Signed APK pair 49087671028, Godot 4.6.3 save
migration 49087244657, EGL 49085897370 and integration #1748 still queued.

New static audit `tools/qa/audit_android_native_linkage.py` at
03a5b7149048a1ffe2ae8dd181dc022d1ab62506 and tests
76e54a456ed6a0d2d85ebf88f4b86e4757548709. Local git hash-object matches
remote blobs d04988ffa1fe499d8660ed3a028b74c7231ca638 and
86f9d4b9fc8783696e1592b534bdd082c7916238. Real pinned APK/native pair
replayed using GNU readelf; regular and -O outputs byte-identical
(SHA256 f8a82259ff695f8f7be9d125bc47ab33b2f6e634f3cabb69975fff88a4ff945a).
595 vs 570 distinct strong imports, 456 vs 447 external imports;
139 vs 123 Godot imports provided by matched libc++.
All 18 additional strong Godot imports are provided by candidate libc++.
No unresolved strong unversioned C++ imports; 13 weak imports unchanged.
Exactly six new external symbols (fdopendir, fputwc, getwc, openat,
ungetwc, unlinkat, all @LIBC); 15 external symbols removed.
This only checks names, versions and visibility, not ABI semantics,
relocations, dynamic loading or Android runtime compatibility.

Six new local unittest methods plus all 24 previous methods passed
under both ordinary Python and -O (30/30 each). Stub checks in unit
tests use mock fixtures; no local NDK API21 stub is installed.
New separate workflow .github/workflows/android-16k-native-linkage.yml,
commit 4760f2cfd064f75665436bcac9f2971e1dda059a, blob
09932a060695e3e27b0878786bb0e2d54f136ef2, run 49088186007 queued.
It retrieves the two historical inputs without rebuilding, installs
the pinned NDK r28b if absent and checks the six versioned imports
against the ARM64 API 21 libc.so stub, preserving the stub SHA and
symbol table. Even success does not certify minimum SDK runtime.
Next inspect signed pair, stub report and ongoing integration/migration/
EGL gates; do not install over an existing player profile. No production
code or signing credentials changed.


### Static native loader invariants — 13 December 2026

The exact pinned native artifact 16664693809 and original APK artifact
16663979221 were re-extracted locally; ZIP CRC and SHA-256 agree with
the prior CI receipts. Independent readelf recheck: old/new strong
imports 595/570, external 456/447, Godot imports resolved by libc++
139/123. All 18 newly introduced Godot imports are resolved by the
matched libc++; six added external @LIBC imports, 15 removed.

New stdlib-only auditor `tools/qa/audit_android_native_loader.py`,
commit 9c70e121a545585ec0ce3a5c8feebcda9d43bfa7, blob
4469b74dab6ed14f2d01007d4a5378a82c5bcc91; six synthetic unit tests in
`tools/qa/test_audit_android_native_loader.py`, commit
270c2fe56c069e6490ad26a6cdb2ed4c136470f6, blob
58eb58c3815e72efc02c5add0ee8e45edbfbd769. Both local Git blob IDs
were verified against GitHub. Reproduce after extracting the two
pinned candidate libraries into an otherwise empty directory:

```sh
PYTHONPATH=tools/qa python -m unittest -v test_audit_android_native_loader
PYTHONPATH=tools/qa python -O -m unittest -v test_audit_android_native_loader
python tools/qa/audit_android_native_loader.py native > loader.json
python -O tools/qa/audit_android_native_loader.py native | cmp - loader.json
```

All six tests PASS in both modes. Exact real binary replay PASS;
identical stdout SHA256 in both modes:
344986a4f67f1461f8c9f7703e91a9f251a47674204c270877430c92790eb2eb.
Real ELF metadata: Godot 1036 dynsym entries including null, 155314
RELA + 669 PLT = 155983 relocations; libc++ 2502 dynsym entries including
null, 3788 RELA + 479 PLT = 4267 relocations; total 160250.
All targets distinct, 8-byte aligned and within writable PT_LOAD ranges.
Both libraries have four nonoverlapping 16 KiB load mappings, no W+X
loads, nonexecutable GNU_STACK, immediate binding, separate RELRO load,
bounded symbol/table ranges and standard RELA relocation types.
The original libraries both fail the new alignment check. Six additional
negative probes on in-memory copies of the genuine candidate binaries
(three each: executable-page target, unknown relocation type, API note
drift) were rejected. No input artifact was changed.

The Android identification notes in both libraries declare API 21.
Godot note r28b/13356709; libc++ note r27-beta1/11883388 (the native
workflow copied the distributed NDK r28b sysroot libc++, not a fresh
libc++ compile). Record this distinction; the note is metadata, not
proof of full API 21 support or compiler provenance. The auditor
intentionally checks a narrow pinned layout, not every valid ELF
layout, runtime address resolution, arbitrary dynamic tags, or security.

Rechecked the original 4.6.3 reference artifact 16664471734 locally:
its exact SHA, seven state comparisons, 248 integer-to-decimal
changes and all 22 unchanged normalized tap coordinates agree with
the previous checkpoint. The three actual 4.3 saved slots in artifact
16662070648 match the migration trial pins. This is not a cross-engine
runtime migration PASS.

All nine pending jobs still queued at this checkpoint. Do not
rebuild or modify their triggering paths merely to obtain more
activity. No new CI launched in this block; no SDK, adb or Godot
binary available locally. Next inspect 49087671028 (signed pair),
49088186007 (API21 stub), 49087244657 (migration), 49085897370 (EGL)
and the five #1748 jobs; only then reconcile applicable changes.
Main was not modified. No install, release signature or Play approval.


### Signed ARM64 APK pair — static PASS, 13 December 2026

Run 49087671028/job 150996830251 SUCCESS at
78310e3dc28de9d4704c890f19acbe57076e089c. Independently downloaded:
- evidence artifact 16665328005, 12 entries, ZIP SHA256
  0ca26fb1663c82216f3e1ccc4aa7f0e79716fa8f486de534b01e3a018a0e17b5;
- signed artifact 16666215999, four entries (two APKs and two idsig
  sidecars), ZIP SHA256
  dee4a130a3d75eeca2ae3db1d804e97aa8ab535397e8125e23cab9f40fbe3f9d.
Both match Actions metadata and CRC. Both actual APKs have 1316
entries, CRC intact. Control 82,192,551 bytes, SHA
8cbde005cdc473d277ee6985665d1e9e9958821485fb23f289f94232782a0b54;
backport 85,268,647 bytes, SHA
f2e2e8b9c4a7ccc8c9599111654a45f010bd2a0edf4e19a3f8c377691407481d.
Control payload identical to original archived APK; only the two
pinned native libraries differ in backport; 1311 unchanged
non-native non-signature entries.

Independent local ZIP/ELF read: stored libc++ data offset 2097152
in both, Godot offsets 9043968/control and 11337728/backport.
All four offsets divisible by 16384. Control seven PT_LOADs at
4096, expected FAIL. Backport eight PT_LOADs at 16384, PASS,
full alignment congruence, native bytes match the original pins.
SDK zipalign/apksigner CI checks passed. Independently re-executed
existing tools/qa/audit_qa_apk_signatures.py (local Git blob matches
f9175863d19c3b8924682382953699a702631bce), verified RSA-2048 v2/v3
signatures and actual chunked content digests for both APKs; same
certificate SHA256 7d242e0fed8f5f171ba0b248f400ad3b5ca1ffa0bb71ecca436504da15fb4987.
Control content digest 1c5c87512467548b3a9db2b1b59d5d4b37d2727fac703a548ff0c413a9f16fb3;
backport 95ee5114818b517dfe679fc8c857b14f081af543d73c84c9e04203a678de7695.
Two one-byte mutations (in-memory copies) rejected by content digest.
Independent signature JSON SHA256
708fe57b33e38f4eae86d51c77652b8c26066ad676ae19f8bb3f5ccfd396fefc.
JAR PKCS7 certificate in both also matches; this is not an independent
v1 or v4 verification. idsig files not certified by this audit.
No release signing, personal device, physical ARM64 or runtime claim.

Android documentation https://developer.android.com/guide/practices/page-sizes
confirms actual PAGE_SIZE=16384 and the separate compatibility-mode
controls. A true runtime gate must record page size and reject fallback
rather than merely observe launch. GitHub-hosted ARM nested virtualization
is not officially supported (GitHub hosted runner docs); local adb/KVM
are absent. Keep these exact ARM64 APKs for a disposable genuine ARM64
device/emulator only; they use the production package identifier and
must never replace a player's installation. Consider x86_64 16 KiB
emulation as additional, not equivalent ARM64, evidence.


### ARM64 API 21 additional import evidence — 13 December 2026

Run 49088186007/job 150998447836 SUCCESS, exact checkout
4760f2cfd064f75665436bcac9f2971e1dda059a. Artifact 16665343746
independently downloaded; seven entries, CRC intact, ZIP SHA256
fa1d6449e271206b2c93be99bf9e00c2158e7b0b3d62cd67877b0fd82674c3ce.
The actual NDK metadata identifies r28b/28.1.13356709. The archived
API21 AArch64 libc.so stub report pins
ceb92fbf3e0ccd987ef6e811957a9ebc55a03b9e520856e5b4aeeb77e837c17e;
its readelf output independently confirms all six exported
@@LIBC functions: fdopendir, fputwc, getwc, openat, ungetwc, unlinkat.
Twelve host unittest methods passed in that CI job. Native linkage
receipt PASS, same 595/570 strong import counts as prior local replay.
The artifact contains the header and symbol table, not the stub
binary itself; independent verification here covers those archived
records rather than rerunning readelf on the NDK stub. No complete
minimum-SDK/runtime claim.


### Isolated Godot 4.3 API36 debug AAB trial — 13 December 2026

New branch from ARM64 checkpoint 18a48c0eda4ef4be2b0f6bb8c18bfaf6f6e71b9a.
No changes to production engine or main. The proven experimental ARM64
debug pair is reused, not recompiled. Release AAR and other ABIs remain
untouched; this is not a release-capable template.

Official engine 77dcf97d Java Gradle source uses AGP 8.2.0, Gradle 8.2,
SDK34 and NDK23. Trial changes config.gradle to AGP 8.10.1, compile/
target SDK36, build-tools35.0.0, Kotlin 2.2.21, NDK28.1.13356709,
wrapper Gradle8.11.1 with distribution SHA256
f397b287023acdba1e9f6fc5ea72d22dd63669d59ed4a289a29b1a76eee151c6.
JDK17 and default minSdk21 remain unchanged in template. A disposable
AAB preset explicitly selects minSdk23 for direct-map native packaging,
target36, ARM64 only, .bundleqa package and debug signature; this does
not change production minimum SDK policy. Toolchain selection:
https://developer.android.com/build/releases/agp-8-10-0-release-notes
https://kotlinlang.org/docs/gradle-configure-project.html
https://gradle.org/release-checksums/

The new tools/qa/prepare_godot43_api36_template.py commit
60c17e18c173abd28dbe5a20cebd4fa2269fbbdd (blob
d81b91c7d9d09a534efd84e95e912b6307b1970c) validates six exact
official source blobs, external template SHA, pinned candidate ELF
loader and JNI/SONAME/dependencies, and rewrites only config.gradle,
gradle wrapper properties and the ARM64 pair inside the debug AAR.
All other payloads compared by SHA256 before/after. The output is
published atomically to a fresh path; no release credentials.
Five local unit tests commit 1513d8a4c7d774a30f2f1a7659ed82591941c328
(blob da10a70e473d324561cd793b57d371ea82fcf967) PASS ordinary and -O
Python. Both Git blobs match exact locally tested files.
All six replacement anchors checked against real upstream config,
wrapper source checked independently. Real native replay on a synthetic
AAR/template (not official ZIP) preserved 37 JNI exports, exact candidate
library hashes and untouched fixture release/other ABI data; prepared
fixture SHA 06922cd3d5b3ca0c96c7975185451c6d3fb437575d95ca3a815897350340b05d.
Only source pins substituted for synthetic fixture; actual native checks
ran. Local SDK, Gradle, Godot and official template archive absent.

New actual debug bundle CI workflow
.github/workflows/android-godot43-api36-aab-trial.yml commit
ca1f22b09bce7613313b2b5163907b0b601eb0ab, blob
789fb22617ca640bce9f0300d7005334bf90e2aa, run 49092293532 queued.
It retrieves official 4.3 release SHA512-SUMS.txt and verifies editor
and TPZ before deriving inner source ZIP SHA; no preexisting
independent local TPZ pin. Native artifact 16664693809 via
49084100411, pinned bundletool 1.18.3. Builds one disposable debug AAB,
checks package/SDK/debug flags, installTime delivery, AAB alignment
configuration, exact native bytes, then attempts universal APK with
independent temporary signer, apksigner, zipalign and asset byte parity.
The exported Java/Gradle compatibility, official template source pins,
SDK availability, AAB and universal export, and install-time manifest
layout are not yet tested on CI. Treat first failure as diagnostic,
do not weaken gates or claim commercial readiness. No real release
AAB or API36 runtime. All ten previously pending jobs preserved.
Next inspect 49092293532 and prior x86, EGL, 4.6.3 and combined A08
runs; retrieve actual receipts and resolve first proven blocker.


### First actual API36 debug AAB produced unsigned — 13 December 2026

Run 49092293532/job 151011330812 FAIL after Godot export, not an
observed Gradle compilation failure. Independent artifact 16672541252
SHA e550586f3fe906d3d5bfce1831b6885c8700b687c8ae152ef161b736f248abc0,
16 entries, CRC intact. Official release archive SHA512 checks,
exact 4.3 editor, six source pins, template/native preparation,
SDK install, atlas and import all completed. Export log ends normally
and aab.sha256 proves an output existed:
59a79f6b2ef2719c6aa33b39b81d0c34f024b063b7f7d5e478f94c5542b152ba.
However aab-jarsigner.txt explicitly reads "no manifest." and
"jar is unsigned." The actual unsigned AAB was not uploaded on the
failed job, so cannot independently inspect it or assert API36,
native alignment or assets of its final bundle. Production patch empty.

Reused exact independent JAR verifier from commercial branch
(commit 48d205869a44e314da2b0bc01cd3d698f8759b1c, original blob
2a6d23496989d6867f1a36f63c48572bc7edd7d7). Workflow fix
7b98a41352beb86c1b23b583777a65a94cf808c6 (blob
953833d4d471d7d0d048f5182d09bfba6e97a36b) signs explicitly with
existing disposable key only when jarsigner reports unsigned, records
pre/post hashes and requires actual independently pinned certificate
and verified signed entries. Now independently pins the previously
observed official inner android_source.zip SHA
492ed16bfca85c03125be370e29670e07b457085fce6e06e9bbbca5edb0b556a.
Local disposable synthetic archive signing command verified:
unsigned recognized, jarsigner signs and verifies, original three
payloads byte-identical. Not the actual lost CI AAB. New run
49129607831 queued. All original subsequent bundletool, manifest,
asset, native, universal alignment gates retained. No commercial key
or production edits. Next inspect real AAB/universal receipts.


### Signed real API36 AAB reached native-byte gate — 13 December 2026

Retry 49129607831/job 151129364387 FAIL after signature and
bundletool validation, at native byte check for libgodot_android.so.
Actual evidence archive 16682608352 SHA
a806426903b15696ab9b06a6e36906fbf82ed24aec91230381a69cfe6da9c6fd,
23 entries CRC intact. Real AAB SHA
8633114c116e3a80b9f00d37c161bb251083650a1ea49b99f6a694f47fc7cc0e,
independent Java signature receipt in CI PASS 1345 signed entries,
certificate 89718cc7973f1a062aa9f70b92c0ac7155b83e264a83e6d41dde52b82a3877dd,
DER hash independently checked. Actual dumped manifest confirms
.bundleqa debug, compile/target36 min23 extractNativeLibs=false;
installTime asset-pack, fusing true, unconditional install-time,
manifest SHA b808877c6b88e40a2d81874cd950244e79d5d43eb097b1d870284d29d4bcba90.
BundleConfig requests PAGE_ALIGNMENT_16K and uncompressed native
libraries. Native preparation receipt still pins both expected libs,
but final AAB hash differs for libgodot_android.so. Failed bundle
was not retained in this run, so the precise byte change is unknown.
No universal APK generated; no actual native or asset certification.
Readelf on the actual pinned pair shows libc++ has debug sections
and symtab, Godot has no debug sections or symtab but has .comment
and section headers. Gradle stripping is a hypothesis, not a proven
cause. Exact upstream config.gradle blob eb9ad9de059e25b625cf4ffc8bf04fe19b9557a9
defines shouldNotStrip as isAndroidStudio or project.hasProperty("doNotStrip");
upstream build.gradle conditional uses doNotStrip '**/*.so'.
Workflow fix 698b00ff1b9df56fef9d58113c8d0273cc97eb2a (blob
afc768c20c9f37322cf21a44fcc65e36e3166af6) sets
ORG_GRADLE_PROJECT_doNotStrip=true in the disposable Gradle environment,
logs actual native SHA/length on mismatch, retains failed experimental
AAB as diagnostic only (not for distribution). Original byte gate,
signature, bundletool and universal asset/16 KiB gates remain strict.
New run 49131203942 queued. No production key or engine change.


### Actual experimental API36 AAB and universal APK pass static delivery gates — 13 December 2026

Run 49131203942/job 151134487968 SUCCESS on 698b00ff1b9df56fef9d58113c8d0273cc97eb2a. Downloaded evidence 16684782599 SHA 018167b5fb7c5c7b92654ad34c5831b7ec4d56f5b3c33fbcca62e0eb11141692 (31 entries) and actual bundle artifact 16684444490 SHA d6c17f5a635af3192bb78e73af040d5c0a1007ca8254552a1e8bfd9f6822281a (3 entries). Both external SHA and CRC independently verified. Actual AAB 33,117,064 bytes SHA 55b4babb0b5d9dbd09f3cf625e141e78803e007eb7f74d755db895214f3089c3, 1348 unique entries; universal APK 85,431,135 bytes SHA bf88f5399a1ceee8ee7eaa0e5d09a4a9acae4ae7839ea65ad18e82569b09351f, 1344 unique entries. Nested ZIP CRC passes; independently compared all 1238 installTime asset bytes and both ARM64 library digests across actual AAB and APK, exact equality. libc++ SHA 77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754, Godot SHA 87909a92a5f320f6bf612901cc372307f9e5fb723c881065d86e0b5e57c616e8. CI receipts show independently verified 1345 signed AAB entries, bundletool validate, PAGE_ALIGNMENT_16K, universal APK v1/v2/v3, two 16KiB-aligned ELF libraries (eight PT_LOAD segments), zipalign -c -P 16, clean resource boundary. Production-source-changes.patch empty. Verification locally here covered SHA/CRC/assets/library bytes and read CI signature/alignment receipts, not fresh SDK cryptography. This is a disposable .bundleqa debug artifact, NOT commercial release, store upload or physical ARM64 certification. Keep Godot production unchanged. Next inspect actual ARM64 runtime when hardware is available and x86_64 page-size matrix separately, then commercial signing/target/version gates on final production sources. No keys retained or distributed.


### Real device-selected ARM64 split delivery PASS — 13 December 2026 EST

Added standalone experimental split auditor cc8f825c (blob 10644dc1a8eeca84abdb9bb674921715e82507ea), seven local regression tests 3411856d (blob f21559c1f21d6db401a2acfd39743579e197e740), both published blobs equal exact local git hash-object. All seven tests passed normal Python and -O. Local actual universal APK ELF check verified 8 PT_LOAD segments, stored offsets8404992/17645568. New workflow f1f2fbdb (blob c46d2031d0daac48f0b6e83940f2a1a2049c9381) reuses immutable debug AAB55b4babb..., no game rebuild, independently verifies AAB signature and pinned bundletool, generates actual device-targeted split set and verifies all SDK signatures and zipalign.

Run49211058076/job151390621683 SUCCESS. Local external ZIP SHA and CRC verified for 16716668132 (7 entries, a00436ad710030f0722fe0e4b3092406ace518123775fe610fb2f239ccc4a023) and 16716498983 (28 entries, 1afacc27d88b37d606f909397c5547db7750eefa86b90fdcd61e5947ea7eefed). Actual APKS SHA1b836254c08c7d3e82aaf83a95e6cdd84745718b15a4f5c1e143a200a8eebd34. Six selected APKs: base master, ARM64 config, en/es locale configs, xxhdpi config, installTime master. Exact local replay of new auditor on original AAB, actual generated set, selected APKs and CI manifests matches archived PASS JSON byte values. 1238 assets preserve exact bytes and module ownership, inventory6ae4dd1064a90057c6c45f2e21debbf1939470ce858c04ccdfcc5bebf357eebb. Both actual ARM64 library hashes identical to original; ZIP offsets16384/9256960 and all eight ELF load segments aligned. SDK receipts for all six show v2 signature and independent QA cert86733b777c475fc0273ab8ab3fe90a2746caa46d5cfa11b8bb8127aa3dba976e; local checked receipts and certificate digest, not separate SDK cryptography rerun. Static device-spec API36, ARM64, 420dpi, en/es. No install or physical device, no Play delivery, no release signing, no production promotion. Next use trusted physical ARM64 16KiB runtime or isolated ARM64 emulation where available; preserve the actual split receipts and commercial gate separately.


### Independent v2/v3 RSA and APK Verity replay of all six selected ARM64 splits

Existing narrow RSA-only verifier correctly refused the real split APK layout (two algorithm records rather than one); did not loosen its production/QA policy. Added dedicated audit_qa_apk_verity.py commit5221419f (blob2a0538b92f5c1491b67a7fcc24247d2660f922ae). Independent implementation of two known algorithm IDs0x0103 and0x0421, verify signatures and both signed digests for each scheme, strict alignment and certificate/key checks. Reference AOSP ApkSigningBlockUtils at https://android.googlesource.com/platform/tools/apksig/+/8535cb35b310827c4f713cff3b42bef70c3022c7/src/main/java/com/android/apksig/internal/apk/ApkSigningBlockUtils.java (computeApkVerityDigest: zero 8-byte salt, Merkle root and source length), SignatureAlgorithm.java official apksig. No copied external code. Three synthetic regression methods commit492c84d8 (blob97258027dc632ccc4d8f878582c38993f27bf2dd) PASS in normal and optimized Python, including valid RSA signatures over wrong verity digest (rejected separately from chunked digest), tampered verity signature, algorithm inventory and single/multilevel tree. Local git hash-object equals both exact published blobs; dependency audit_qa_apk_signatures.py local blobf9175863d19c3b8924682382953699a702631bce matches existing repository.

Actual six APKs from immutable artifact16716668132 locally independently verify both schemes and both algorithms: 24 RSA signatures, chunked and verity content digest recomputed from actual bytes, same expected QA certificate86733b777c475fc0273ab8ab3fe90a2746caa46d5cfa11b8bb8127aa3dba976e. Actual verity roots: base-arm64_v8a 9f397c97a17d2122d477fef9dfbdb1c9ec0ae5848fb573b82a88837783555b2c; base-en 8b2f8a8ae7a91f76bae40fdd840b7a3d503424320784fdba77b6bc90b58997ad; base-es db9748b2c84919fc916adaa534b2cd4c0c0681fe03ceee17435c35b5ff10752c; base-master aed8476646693cf3c59ccac86b73109904f57713a91b4182e81e73b9e18f80db; base-xxhdpi 68a47b3a6acd0e3267f26846e26513dc4ed4bda4940919cd89ff611baff332df; installTime-master 2a4b6b93cef9ba778d225221d4cc7dc3c7856c10c0a90d25fd28ad4bf65ae276. All six modified copies (byte100 flipped) rejected on content digest mismatch. No APK rebuilt or modified in repository; mutation in local RAM only. New offline replay workflow8fe2fc71 (blobcf5a4cba3ca9413a976bb5fdeb5051f68b490033) run49212348020 validates both original archive digests, exact selected APK pins, both crypto schemes and six negative mutations, archives receipt. Actual CI pending at write. Narrow verifier not general Android/Play signing, no v1/rotation/install/device approval. Production untouched.


Offline exact replay run49212348020/job151394732600 SUCCESS. Downloaded actual artifact16717800978 SHA256a4f354e5ddacda17790e54ca25201c91b15b4bc0761a5775ddee07e09b337965, one unique ZIP entry CRC OK. Independently re-ran audit_apk_verity on each of the six original APKs and canonical JSON matched every returned receipt field exactly (both signatures, both digests, certificate, size); six mutation flags true. CI and independent local checks corroborate narrow crypto validity of all six selected debug splits. No remaining blocker in this specific static verification; physical ARM64 16KiB install/runtime and actual release signing still separate.


### Prepare non-debuggable API36 ARM64 release QA AAB; native input gate

Existing verified debug AAB, universal and six split APK proofs remain immutable. New release-specific native compile on separate branch faro/android-16k-native-backport-staged-20261213 commitf00e16a8 (workflow blob8a33676a7b6d587b606d1b57c72c9ed7c64dc681) run49213770156/job151399327061 in actual SCons build at last check. Pinned Godot4.3 source77dcf97d82cbfe4e4615475fa52ca03da645dbd8, exact prior 3-file NDK r28b adaptation, template_release arch=arm64 production=yes debug_symbols=no generate_apk=no -j2. Verified upstream SCsub blob8c88b419b331b9c318133f794230f847c00cf79c explicitly selects release directory; expected libc++ pin unchanged, Godot library must differ from prior debug. No compiled release output yet. No production source or credentials touched.

New tools/qa/prepare_godot43_api36_release_template.py 09a0243c (blobaf5001b6bf748090678e7bceb087a7a0f1604130), six regression methods4108ce1b (blob081f97e1ba3d8c0fd49c98c3d486f52072788424). Strict official source ZIP pin, independent actual release Godot digest (reject debug or libc++), actual native loader inspection, exact SONAME/JNI/dependencies compared against official release AAR, modify only two ARM64 native entries, preserve Java, other ABI and debug AAR bytes; existing source_updates/copy_zip reused. Host workflow8bab7275 run49213954223 SUCCESS, 17/17 methods in normal and optimized Python (six new release, prior debug and loader suites). Fixtures use mocked ELF for archive logic, no actual release native or AAR yet.

Prepared gated .github/workflows/android-godot43-api36-release-aab-trial.yml commit70f3f9cf (blob28c57b8bb15a4d0fca83802ca22e2d2eab18f51d). Exact game checkoutbbb9f3f1e2249ecdd347947f918170fbe6601302 in separate game dir, export preset blob b4532d9bfaf718ff1185f06bd6bc170ade6da22a verified equal to existing debug experiment. Exact official Godot exporter/header confirms GODOT_ANDROID_KEYSTORE_RELEASE_PATH/USER/PASSWORD (export_plugin.h blob97bbd0c7bcc5951e63763c659a9657b16b09acc2). Disposable distinct .releaseqa package, --export-release, transient QA signer only, AAB and universal manifest nondebug/testOnly gates, API36/min23, installTime module, actual native bytes, 16KiB ELF+ZIP, signature and resource boundary checks. No secrets and no production signing. Host workflow update f85ae014 (blobe331fc072b87f448780bd7bb71c195da44683cc6), run49214251795/job151400866995 SUCCESS: 17/17 twice plus YAML, all six shell blocks bash -n, all six embedded Python blocks compile. Static syntax validation, not an executed release AAB.

The new release workflow is deliberately inactive until tools/qa/godot43_release_native_pin.json is added after successful native run and actual artifact download/independent verification. Exact schema native_artifact_id, native_archive_sha256, evidence_artifact_id, evidence_archive_sha256, godot_sha256. Workflow verifies these against exact run49213770156, exact source f00e16a8, artifact metadata, external ZIP SHA/CRC, native command and actual alignment receipt/library bytes. Next fetch release native artifacts only when successful, independently verify both ELF and loader contracts before creating pin. If loader rejects real release layout, diagnose evidence rather than weaken gate. Then inspect actual release AAB/universal and preserve outputs. Main and tested Android PR untouched. No physical ARM64 or commercial key/certification.


### Actual native release inputs verified; isolated release AAB activated

New focused manifest/DEX delivery auditor 1cd30c9f (blob988c2d78bbbfe26ec5a638f4cc6066fe6af28622) and tests f0e47bed (blob64a47c652cc3311b444d5e5a4ca6cbcce9095bd8), both exact local Git hash-object match. Six tests PASS normal and optimized Python locally and in actual host run49214938500/job151403079073, including immutable debug AAB16684444490, evidence16684782599 and selected splits16716668132. All three actual DEX entries 6,127,676 bytes identical between AAB, universal and base-master; other five APKs no DEX. Internal DEX Adler32/SHA1, exact byte parity and contiguous inventory; rehashed changed DEX rejected. Static exact release package/version/API/debug/test/backup/native mapping/launcher and installTime delivery policy tested on fixtures; actual debug manifest accepted only in debug mode. Gated release workflow87844375 now invokes new auditor on actual bundletool and apkanalyzer manifests and APK. Existing asset/native/signature gates retained. Host workflowc06fdaa9 all prior tests and 6 new methods twice PASS. No actual release bundle claim at this point.

New release native provenance verifier51a84a6d (blob62094c36134430e9ca047a96eacee0f460a09a27), tests d25df42f (blob3c835b2e9c2a0c69315870ca0a4c583a9a68c43b). Both exact local Git blob IDs match. Six new methods pass in normal and optimized Python locally, including authentic prior debug native artifact16664693809 and evidence16664867938, actual 8 PT_LOAD entries match prior receipt. Reject incorrect run/repository/attempt, expired/ambiguous artifact, wrong build mode or source patch/NDK, debug pin and mutated ELF receipt. Workflow b63f7b97 invokes tested verifier before release AAR preparation; aaf3ae7b triggers host regression run49215402616, still queued at check. No release metadata forged or inferred from fixture.

Actual release native run49213770156/job151399327061 SUCCESS, exact f00e16a8 source, push attempt1; authenticated metadata verified. Downloaded actual native archive16718311941 SHA0dc5ef2ab44a3380a4e0a48e636df27f61b99d0a7abcdb575bfcdc1e042326be (23,296,539 compressed bytes, 2 entries) and evidence16718371793 SHA46f205d2fe2afec90df91777031c596aee684828a45eb8ed84efccd1b573180c (24,304 compressed bytes). Both CRC and unique inventory pass. Local exact published verifier derives native pin, validates engine commit, actual SCons release command, exact prior source patch SHA257b2e875c4905338d8f48668285ef34a07ad4751bb1d48b93f347aedadd20fd and before/after equality, NDK and receipts. Actual libgodot_android.so SHA c2c8243baf79e1e247c004108f90372317c5e392b9d1414814b58524b3c904d0, 61,661,584 bytes vs debug66,277,936; libc++_shared.so unchanged 77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754, 9,236,352 bytes. All eight PT_LOAD alignments16384, rows equal real receipt. Independently reran actual loader inspect (exact source blob4469b74dab6ed14f2d01007d4a5378a82c5bcc91) in normal and optimized Python on both: 135,772 Godot and4,267 libc++ relocations, 140,039 total, all pass. Godot note API21/r28b/13356709; libc++ note API21/r27-beta1/11883388 as prior identical NDK-distributed library. Static checks only, not runtime.

Published exact verified pin tools/qa/godot43_release_native_pin.json commit6a32390f (blob86d2ea82d16f9e7c6ff35d2bc465a582cb16bee9). Triggers release AAB trial49215651219 queued at first check; game candidate bbb9f3f1, nonproduction .releaseqa, ephemeral signing only. Next inspect actual release-template JNI/dependency comparison, AAB/universal export and all new gates; download actual artifacts if successful; diagnose real layout if any fail without weakening. Main8c29590e unchanged; shared Studio49205035194 advanced to A02 direct links, still running. No physical ARM64 or Google Play certification.


### Actual release AAB, exact baseline-profile delivery correction and no-rebuild recovery

Prior host49215402616/job151404573450 SUCCESS: 29/29 unique methods twice (17 preparation/loader, 6 DEX, 6 native provenance), plus release workflow syntax. New explicit release split policy7e3f4f33, tests9ea9e36f, gated release selected workflow8793013c and hostc82cdad6; 49216188798/job151407083682 SUCCESS, 12 split methods twice, immutable real debug receipt exactly unchanged. Source candidate bbb9f3f1 and synthetic lifecycle merge9a6e76a4 authenticated Git trees BOTH e517e5cf3d589ba395e19d71a59165d7aa707018. Resource topology auditor7e12297b (blob991796529c51b4eb0f53be73a77c06597424cc56), tests032c9465 (blob168e565360e3d724dcfa7eda39271ee181b9eede), exact local Git hashes matched. Five tests PASS normal/-O, including actual lifecycle APK archive16715240036 and deliberately synthetic AAB repack (not claimed real). Requires exact asset names and resolved .remap/.import links, excludes only _cl_ from resource topology, reports compiled-byte differences rather than asserting semantic equivalence. Gated release selected workflow933e9506 adds actual inventory and tree checks.

Original release AAB run49215651219/job151405347701 completed FAILURE in final universal asset equality. Actual AAB and evidence preserved:16719345629 ZIP SHA b41f632213fd801ea54fe022dddbfe025a5f0b92f52d6df1c6baefdaadecdc70 (1 entry),16719310804 ZIP SHA04222f1bc076c9eecd1cd15b75e1d70af839d63057f86187b05a61a2efc62d42 (38 entries), independently downloaded, SHA/CRC/unique verified. Actual AAB 32,081,057 bytes SHA112b9222cbd11dc81450ab5d7e133677e91652fd0b8a8fa03fe63cda2a4a5542; AAB signer3bef31cd29901ee3b547ceb82e76470a097407fbc5a16c132ec4f984fe5af741, 1414 signed entries CI strict JarFile, local jarsigner verified and keytool confirmed cert, self-signed QA only. AAB and original universal nondebug API36/min23, exact .releaseqa, launcher, installTime and native direct map PASS; 2 DEX 5,200,840 bytes same; native pin/ELF/ZIP and boundary PASS. Actual AAB resource graph independently PASS 1301 names, 648 resolved links, graph SHA77fe73450eacb902b2a7c723369be7645df5873b909fe433b105e362d120db41, 759 equal hashes/542 changed vs prior debug APK same source tree; compiled byte differences not semantic proof. AAB total asset entries1302 including _cl_. Original universal boundary1304 led to baseline profile hypothesis; original universal was not retained. Do not relabel original failed run or claim original APK bytes verified locally.

Diagnostic c3306c8f (blob81cef1710da6bbfa2a0d393891e3678a27a3e636), run49216719175/job151408746852 SUCCESS as DIAGNOSTIC only, no rebuild. Original exact AAB signature reverified. Actual diagnostic archives16719590168 SHA32f9e4f737ffe933b3292382d290c898e8ce2ded3e2ba4976fb296ebc2563d3b (2 files) and16718059924 SHAa6e7f5a0f164fb0a53ce52bf6a0cbf103b1fe12ca8791add41a6d3e39c066b52 (5 files) independently SHA/CRC/unique verified; actual regenerated universal APK80,735,229 bytes SHA6461e7f5b3de02924c25cd24a550e1c2ed0bce46a1d6532f3d1b3c30a2a19e5e exact inside nested APKS. Actual 1302/1304 asset comparison zero missing, zero changed, only 2 extra assets/dexopt/baseline.prof (1179 bytes, SHA23364d3fc6058d1efc47ed5d0c7beb8ef6888b934ed9bf08db7ad9ebe5603e25) and baseline.profm (142 bytes SHA0f7516aa17335446c4e7a6898664c4018b4720cb40a425cd3a94d3915c2be711), byte-identical to original signed BUNDLE-METADATA/com.android.tools.build.profiles members. New audit784d6699 (blobcc34f87b58aab041e98afb25d82c57bec180955e) and tests ca0c61e0 (blob303ebd7826ff47af04c2c9e486b0573cd4a0f43d) require exact pair, magic, bounds, no collisions or arbitrary extra assets; actual replay PASS. Split verifier8d6f0008 (blob9c6ae3d323a877004daa63135a9f30a6818ea620) requires relocation into base master only; original release workflow2fac1dee updated exact asset gate, no full rebuild. Additional test81be4584 (blob9c44a32162c4083fabf87fe45f47a43a1815e4a9) verifies base placement, 24 combined methods local normal/-O PASS including actual historical debug, actual release/universal, synthetic release splits and topology. New actual regenerated universal independently verified all four RSA v2/v3 signatures, chunked and Verity roots, cert d9f7bce71757eac1682c2b3e54317cf33a4c0161fde5774c089571dadb64dd94, content digest002d1103f739419a71804b3b89e4f7df9460310d6f90c0d0b651dd95f9da5189, Verity rootad3caf17c63a9b20615a602ec4b821ad93c1a9c7390650eafb964dcbf0febfc9. Actual ARM64 pair bytes identical AAB/universal, ZIP offsets8323072/17563648, 8 aligned PT_LOAD; actual 2 DEX independent rehash equals prior receipt.

New exact recovery workflow a80fa961 (blob1f9fc34d7445b21044fc601dd38b1da823f70321) run49217302752 in progress at check. Authenticates original failed run and diagnostic successful run separately, five pinned original archives, no Godot/Gradle rebuild, rechecks corrected universal SDK signature/zipalign/manifest, crypto, DEX, native and asset graph; generates actual selected ARM64 release APKs via pinned bundletool, exact profile ownership and DEX, signatures and Verity. Next inspect actual recovery run/artifacts, verify selected package counts/profiles and receipt hashes; if failures, preserve and diagnose. Existing future success-based gated release selected workflow remains inactive without verified bundle pin; do not create a fake success pin. Main8c29590e and Android PR1747 exact bbb9f3f1 unchanged; shared Studio49205035194 at M03 validation. No physical ARM64/runtime release certification or store key.


### Corrected actual release delivery replay: full static PASS

Run49217302752/job151410610424 SUCCESS, exact a80fa961. Original failed49215651219 stays FAIL. Downloaded exact actual receipt archive16719855118 SHA dd7d29ec304b31e79e9738d9afab591fada7ee5bab21f6ab9ab785157fdac172 (45 unique entries CRC intact), actual split package archive16718928268 SHA6b1e277f744acc0fd80079cc6a6aa90e6bb3b718e2132af2f11b491f94e53ba2 (7 unique entries CRC intact). Independent local actual replay of exact published split collector yields full JSON equality, all six selected APKs (base master, arm64 config, en/es, xxhdpi, installTime master), APKS SHA68d825186311a680b09d762c566b80ddbf5fdce61ac2544c5f611e6400e44408, 1302 original assets and two exact signed profiles in base master, 2 DEX 5,200,840 bytes, native exact hashes and stored offsets16384/9256960, all eight load segments aligned. All six actual APK crypto independently recomputed (24 RSA signatures, both content digests), canonical JSON equality with CI receipts and same cert d78548e741fb67a39e47ae789c12c1880868f5e27481ba4b4548549dd5e9d132. Exact graph and corrected universal asset/crypto receipts independently reproduced locally and equal CI. Corrected static release delivery validated without rebuilding original AAB or motor. Retain temporary signing keys destroyed; actual package .releaseqa not commercial. No installed release runtime or Play publication. Next useful step is genuine release-mode runtime on an independent x86_64 candidate and eventual trusted physical ARM64; do not claim ARM64 game runtime from these static proofs.


### Actual nondebuggable x86_64 release export and cross-ABI resource proof (14 Dec 2026)

Native x86_64 release run49217736333/job151411989184 SUCCESS, exact af2a2f2a. Actual native archive16719829202 SHA5de570dd9fd954c1dc2cdddbe8a5f1ae318b34a4f6b8647bb79075a57ddc574a (2 entries), evidence16720187975 SHA0b27ee98fe1c965933070d9ed2f389e8d13283ab8c7a8ee1e89da30350494e5d (17 entries), downloaded CRC/SHA checked. Native Godot f22f6706d2a84ad1af22b157c2e412015f2be78bdd3ccc9b8d98354f2e774461 (62,613,504 bytes), libc++ d5446923ff5c999142173c72ce4e3ac685d7cd41c63bf7341f44e8ca679ab10f (8,808,664 bytes), eight PT_LOAD alignments16384 independently parsed and equal CI; source patch exact257b2e875c4905338d8f48668285ef34a07ad4751bb1d48b93f347aedadd20fd before/after. Explicit release command, no debug library.

New x86 release preparer cfd74c18 blob05103b3cba088a12702562f95234d4fd281d20d7, tests7601d28f blob15f80ebb9399ff3fb92d1377a143b83b6b9a7313; release AAR only two x86 native entries changed, other ABI/Java/debug AAR preserved by exact payload gate, fixed actual pins. Export workflow0018baa5 blobc73bb367e6bb415ba57084912acb47b0a48d8b53 run49328996554/job151792638614 SUCCESS. 17 prior tests and 7 new methods (normal/-O) PASS including real ELF/negative mutations. Actual exact game bbb9f3f1, .releaseqa nondebuggable, API36/min23. Actual archives16776961902 SHAae567cfc1ff8089edb23635ee25092303b6c95d4e96caa5b05d263ebcb75894a (3 entries),16775193573 SHA082f1c2d224920042236a5de9eb508b9594fc9a74a55d06ce648570112f97263 (36 entries), independently downloaded SHA/CRC/unique verified. AAB 32,976,714 bytes SHA fca3a076b55aaabb065e897f4bba6af8f732df2e9e9f0255f5df7246a55bf992, bundle signer f9541d82f9966a755a50d4eec3045275085e7b1971b8c9795b662822846371c7 (local jarsigner verified, disposable self-signed). Universal81,263,607 bytes SHA b26abe42bc7877a20ccdcb3bbe9c35bec3db4e5e8c2d688d7f37c88c93836a03, signer daf9501900a1e7f189c94930ebfcf834ceab823d556b13db748b2e3673616f38. Independent local RSA v2/v3 and both algorithms PASS, content digest8388046904ab9e6b5b1b10daf29700e80f4540bc1bbedd659bff34ab2e6d68cb, Verity root353b1d1456ffe6863a1719d3605d8722486abee9fec2090144df6a4912d1eeaf. All 1302 assets + two profile bytes exactly equal AAB/universal; both native pins preserved offsets8323072/17137664; 2 DEX 5,200,840 bytes, internal digests and ARM64 DEX exact equality. Resource topology independently checked against ARM release and lifecycle debug APK: 1301 names/648 resolved links graph77fe73450eacb902b2a7c723369be7645df5873b909fe433b105e362d120db41. x86 vs ARM 796 exact,505 raw differences.

Cross-ABI narrow serialized resource auditor c0f8703a blobf08c567490e032ee05f79eefd2c7b30659134a9d, tests02659294 blobddafa4dadcdb06adc5317452410a70b422cde534, workflow868ee63f blob7f9bce1e3d2e07b9d33b568110d4899f4eaf19e1; run49331213567/job151800582144 SUCCESS, four methods normal/-O including actual exact release pair. Based on pinned upstream4.3 source tokenizer buffer writer/reader and resource format/UID code; not broad byte exclusions. All 438 changed GDSC decompress to exact contents except bytes12-15 skipped by writer/reader (independently checked locally; all582 compiled scripts incl144 raw equal). 52 scenes differ only single internal root PackedScene ID, parsed strict header and unchanged explicit external paths; 14 .import UID fields map exactly to same unique paths in 14-entry cache; one UID cache same paths; remaining796 raw equal. Receipt16776708107 SHAba51a9164396635121ee7ca880b2268be4945557e7a8117115ddfdce1bd311f8, exact ZIP verified and all505 classified rows. No unexplained serialized field differences in this pair; not general semantic or runtime certification. No modification to game/exporter. Actual x86 APK pins committed to runtime branch9d1082f1, active 49330336849 both jobs reached native emulator execution. Main8c29590e and Android PR1747 unchanged; shared M02 browser gate still failed. Next verify actual release battle receipts and save observation before any further release decision.


### Actual release runtime qualification update

Run49330336849 actual nondebuggable x86_64 API36 release APK b26abe42bc7877a20ccdcb3bbe9c35bec3db4e5e8c2d688d7f37c88c93836a03: 4KiB full battle/lifecycle PASS, 16KiB installed and committed first auto/manual saves but FAILED same-process resume due to Android LMK (original4935, reason3 LOW_MEMORY, RSS362284kB; relaunched6565). Independent replay49334984335 PASS explicitly preserves underlying FAIL; 12 save hashes,24 phase hashes,40 frame attempts verified. Details on x86 runtime branch ledger e0211f91. Both real 4GiB guests. Distinct 6GiB-class headroom and deliberately requested background process-loss trials49335561780 in progress; not a release-engine rebuild, not a physical ARM64 certification, and not a fix proven for ordinary memory-constrained devices. No change to the successful static ARM64 delivery proof. Shared M02 WebGL still blocks primary PR1747; retain production signing and physical ARM64 as pending.
