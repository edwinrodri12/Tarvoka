# TARVOKA · Continuación de QA 4.3

[Revisión posterior y punto de reanudación](CIERRE_INTEGRACION_43.md) · [Registro vigente](REVISION_TARVOKA_43.tsv)

Rama `integration/qa-playable-43-b24c4c4`, desde `9e48d96`. Código jugable y APK de `905b104acc85953d8c4d5fd8266eaa74578571ae`. Los cambios posteriores de este bloque son pruebas, herramientas y registro. Principal observada en `b24c4c4`. Sin publicación, fusión en principal, gastos ni firma comercial.

[Registro anterior](REVISION_INTEGRAL_43.md) · [210 elementos](REVISION_TARVOKA_43.tsv) · [Pruebas y hashes de registro](REVISION_PRUEBAS_43.tsv). Filtrar «Continuación 43» para las 58 ejecuciones Godot de este bloque, ejecutadas por frente en Linux. No constituyen una repetición de todos los capítulos ni de la batería completa sobre el último APK.

| Frente | Estado y evidencia |
|---|---|
| Campaña · `1371486` | **Probado correctamente** en CampaignOperationScreen. C30–49 pasan al siguiente capítulo tras archivar. Un fallo permite reintentar sin saltar de misión. C50 respeta el cierre. test_operation_continuation y test_playable_campaign_operations, 21 capturas. |
| IA · `8513cc2` | **Probado correctamente** en BasicAI. Se evitan destinos redundantes cuando un aliado completa la captura. 20 casos con simetría, niebla y excepciones. 14 pruebas de IA. **Revisado con defectos** en equilibrio. La referencia histórica sin límite de apertura dio 22 victorias de 24 al primer turno en 1417 acciones. Ver el ensayo pareado de las reglas vigentes. En relés hubo 4 victorias por objetivo en 24. Sin cambiar reglas. |
| Editor · `905b104` | **Probado correctamente** desde Inicio → Escaramuza → Editor de mapas locales. Main, SkirmishSetup, TouchBoard, scripts/community y DocumentFields. Tres tamaños, cinco terrenos, 32 clases, zoom, arrastre, deshacer, revisiones y selección del primer turno. Límite de 128 unidades verificado. Partida de eliminación hasta resultado, reanudación y protección del guardado manual. Capturas 960×540 y 1280×720. Los mapas libres carecen de garantía de equilibrio o de rutas entre ejércitos. |
| Menús y combate | **Probado correctamente** en el alcance de home_touch_layout, 3d_multiturn_hotseat, full_battle_results, postbattle_results, battle_session, autosave_resume, autosave_reset_joint, skirmish_map_code y pruebas asociadas del TSV. 54 pulsaciones y 12 cancelaciones en seis diseños de inicio. Partida local 3D con niebla y órdenes de ambos jugadores. |
| Visor · `e2baf8e` | **Implementado y probado** en Godot con OpenGL por software. BastionStudioAdapter y UnitArtStudioWeb con reproducción nativa G13, patrullero y destructor. merge_g09_studio_inspector conserva audio al incorporar el inspector aprobado. Se reprodujo en copia temporal la integración acotada de G09 `339d23a` de tarvoka-3d-pages.yml. 29 modelos con acciones, G09 V32, navegación, inventario y reproducción. **Pendiente de validación** del flujo Pages completo, WebGL, arte y móviles. El visor base sin ensamblar mantiene la geometría histórica de G09. |
| Red y comunidad · `385f7fa`, `64968a5`, `d3bff4c` | **Probado correctamente en laboratorio**. Base `3e8fab7`, backend/postgres, scripts/online, escenas de prueba y herramientas. 17 migraciones, 201 pruebas Python del servidor, 15 SQL y 7 pruebas de concurrencia. Cola de 32 jugadores y ocho trabajadores. Clientes Godot en procesos independientes, reinicio, sesión, turno, abandono, historial, invitación, salas, moderación y descarga. Dos ejecuciones seguidas del servidor con HTTP firmado y PostgreSQL real. Identidad externa y conexiones a Internet **pendientes de validación**. El APK excluye backend, pilotos y escenas de red. Online sigue desactivado. |
| Android · `560b727`, `324ddee` | **Probado correctamente** solo en compilación e inspección estática. Tres APK ARM64, 67 pruebas de herramientas. Verificación de firmas temporales v1–3, ELF y ZIP alineados a 16384, 1655 entradas sin cambios por APK, Main, 50 capítulos, 619 pares compilados y dependencias. 43 temas y 67 efectos idénticos al banco. **Bloqueado** el ensayo real de arranque, rendimiento y ciclo de vida por falta de teléfono y KVM. |

## Iniciativa · 914ceee

El primer bando ganó 50 de 64 sin límite y 32 de 64 con la apertura real de tres órdenes. Se invirtió el inicio con y sin niebla en cada semilla de 426008 a 426023, cuatro mapas por plantilla. Los dos conjuntos tuvieron los mismos ejércitos experimentales simétricos, economía, dos relés y terreno 10×8. Las 128 partidas acabaron por relés y validaron 8673 órdenes y 128 restauraciones intermedias. La ventaja cambia por mapa. Con límite hubo 5, 10, 10 y 7 victorias del primero de 16 partidas por plantilla. En tres mapas fijos, doce partidas adicionales por configuración dieron 12 victorias del primero sin límite y 4 con límite. **Pendiente de validación** con jugadores, mapas grandes y otras modalidades. Se conservan las reglas aprobadas.

Para reproducir desde la raíz, ejecutar con Godot 4.3 y conservar ambas salidas. El comparador falla si faltan variantes, se repite una pareja o se mezclan los controles.

```sh
TARVOKA_SEEDED_FIXTURE=legacy godot --headless --script res://tests/test_economy_seeded_opening.gd > legacy.log 2>&1
godot --headless --script res://tests/test_economy_seeded_opening.gd > current.log 2>&1
python3 tools/qa/compare_economy_openings.py legacy.log current.log
```

## Reproducción breve

En un proyecto importado con Godot 4.3 oficial, ejecutar desde la raíz. El ensayo OpenGL necesita pantalla. Para red se usó Python 3.12, PostgreSQL 17.12 en PATH, psycopg 3.2.3 y backend/postgres/requirements-auth-qa.txt. El lanzador crea un clúster privado con contraseña aleatoria en loopback y lo retira al salir. Sus roles son exclusivos del laboratorio. Las pruebas de cliente HTTP emplean servidores controlados. La composición nativa sí opera con PostgreSQL y Godot.

```sh
python3 tools/run_isolated_godot_qa.py --godot godot --renderer gl_compatibility --timeout 390 tests/test_local_map_battle.gd tests/test_local_map_roster.gd
python3 tools/qa/run_online_native_lab.py --godot godot
python3 tools/qa/check_continuation_evidence.py TARVOKA-905b104-QA.zip TARVOKA-905b104-ARM64-QA.apk
(cd tests && python3 -m unittest test_online_client_framing)
(cd tools/qa && python3 -m unittest test_online_release_gate test_verify_online_merge)
(cd tools && python3 -m unittest test_verify_android_trial test_verify_android_debug_identity test_audit_android_studio_boundary test_prepare_android_16k_apk test_verify_android_native_elf test_prepare_godot43_16k)
```

No invocar los GDScript HTTP de lobby y batalla por separado. Requieren dos argumentos que suministra el lanzador. Una invocación directa falló y ambos pasaron con su servidor. El aviso de autoguardado generó errores de malla en el renderizador nulo. Pasó con OpenGL y `--disable-render-loop`, al igual que los diálogos seguros. La prueba de menú móvil lee el WebP original para contrastar dimensiones. El APK contiene también su textura importada. Las pruebas de framing y de integración aportan otros 7 y 12 casos respectivamente.

## Android y reanudación exacta

El APK compartido `TARVOKA-905b104-ARM64-QA.apk` tiene 165369709 bytes, paquete `com.edwinrodri12.tarvoka.playableqa`, versión 0.1.0 (1), API mínima 21, objetivo 34, OpenGL ES 3, pantalla horizontal y cero permisos declarados. Es una exportación release con clave efímera de laboratorio, separada del identificador normal. No conserva una clave de actualización. Los APK de identidad normal se usaron solo para inspección.

| Variante | SHA-256 del APK firmado |
|---|---|
| debug | `2bfc8d2fab9e0ad176d7822d9a12e1623c885a80541c235a3309cc7efb45c828` |
| release | `6b237acc539d3008339ed8d64a33ddb8ed6ac4fee57cbf5cdd98a7acf33a8d00` |
| TARVOKA QA | `57f5e2120633fb03f03f8970386397809012354d7ac10e0d7e8fe661a2867446` |

La plantilla estándar 4.3 continúa con alineación de 4096. Se sustituyeron únicamente las bibliotecas ARM64 de Godot y libc++ en una copia antes de firmar. Entradas verificadas del repositorio, compilación Godot `77dcf97d8`, NDK 28.1.13356709, adaptación de `45e4134` en tools/prepare_godot43_16k.py. No se recompiló el motor en esta máquina. Los artefactos de Actions pueden caducar. El preparador verifica individualmente los hashes de las bibliotecas de entrada y salida.

| Variante | Ejecución / artefacto | SHA-256 ZIP |
|---|---|---|
| debug | 49084100411 / 16664693809 | `caa1a42b5d26470c4ed990fe955318beff7b160bd0ba245297243f00b9d950c4` |
| release | 49203387370 / 16714606640 | `dd766ed7856e622c46c222d813de838138c88ae83b6ae72344139d82ada59990` |

Para reconstruir, seguir la preparación de atlas y audio del registro anterior en copia limpia. En esa copia usar package/signed=false y para el ensayo cambiar package/unique_name y package/name al identificador aislado y TARVOKA QA. Exportar con la plantilla ARM64 oficial. Con keytool, openssl y Android Build Tools en PATH, pasar el APK sin firmar y el ZIP nativo de su variante. El directorio de salida debe ser nuevo. La firma aleatoria genera otro hash.

```sh
tools/verify_android_16k_lab.sh release build/qa-unsigned.apk release.zip build/trial
python3 tools/verify_android_trial.py TARVOKA-905b104-ARM64-QA.apk --sha256 57f5e2120633fb03f03f8970386397809012354d7ac10e0d7e8fe661a2867446
```

1. Con el APK en primer plano añadir `--serial SERIAL` al segundo comando. Registrar páginas de 4 y 16 KiB, proceso, compatibilidad nativa sin emulación, gestos, área segura, audio, suspensión, guardado y memoria. La verificación ADB es de lectura. No prueba jugabilidad ni descarta por sí sola el modo de compatibilidad.
2. Preparar la ruta Gradle/AAB y el SDK objetivo exigido en la fecha de publicación. Comprobar bibliotecas en los splits, permisos, firma de distribución, licencias, privacidad y ficha. El preset habitual aún genera APK estándar.
3. En escritorio continuar por iniciativa en mapas grandes, advertencias de mapas sin victoria alcanzable y revisión de los modelos pendientes. Reconciliar las ramas artísticas y de audio antes de combinar. Completar el despliegue seguro de identidad, moderación y servicio solo en un entorno autorizado.
