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


### Isolated x86_64 16 KiB native pair and runtime contract — 13 December 2026

The independently validated ARM64 signed pair is retained on
faro/android-16k-apk-pair-staged-20261213 at 2b4b7973 (and later API21
record 18a48c0e). No ARM64 emulator/device available locally; do not
equate x86_64 evidence with ARM64 certification. Android officially
offers 16 KiB x86_64 system images; see
https://developer.android.com/guide/practices/page-sizes.
The new branch is independent; no production motor/game changes.

Use the exact successful PR #1748 playable x86_64 QA export from
artifact 16666120478/run 49086979345, checkout
5c6281ada944bb04d1c0181554a73a926d2f6438. APK SHA
e32af87f039b45fa780eea984407fe605b9890e637afe6a9015d45ff8b99f293,
battle reference SHA 1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5.
Actual archived x86_64 Godot/libc++ have four/three 4096-aligned
PT_LOADs, 37/0 JNI exports, exact dependencies checked with readelf.
Local replay of the old pair as the candidate correctly rejects it
before writing output. New candidate binaries will be obtained from
a separate x86_64 build of exact Godot 4.3 source 77dcf97d with the
same proven three-source NDK r28b adaptations, not from the ARM64
artifact. New hashes are build-derived, not preexisting independent
pins. No repeat ARM64 build.

New helper 320a4a3c and tests 0704fb46 (blobs
790dc285533160335b89bf33bc28f77084d31d9d and
118324b5b7bff596711c51327f7e485ecdbaa528) preserve the original
payload exactly, require 16 KiB native segments and same JNI and
SONAME, pin the new pair, and verify final APK signatures and ZIP
offsets. Five local unittest methods PASS in normal and -O Python.
Synthetic fixtures for candidate binaries; old APK check was real.
The x86_64 build/sign workflow 3aa9f8e82a11e2aaa45141a9d8789da53f7e8c67
(blob 893489d95e9d0be00a4b9f7cb6d4de37505bcf04) run 49090110178
queued, expected static pair only, not actual emulator execution.

New read-only device contract 0b145585 and tests e3c57f8a
(blobs c29dc64555341acccdaaa29ffead9dec2adf5f60 and
edeb4fd1989d6477eda87424ccff510658ad4111) requires an explicitly
selected fresh x86_64 emulator, API35 or 36, actual getconf PAGE_SIZE,
native architecture, boot status and fingerprint. On 16 KiB it
requires bionic.linker.16kb.app_compat.enabled=false and
pm.16kb.app_compat.disabled=true, rejects missing properties.
Refuses existing QA or production package even with -u. Checks
installed base.apk SHA256 and primaryCpuAbi. No writes, rooting or
device provisioning in the helper. Six tests PASS; total eleven
new methods PASS in both ordinary and -O Python. Local Git blobs
match all four published helper/test files.

Existing active-battle harness on this branch only has opt-in
page_trial support at ab736db3 (blob 840b10529414b74cf8f3dfaf86c55646fed24414):
before install and after actual gameplay, verifies the device
contract, exact installed APK and unchanged environment, records
evidence before writing PASS; default API33 path remains unchanged.
New CLI requires both --experimental-sdk and --experimental-page-size
and explicit ANDROID_SERIAL plus a fresh evidence directory. This
integration has not been run on a device. No adb or /dev/kvm locally.
Next, after 49090110178 succeeds, independently verify the signed
pair and launch a new isolated emulator workflow (do not rebuild the
pair) with separate disposable x86_64 instances, 4 KiB control and
backport, then 16 KiB backport with compatibility disabled, API
and actual page size verified. Use the exact reference and 2280x1080
viewport; do not relax visual/save gates if Android or UI differ.
No change to production package or player's data.

PR #1748 G11 native workflow 49086979358 SUCCESS. Sampled V33 archive
16666236964 SHA 70e075b797b567b926f58abbae2e6c29ea94d4b945c329761ff0628fedbf70be
verified CRC and six nonuniform 960x640 PNGs; not a new visual signoff.
Five PR lifecycle scenarios and both EGL runtime variants remain
queued; no merge before actual results. Godot 4.6.3 Android export
49089569368 pending. Main remains 152393b8.


### Fresh x86_64 page-size scenario launcher — 13 December 2026

New `tools/qa/run_android_x86_page_scenario.sh` commit
b37339e1f6f5e239fb5b403f242a130de63b5f1f, blob
af32cfe8770219fc70945d7eecbc565538ddc191; host guard tests
`tools/qa/test_run_android_x86_page_scenario.py` commit
d6cf85254d463ef00dd4ffbad7a12f36b872c4e7, local blob
491ea5e47b640c24f1efbb6e74ebea9be49e81c2. Five methods PASS
under ordinary Python and -O, including bash -n, refusal of non-CI/
self-hosted environments, a preselected device, missing SDK, malformed
scenario/digest and incorrect APK/reference pins before any device
operation. These tests do not run ADB, SDK or an emulator.

The launcher is intentionally scoped to a new GitHub-hosted runner
with KVM and no existing ADB devices. One scenario per runner:
control-4k, backport-4k, backport-16k. It requests API36 Google APIs
x86_64 images (google_apis or google_apis_ps16k), Pixel 4 display,
fresh isolated AVD home, bounded boot, verifies native page size
and architecture, disables compatibility only in the fresh 16 KiB
emulator according to Android's documented properties, then runs
the existing actual battle harness with explicit device contract.
It requires the exact APK hash from the trusted signed-pair receipt
and independently pinned battle reference. Refuses unexpected display,
missing compatibility properties or existing player/QA packages.
No device wipe or production install. Actual image availability,
emulator boot/root/property support, Android display and gameplay
remain unverified. SDK installation and KVM setup must be done on
the future CI runner. The 16 KiB property instructions are documented
at https://developer.android.com/guide/practices/page-sizes; API36
image identifier must be confirmed by SDK manager in CI.

Pair build 49090110178 still queued when this launcher was staged.
Do not launch the runtime workflow until its signed artifact has
passed independent verification; no duplicate builds.


### Verified x86_64 signed pair and actual emulator matrix — 13 December 2026

Run 49090110178/job 151004478249 SUCCESS. Independently downloaded
evidence 16671060836 SHA b88ef971dd9f5c9c910651f269d696f181957f75ca4bb143d922b4d7b148f7f1
(23 entries), APK artifact 16670756892 SHA
b98ada65f2718f1d3f59059b910fa226d07061a0c551dded648ee1d091797eda
(5 entries); CRC intact. Control APK 87,169,185 bytes SHA
320b55ce7d52dd7809ecf1784af56418931c9abae27b5f3e60160f39f490be3d;
backport APK 86,341,793 bytes SHA
7749eef65599ca7f173898cd820f983c7238391b7f83fa9b3471b0248befa5e6.
Independent ZIP comparison against original 16666120478: all
non-signature payload names match, control contents identical, only
two native libraries differ in backport; 1311 unchanged entries.
Independent ELF program header checks of full declared congruence
and bounds: control seven 4096 segments, backport eight 16384
segments. Stored native ZIP offsets libc++ 2097152 both, Godot
8814592/control and 10911744/backport, all divisible by 16384.
Native hashes match signed receipt, battle reference SHA
1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5.
CI v2/v3 signature receipt passes both with certificate
d3160a4bc1d65451a43f6c8a2facc7d5f994695d38e7c97a1ddbe397d89904c3.
Local verification here checked ZIP/ELF/hash, not fresh crypto.
New runtime workflow repeats the independent cryptographic audit
before any emulator run, pins both APKs and reference, runs existing
host tests, then launches three independent disposable API36
scenarios (control-4k, backport-4k, backport-16k). Workflow commit
4acdff1e204ad896d39d96d520581fdedee77155, run 49129818261 queued.
No engine rebuild, no player installation. Actual system image
availability, compatibility property changes and execution not yet
proven. x86 runtime cannot certify ARM64.


### Correct JSON signature record comparison — 13 December 2026

Run 49129818261 control-4k and backport-16k failed at pre-emulator
signature record equality, not cryptographic verification. The
original auditor's SDK range comes from struct.unpack as tuple,
while JSON reload returns a list. Both actual APKs were independently
verified again using a narrow local RSA v2/v3 parser and recomputed
chunked content digests. Raw record differs from JSON, round-trip
json.loads(json.dumps(record)) exactly equals original signed-pair
receipt for both variants. Both one-byte mutations rejected at
digest check. Repeated in normal and -O Python. Exact signed APK
pins and certificate unchanged. Workflow fix
88dca51adbf803856a178db4e3ab07941311e1b9, blob
18e2f5ec9b160eea9bf3cb1cd42bbecfc6a0f37c normalizes only the
representation and saves verified-signatures.json. All previous
crypto checks retained; no device/runtime proof yet. Corrected
matrix 49131178881 queued; old third scenario still queued at check
and has same known preflight error; no cancel action available in
current connector. No repeated native build.


### Runtime matrix loader failure and targeted repair — 13 December 2026

All three jobs of run 49131178881 failed before emulator boot/install with exit 127. Independently downloaded and verified the three actual archives: control-4k 16685050699 SHA bc1fa39293a77bf1b5061259e3c5f51f86c98598570e45ffda318e01ad6cd804; backport-4k 16684474245 SHA 0c31ef88d1b0dbe9f3341b62602f2f8ba0dfbc44f75304b9bc246d04270229cc; backport-16k 16684960329 SHA 89a6a017ac19586f77a345d2ee755620e4baedf55cf492b4aaf44c361cc7f382. Seven unique entries and intact CRC per archive. Every emulator-version.txt states qemu-system-x86_64 cannot load libpulse.so.0. Both API36 image classes installed; signed-pair proof retained. No gameplay, page-size runtime or application failure was observed. Workflow-only commit 079ccdf6655884261d2ba7c0cdadbab40d552d59 installs libpulse0 on the disposable Ubuntu runner, archives ldconfig and verifies actual emulator -version before the same three scenarios. Published workflow text read back exactly (blob f2e7565607f24ac9fe99a90c5098cf02f920957c). Original APKs, digests, compatibility flags and semantic gates unchanged. No native rebuild. New CI required; no runtime certification. Preserve the three historical FAILs and inspect new first actual blocker. The correction does not establish that no other host library is missing.


### API36 actual startup and memory failure classification — 13 December 2026 EST

Run 49201511242 passed the libpulse/emulator loader step; all three actual API36 x86_64 emulators booted, installed exact signed APKs and observed native kernel page sizes. Three jobs failed, not a static-only or global PASS. Local SHA-256, unique ZIP inventory and CRC checked: backport-16k 16712982629 f42ff2b6f16ab8ea89c2a6f7c4cfb3b8026a4821b464727cfebce1c729c24705 (29 entries), backport-4k 16712432872 61e3c1aa000cf8118873fd506c3adec66731138eb2846612507bc2ba8c2621de (27), control-4k 16712943161 4709af6673752e0f7823cfb9371a57c4edf01b1fbc980b65e23f0d18d4b6962c (94). Both backports loaded actual native Godot library successfully and reached OpenGL initialization. 16k receipt shows actual 16384 pages, linker compatibility false, package fallback disabled true. PID3293 then killed by lowmemorykiller, oom_score_adj 0, RSS348436kB, minimum watermark breached, Zygote signal9; not a proven 16k linker fault. 4k backport PID2894 lost focus during first frame; logs show Google setup services COVERSHEET_WELCOME during startup, but exact foreground owner wasn't archived; no assertion of causal proof. Stock 4k control PID2992 reached first tactical turn and manual save, then 25/25 rejected resume images locally decoded as completely black, same PID, EGL_BAD_SURFACE after OnResume, consistent with previous intermittent recovery defect. All three emulator logs report 2560 MiB default RAM. No hardware/ARM64 conclusion.

New experimental correction only: 33524d69 adds read-only post-install broadcast-idle and three consecutive provisioned launcher/memory samples; d5b99b05 adds three synthetic regression methods; d4098a7b archives prelaunch log and final window/activity/exit-info/memory/event diagnostics without changing ordinary API33 path; 065e33a4 sets identical 4096 MiB guest RAM for all three and captures host/guest memory; c0a1e1b7 triggers exact existing signed-pair matrix run 49205235754. No app retry, dialog dismissal, APK rebuild, compatibility fallback or renderer change. Same old failure evidence retained. Tests added, exact published files read back (workflow anchor verified); fresh CI pending, no claim of repaired runtime. If launch gate fails, preserve and inspect preflight output rather than bypass. Stock API33 candidate separately passed nine jobs at 49201287878; current primary PR includes lazy A08 test import correction and is in fresh CI. No production merge or store distribution.


### API36 boot-animation state false negative isolated — 13 December 2026 EST

Run 49205235754 all three jobs failed before launching the app at launcher/setup/memory gate, host 19 tests PASS each. Verified actual ZIP SHA/unique names/CRC: control4k16714342161 5cfa8c5f0241a1565dd2b603989a7deadb0b50878d48c9b08324ea55665cf514 (32 entries), backport4k16714700970 9bdbfc2b32389e79211c870ffa733145ec7ee823faa60659e20f2953ddb7a7a8 (32), backport16k16714413368 e03c03e6118957df0ad9310b138cfdde5cb2018944463279db5bc7f8a886d588 (34). All 90 archived samples: stable actual NexusLauncher focus, provisioned and user_setup=1, MemTotal4014272 kB, MemAvailable minima 1847880/1893028/1973936 kB respectively. Device preflight boot=1, broadcast idle marker positive. 16k actual kernel16384, linker compatibility false and package fallback disabled true. All samples init.svc.bootanim empty; all emulator logs contain androidboot.debug.sf.nobootanimation=1. Existing launcher test required literal stopped, therefore false negative on disabled animation. No new gameplay or native memory kill observed in this run. Do not relabel FAIL.

Fix 1dcb2d97 (blob cdf364a67e48019a966c4e7c6ec50c400b784507) requires fresh sys.boot_completed=1; for empty bootanim only, positively verify disabled-animation property from ro.boot.debug.sf.nobootanimation/debug.sf.nobootanimation and ps -A -o NAME with system_server and surfaceflinger present, bootanimation/bootanim absent. Missing/contradictory evidence fails. Existing broadcast, three consecutive launcher, provisioning, memory, identity, APK and fallback guards retained. New synthetic negative and query-receipt methods ed038ebe (blob 42ba8ed2260dddef512e173def4b6754afeb436a). Workflow-only trigger fc45f4ec (blob f263b9dd73e4d221a471b0911e61257e58e8356b) starts run49210264249; exact source text read back and host-contract step SUCCESS in all three jobs, actual emulator scenarios in progress at check. No changes to game, APK pair, RAM, engine or compatibility flags. Historical evidence did not contain new property/process fields; do not invent them or certify previous run with new gate. Next inspect fresh startup receipts and actual runtime outcomes, never disable the readiness gate.


### Genuine API36 x86_64 16 KiB active battle PASS — 13 December 2026 EST

Exact runtime trial 49210264249 head fc45f4ecdf087211bc6801ee66a211dd0d17a280: all three host suites 21 methods PASS, all three actual startup gates PASS with three consecutive samples. Verified SHA256 and CRC of actual ZIPs: 16k backport16716437783 e80473aebce89bec0c709aea1a582b4224b8b6eee61a80081b3da40a360e107a (120 entries); 4k backport16716528690 b69012c32c99ceb46f76cb0bd0ad6d6577c4768f506f544a02ef03393d53cffa (102); 4k control16715779206 5119c293385bf43062c7af7be02282d367b6ccf457ba27f485242f8292587ae8 (104).

16k job151388097923 SUCCESS, actual kernel page_size16384 before and after, SDK36, x86_64 primary ABI, linker compatibility false and package fallback disabled true. Exact installed backport APK 7749eef65599ca7f173898cd820f983c7238391b7f83fa9b3471b0248befa5e6 preserved. Real tactical turns, same-process resume PID4414, cold process6185, all 10 save/checkpoint hashes directly verified against archived bytes. Accepted resume frames decoded nonblack, trace delta0 and SHA5e2cc78fbe480465ade84c258b9ab9431af5b1402e5cd6f9de538354ad8e436f. Other processes were killed by LMK, not evidence of game process loss. No physical ARM64 proof.

Both 4k control151388098374 and backport151388098297 failed same-process battle resume, PIDs4432 and4090 respectively, both first auto/manual save committed. Both log EGL_BAD_SURFACE. Independently decoded 25 control PNG and 24 available backport PNG: every available rejected image entirely RGB black. Backport trace/ZIP lacks attempt21 PNG; retain missing evidence caveat and do not claim 25 actual PNGs. This controlled single matrix is not proof of a causal page-size advantage or reliable recovery, and no overall PASS. Keep stock production and preserve failures. Do not run another identical matrix without a new hypothesis. Next isolate resume surface lifecycle independently of page-size packaging; also inspect separate real selected ARM64 split build 49211058076 and existing official 4.6.3 experiment before any engine decision. No production merge.


### Matched pause/resume ordering and controlled dwell experiment

Independently reopened the three exact artifacts from run49210264249 (SHA256 unchanged). Correction to preceding ledger: the backport4k archive DOES contain attempt21, so both 4k failures have 25/25 actual PNGs present; local Pillow decode of all 50 frames confirms RGB entirely black, one unique image hash per variant. Prior note of missing PNG was a counting error, not missing evidence. Both 4k runs record same-PID OnPause -> OnResume -> abandoned BufferQueue -> GLThread EGL_BAD_SURFACE. Successful 16k records OnPause -> abandoned BufferQueue -> GLThread EGL_BAD_SURFACE -> OnResume. New same-PID chronology parser replay: control lines25620/26304/26818/26820; backport4k lines25935/27739/29054/29056; backport16k lines29785/31730/31732/33825. Each sees one GLThread failure (not double-counted EGL_emulation duplicate), all three have SurfaceSyncGroup timeout messages. Order in archived brief log, no elapsed-time inference or causal proof. All prior FAIL/PASS classifications remain.

New android_page_resume_probe.py a477d89b (blob8a698d16b6d2ca764cb36d50e48d47741db54437) and four host test methods 59e24c04 (blobac1533440d192aa4a0941e289d26e9f7c8dd0fb3); exact local git hash-object agrees; Python unittest and -O both 4/4 PASS. Actual three historical logs replayed: 4k before/paused/after EGL counts 0/0/1 each, 16k 0/1/0. Harness b54c40e6 (blobcee6e6f78d58e5cce3b1c64711ef6b03494078aa) opts in only for experimental page-size mode with explicitly requested 3 or 15 seconds, preserves actual elapsed lower bound and four read-only phase snapshots (logcat, layers, windows, activities) with hashes and command errors. Failed resume collects post-failure auto/manual read-only bytes and unchanged receipts before rethrowing. Existing visual/save/PID gates unchanged, no app modification/relaunch recovery or dismissal. Default dwell 3s unchanged. Instrumentation may itself affect timing; both new cases use identical instrumentation, not directly causal comparison to historical uninstrumented trials. No proof of fix yet.

New workflow c4968edc (blob633f0923f965091e1379d93eae30fd22374fe0ac) starts run49211815850: same exact backport4k APK7749eef6..., same API36 image, RAM, renderer, signature checks, reference and strict visual gates, dwell requested 3 versus 15 seconds. All original runs retained, no repeated identical test or production wait. Inspect phase receipts, actual outcomes and failure saves; if a result improves, do not promote a timing workaround into production without native fix evidence. Official 4.6.3 API36 comparison49211457679 concurrently running exact earlier harness fc45f4ec, unaffected by new code. Main and PR1747 unchanged pending Web Studio gate49205035194.


### Matched 4 KiB dwell experiment: both real active battles PASS

Run49211815850 exact headc4968edc, 3s job151393029903 and 15s job151393030018 SUCCESS. Downloaded actual artifacts16717103602 SHA2569dde944a521e2b2484f60601c89e1b3f8dc42a7576ce76e54521dd4373c126d1 (139 unique entries CRC intact), 16717231635 SHA256b133b7061e40ee23bfdfb7a955a79a2678f0d915e94b586a9ef2780117e3db96 (140 unique entries CRC intact). Both native x86_64 API36 4096 page-size, same exact APK7749eef6 and same strict reference. Actual minimum dwell 3.881s/15.508s, original/cold PID4391/5660 and4181/5725. All ten save/checkpoint hashes per variant locally verified (20 total), four read-only phase snapshots * four command receipts per variant (32 total) all OK and exact file hashes. Both two consecutive READY resume captures, exact SHA5e2cc78fbe480465ade84c258b9ab9431af5b1402e5cd6f9de538354ad8e436f, delta0. Actual SurfaceFlinger BLAST layer IDs before HOME -> before resume -> after resume -> after accepted frame: 147 -> absent ->177 ->177 and 145 -> absent ->175 ->175. Both logs have one GLThread EGL_BAD_SURFACE in pause phase and none after resume. This confirms the two successful observed transitions with layer retirement/recreation; does NOT prove a minimum dwell or timing fix because both succeed and the additional diagnostic reads can change scheduling. Keep historical 4KiB failures and no production sleep or gate relaxation. Official 4.6.3 separately showed the same pattern (4KiB FAIL and 16KiB PASS). The next useful experiment should target old-surface teardown and recreation rather than repeat fixed waits; isolate app-native generation-aware handling on a distinct trial and preserve all original gameplay/visual/PID gates. No merge or new engine decision.


### Next native matched API36 experiment — active CI

New workflow7438e17e (blob1e7811579260ba0ea9b3f02113d069add7a1f556) run49212825188 queued at check. Reuses exact previously verified matched native surface-generation pair from immutable artifact16700786949 SHA4cda41168bff240b861c72c170e73be38c6ca4994e7ae5ea365864670a292999: control787e3138..., patched80d5973d..., identical historical source/reference and archived class-splice comparison. No build or game source change. Both actual APKs independently SDK signature-checked with same cert, pinned experimental instrumented harness c4968edc, identical genuine API36 4KiB image, 4096MiB RAM, 3s requested dwell and read-only four-phase snapshots. Different from previous API33 matched tests; inspect real outcomes and generation renewal logs, BLAST layer IDs, save hashes and phase ordering. If both pass again, do not claim patch efficacy; consider more targeted native lifecycle reproduction instead of another identical run. Main remains8c29590e; primary PR1747 stays draft and exact bbb9f3f1 with 24 successful workflows and shared WebGL step pending. Commercial split crypto replay49212348020 independently PASS and official4.6.3 16KiB PASS documented separately. No production edits, no physical ARM64 proof, no store publication.


### Independent archive replay and matched native API36 comparison complete

New focused archive verifier tools/qa/audit_android_page_probe_archive.py commit0c781bfc (blob572b6a808b7e9dbcc9f0718a1250a95ab2043dd5), actual-fixture regression tests f97302ab (blobaed7e41d4c9d9fd26c86b255cb26e7d1b8517e6b). Local Git blob IDs match published files. Seven methods pass normal and optimized Python with actual immutable 16717103602 fixture: wrong external hash/dwell, modified phase text, modified save, changed process ID, forged READY black PNG rejected even after recomputing outer ZIP pin. Exact archive replays for both prior dwell successes independently check 32 diagnostics, 20 save/checkpoint hashes, accepted PNGs and exact restored frame; layer recreation remains an observation rather than an acceptance shortcut. Workflow f48c5d09 (blob18187bdcd2549da5f111a0f0c6cbedba66df3fb7) run49213518481/job151398510856 SUCCESS. Downloaded actual receipt archive16718011976 SHA6bca58e21f7ea8a57d90da7dc9d7d17097b4dbf45beda2211e70de08fd609473, two unique files CRC intact, both JSON objects match independent local replay exactly.

Native matched run49212825188 both jobs151396275426 control and151396275739 patched SUCCESS. Actual artifacts 16717468981 SHA7f159216e78a20a7ad4ae69c590487ad0f7379da07771e3d76612d21c6b29e54 (153 entries), 16717997296 SHAa89d6f82820b36936aaaf33c3e732cd40ed54efa0cad548c6054d68ee095183b (155 entries), both independently replayed by new verifier. Same exact APK pins787e3138.../80d5973d..., API36 x86_64 native4096, original/cold PIDs4538/5633 and4561/5700, elapsed minimum3.93/4.064s. 32 diagnostic hashes and 20 save hashes independently verified. BLAST old->absent->new->new IDs145/175 and146/176, exact restored PNG5e2cc78fbe480465ade84c258b9ab9431af5b1402e5cd6f9de538354ad8e436f both. Both EGL counts0/1/0 before/during/after pause. Patched actual log I/TARVOKA_EGL_QA PID4561 renew surface generation 2, control no such marker. This proves patch path executed, not causal efficacy: control also recovered. No production adoption or additional identical repeat requested. Retain historical black failures and stock Godot4.3. Next actionable blocker independent release native compile49213770156 and exact release AAB pin; details in release branch. Main8c29590e and primary PR1747 bbb9f3f1 unchanged; shared Web Studio49205035194 advanced past A08 to Guard grip verification, still running.


### Native release-mode x86_64 runtime prerequisite

Corrected actual ARM64 release AAB/universal/split static delivery validated in49217302752 (see release branch b744679c); no installed release runtime yet. New workflow af2a2f2a (blob ea7fe0ea48ff1278268acbad721a794baa7142d9) starts isolated x86_64 template_release compile49217736333. Same official4.3 source77dcf97d, NDK r28b and exact 3-file patch SHA257b2e875c4905338d8f48668285ef34a07ad4751bb1d48b93f347aedadd20fd; target=template_release arch=x86_64 production=yes debug_symbols=no generate_apk=no -j2. Reuse existing x86 ELF contract checks and prior known debug pins from actual run49090110178/job151004478249; reject debug Godot d928fa5955905fb2b1cf865e1a17d6e1fbb15c4a78c1582eac557118c72c291d, require same libc++ d5446923ff5c999142173c72ce4e3ac685d7cd41c63bf7341f44e8ca679ab10f, x86 ELF >=16KiB and SONAME, before/after source diff. No game rebuild or x86 output yet. Next verify actual native archives then prepare a separate nondebuggable x86 release AAR/export of exact bbb9f3f1 source, adapt existing runtime harness for non-debuggable storage access (run-as is unavailable for genuine release, do not bypass permissions); verify via appropriate disposable emulator-only mechanism and distinguish from physical ARM64. Keep stock production.


### Genuine nondebuggable release-mode runtime activated (14 Dec 2026)

Native x86 release49217736333 SUCCESS and actual x86 API36 release AAB/universal49328996554 SUCCESS; independent artifact checks and cross-ABI serialized proof in API36 branch ledger. Actual universal SHA b26abe42bc7877a20ccdcb3bbe9c35bec3db4e5e8c2d688d7f37c88c93836a03, package com.edwinrodri12.tarvoka.releaseqa, signer daf9501900a1e7f189c94930ebfcf834ceab823d556b13db748b2e3673616f38. Actual AAB fca3a076b55aaabb065e897f4bba6af8f732df2e9e9f0255f5df7246a55bf992. Game source bbb9f3f1 same lifecycle-tested tree, cross ABI DEX exact, resource inventory and resolved topology exact. No release runtime claim yet.

Device contract337bf551 (blobda20f6c52ec91e3c2c4f8d9d9d83ea2ad26b22de), explicit release observer a0da3daf (blobaae1718e9ebecf1404bf80fb76f3890c627e1d01), battle harness1fe7f5a6 (blob0356dad149457fbcefd44882e669c842b0d80304), launcher8270b226 (blob6029f768fb1c19ffd47df8605b0f28e6f6ac4240). Existing debug defaults retained. Nondebuggable release save observation strictly scoped to fresh GitHub-hosted local emulator-5554, API36 native x86_64, exact package, no existing QA/production package, userdebug guest and root ADB; verifies actual package flags and positive run-as nondebuggable refusal. Observer permits read-only cat only two known saves; no writes or app permission/debug changes, no real user device. Revalidates device identity before each read; original strict save/visual/PID gates retained. Six new tests1bdfe390 (blobfc032b90a1ee7ef0839e6a0fc155cdc55f75ef13), host workflowdb610d3c run49329593119/job151794755652 SUCCESS, 26 methods normal/-O including previous device/startup/shell guards. No observed real release guard PASS until runtime artifacts.

Gated runtime workflowced6a310 (blob76743566f2d0aee0cff1772f780fd38e68e93a28), pin9d1082f1 (blob1081549f840b8ccbcdc6a6a5b08071289ccc1ebd), run49330336849 jobs151797429078 (release-16k) and151797429542 (release-4k) both in progress at actual battle-emulator step at last check. Exact authenticated export artifacts, original reference, independent signature and content/topology checks, SDK manifest/signature/ZIP pass before this step. Same three-turn battle, same process resume, cold restart and manual/auto checkpoint verification, 3s instrumented dwell; true 16KiB fallback disabled. New source is not same binary as ARM64 and emulator uses root guest for observation only. Do not infer physical ARM64 or store readiness. Next inspect jobs, download actual archives and independently rehash saves/screens/installed APK/root observer evidence; diagnose any failure without relaxing gates or repackaging as debug. Preserve main and M02 separate art gate.


### Actual nondebuggable release 4KiB PASS; 16KiB LOW_MEMORY failure and separate recovery trials

Exact release APK b26abe42bc7877a20ccdcb3bbe9c35bec3db4e5e8c2d688d7f37c88c93836a03 on run49330336849, same source bbb9f3f1. Both installed actual native x86_64 SDK36, genuine page sizes4096/16384 (16KiB compatibility fallback disabled), release package .releaseqa, root of disposable emulator only, run-as positively refused nondebuggable. Actual 4KiB job151797429542 SUCCESS; archive16778871208 SHAe535e4e308af3e1a2c07bdde6b224f5316e8703068a4b32d2d989a503e0651ed,152 unique entries CRC intact. Independent local replay verifies all10 actual save/checkpoint hashes,16 phase diagnostic hashes,25 actual frame attempts (20 READY) across ten stages, physical2280x1080, restored exact saved frame SHA5e2cc78fbe480465ade84c258b9ab9431af5b1402e5cd6f9de538354ad8e436f. PID4674 retained after HOME, cold5736 following deliberate force-stop (exit reason10/subreason21); three actual reference turns, manual slot untouched, observer before/after equal, installed hash before/after exact. 3s dwell lower bound4.062s.

Actual 16KiB job151797429078 FAILURE at "Resume restarted game"; archive16778105839 SHA215682baa1d410673b1eb7515fd8a4290f5eb572cda75bb1a309c7c47234cca4,102 unique entries CRC intact. Independently verified two actual initial save hashes1a3e3a6b... equal, eight phase hashes,15 frame attempts (10 READY) across five stages. Same saved battle PNG as 4KiB. Guest MemTotal4014272kB vs 4KiB4014284kB. Original PID4935 paused line18240, GLThread EGL error21449, LMK kill21794 adj700 RSS362284kB reason "min watermark is breached even after kill", ActivityManager death22119, relaunch PID6565 line22786. Exact ApplicationExitInfo for4935 reason3 LOW_MEMORY, importance400 RSS354MB. Actual dwell lower bound7.67s (before-resume logcat query3.854s), different timing than 4KiB; no causal page-size or instrumentation claim. No post-death saved bytes or restored frame captured by old harness; no claim of loss/recovery. Not the prior same-PID black-surface failure. Preserve FAIL. Both guest 4GiB, no LMK changes. SaveStore.gd reviewed exact blob2f94f078: temporary flushed/verified, valid backup rotation and fallback; no production changes justified by this one observed death.

New independent outcome audit22a1fb93 blob4efcd8821de283c52959f8587768ccf3eeb803b5, tests e858192e, workflow dbe15ece run49334984335/job151814201670 SUCCESS; six methods normal and optimized on actual archives, reject changed save/diagnostic/PID/reason and external hash. Actual receipt archive16781391968 SHAacaa3f30b40f990d632cf47a254fe57a6614d5e1c8e8e575e5cbf10cb8563a55 (2 files CRC intact); local independent replay agrees with 10/2 saves,16/8 diagnostics,25/15 PNG attempts, exact observed death order. Evidence PASS is not runtime PASS for16KiB.

New explicit release recovery helper71687d99, lifecycle5c1eb506, launcher f789f400, stricter background scope b74cc688, tests9929e14f, trial workflow0284b40a run49335561780 jobs151816311958 process-loss and151816312549 headroom both reached actual emulator execution at check. Both use exact previous release APK/reference/asset/crypto pins, 6GiB guest memory request and actual MemTotal>=5767168kB, genuine16KiB fallback disabled, no production modification or LMK disabling. Headroom still demands original PID; separate deliberately requested "am kill --user 0" only after positive launcher/background and original PID proof, waits exact disappearance, reads auto/manual bytes while dead, launches different PID, checks both before/after restoration, continues actual turns and cold restart. Separate result scope, never satisfies same-PID gate. All modes preserve early process-loss save evidence where accessible; read-only proc/meminfo/pressure/status/oom-score diagnostics with hashes/errors. New requested_exit parser f19273a8 independently requires actual Android16 reason10 USER REQUESTED/subreason24 KILL BACKGROUND; confirmed upstream android-16.0.0_r1 ActivityManagerService blob59c5e0e7 and ApplicationExitInfo blobcac10f58. Exact post-run archive verifier3198cc0b and b5f87c84 recomputes process inventories, save hashes, exit reason, memory/phase diagnostics and restored image delta. Tests77a3e792 use explicitly synthetic 6GiB fixture adaptations and genuine historical FORCE STOP/LOW_MEMORY negative checks; host workflow a71c13c0 queued/registration pending at check. Runtime run pinned earlier0284b40a does not contain later requested_exit parser; must apply separate verifier to actual outputs before calling controlled loss confirmed, never substitute fixture results. Next inspect both runs, obtain exact artifacts, verify reasons and actual receipts, diagnose failure if any. Main8c29590e unchanged; PR1747 bbb9f3f1 draft, shared M02 WebGL failure remains. No physical ARM64 or commercial signing proof.


Follow-up host QA49336602383/job151820023509 failed before tests because JS string replacement interpreted the regex dollar-apostrophe during insertion of requested_exit, creating a Python SyntaxError. This affects only post-run independent auditor code introduced after runtime candidate0284b40a, not the active memory trial. Fixed e55ec482 blobcf636025 by slicing exact previously valid helper b74cc688 and inserting literal parser bytes. Independent local regex check correctly rejected actual historical FORCE STOP/LOW_MEMORY and accepted a synthetic exact reason10/subreason24. Host re-run cb4fdbf3 run49337008968 queued at check; do not claim synthetic archive suite PASS until actual CI. Runtime49335561780 still executing both real emulator jobs. No local Godot, adb or KVM available in current container. Release branch ledger bbf4c214 records actual 4KiB release PASS and 16KiB LMK FAIL; PR1747 body update verified (draft unchanged). Prioritize exact completed artifacts of 49335561780 and host result, strict requested_exit reason audit, and measured memory comparison before any production change. No repeated 4KiB test or speculative engine patch.
