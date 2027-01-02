# TARVOKA · Registro de revisión con Godot 4.3

**Música vigente en la rama de audio** · [Pulso táctico](OST43_PULSO_TACTICO.md) renueva las 43 pistas. Las aprobaciones y pruebas de APK que se citan abajo corresponden a versiones anteriores.

**Reanudación** · [Cambios y verificaciones posteriores a 9e48d96](REVISION_CONTINUA_43.md). El informe siguiente conserva la línea de base. Los dos TSV ya incluyen la continuación.

Rama `integration/qa-playable-43-b24c4c4`. Base examinada `b24c4c41435103534de470ebf3cb578387591f3c`. Revisión jugable de la compilación `a5ee51f110031b57f413bb0bff557370e89beabb`. Esta entrega queda en la rama de integración, sin fusión en main, publicación, compra ni aprobación artística nueva.

El [inventario por elemento](REVISION_TARVOKA_43.tsv) registra las 50 escenas de campaña, 29 entradas del visor, 43 pistas, 67 efectos generados y 12 WAV anteriores. El estado se limita a lo descrito en cada fila. «Probado correctamente» acredita el recorrido o la propiedad examinada en Linux. No acredita el dispositivo, todas las combinaciones ni la calidad comercial. Ningún componente se declara finalizado con calidad comercial.

## Procedencia y coordinación

Se contrastaron la rama principal, ramas remotas, cambios recientes, PR abiertos y los registros de BACKLOG, DESIGN, NEXT_RELEASE y coordinación. Durante la intervención se identificaron trabajos paralelos de audio, Android, modelos, licencias y QA. Antes de reanudar, actualizar referencias remotas y comparar el avance de esos frentes con los hashes siguientes. Mantener la integración en su rama hasta reconciliar las diferencias.

| Cambios | Procedencia y alcance |
|---|---|
| `6f5a0a3`, `9d43882` | Corrección de análisis de A03 del frente #1840 y comparación de la restauración sobre el mismo actor. |
| `58baee3`, `2cb998d`, `74db486` | SaveCodec y SaveStore. Integridad de bytes, protección de archivos ilegibles y recuperación cuando falta el ejército. |
| `755ced6`, `2a73d88`, `3850213` | Aperturas obligatorias, historial narrativo y gestos del mapa de campaña. |
| `9732622`, `f4bd001` | BasicAI, AIInfluence y AIObservation. Compras legales de última oportunidad, pronóstico público y reutilización de visibilidad por decisión. |
| `c9859c5` | Intercambio local de terrenos TV1 con validación. [Contrato del código](MAP_CODES_TV1.md). |
| `fc22c74`, `909e94c` | Inicio, ocho retratos, navegación, confirmación de salida y margen en pantallas con recortes. |
| `3507c1a` | Integración selectiva de `aea98653208e16279b4ba3b8452a6952a6da0892` de audio/ost43-battle-session-routing-20261215. Incluye el trabajo previo de audio, 3D, prólogo, navegación segura y licencias del motor. Se conservaron las correcciones locales de inicio, mapa y escaramuza. Revisar solapamiento con #1838, #1775 y #1839 antes de fusionar. |
| `35f7a05` | Adaptador del visor Bastion y prueba de los 29 roles. |
| `5a3ad25`, `f9da4f1`, `75fd2b8` | Práctica de órdenes, errores visibles al guardar ajustes, nueva partida en español, mapa de historia y ficha de misión. |
| `519d853`, `e658456`, `491d4cf`, `175b9c4`, `4a86237`, `a5ee51f` | Diagnóstico ELF, preparación de audio, separación de herramientas y laboratorio G11, auditoría de dependencias y escenas del APK. |

Los archivos exactos se obtienen con `git diff --name-status b24c4c4..a5ee51f`. Las referencias cortas identifican commits de esta rama. No atribuir el contenido previo de las ramas integradas a una nueva creación.

## Recorrido de pantallas

Ejecución nativa con Godot 4.3 estable oficial 77dcf97d8, X11 virtual y OpenGL Compatibility sobre Mesa llvmpipe. Hay 25 capturas de interfaz de 1280 × 720. El recorrido combina señal de botón, apertura directa de paneles, eventos de puntero y toques sintéticos. La presencia de una captura no certifica todos los botones de esa pantalla. Las pruebas de reglas, guardado y UI anteriores a la integración de audio se indican como iniciales.

| Pantalla o función | Estado | Evidencia y límite |
|---|---|---|
| Arranque y presentación | Pendiente de validación | Main.tscn, iconos y entrada a inicio en Godot. Faltan arranque en frío, presentación e interrupciones de Android. |
| Inicio, continuar y salir | Probado correctamente | HomeMenu, test_home_touch_layout. Seis tamaños, 54 pulsaciones, 12 cancelaciones, salida repetida y señal caducada. Se corrigió el desbordamiento al aplicar márgenes. Salir se comprobó hasta la cancelación. |
| Historia, actos y fichas | Probado correctamente | StoryCampaignMap, StoryChapterMenu y test_story_map_touch. 200 pulsaciones de puntero, cuatro tamaños y cinco actos. Objetivo visible antes del relato y desplazamiento reiniciado. Nodos de 48 px lógicos con trazado alternativo en superficies pequeñas. |
| Prólogo | Probado correctamente | test_campaign_prologue y test_ost43_prologue_route_races. Cuatro formatos, reproducción, pausa, repetición, omisión y reapertura. |
| Escaramuza, reglas, mapa y facciones | Probado correctamente | SkirmishSetup, SkirmishMapCode, test_skirmish_map_code. 180 ciclos TV1, corrupción, semilla y mapa real, confirmación. Prueba de portapapeles X11. test_seeded_map_ui y test_official_brand_menus. Falta portapapeles Android. |
| Partidas guardadas y carga | Probado correctamente | SavedMatchesMenu, test_saved_matches_landscape inicial, menú vacío y partidas recuperables. Pruebas del almacén indicadas abajo. |
| Ajustes, pantalla y rendimiento | Probado correctamente | SettingsHomeScreen y Main. test_display_preferences y test_display_preferences_invalid_version. Cambio, reinicio, escritura imposible y recuperación. La interfaz avisa si un cambio solo dura la sesión. |
| Controles y tutorial | Probado correctamente | OrderPractice y test_order_practice. Tablero real aislado en Puentes de la Cuenca, interrupción, selección, casilla inválida, cancelación, orden repetida, doble toque y liberación al salir. Sin IA ni autoguardado. Solo enseña movimiento. |
| Información y sonido | Probado correctamente | Capturas de las cinco pestañas. test_audio_settings_safe_area_composition comprobó 28 controles, borrador, aplicación única y reversión al fallar. |
| Créditos y licencias | Pendiente de validación | Cuatro pestañas y avisos sin conexión. test_engine_legal_notices valida el texto de licencias del motor. Quedan autoría, créditos definitivos, revisión de terceros y privacidad. |
| Arsenal | Pendiente de validación | test_landscape_arsenal_ui inicial y captura posterior. Ocho colores, cuatro poses y nueve orientaciones en el alcance de esa prueba. Falta revisar cada combinación con el visor actual. |
| Batalla clásica, compacta, 3D, radar y mando | Probado correctamente | Capturas en Main, test_3d_multiturn_hotseat y test_mobile_safe_hud_geometry. Turnos locales de ambos bandos, niebla propia, cambio de vista, cámara, cancelación y controles del HUD. |
| Ejército, fábricas y producción | Probado correctamente | Pruebas iniciales test_army_production_landscape y test_modern_production. Desplazamiento de 35 unidades, 32 roles, seis instalaciones, cuatro mapas, fondos y ocupación. |
| Pausa, diálogos y regreso | Pendiente de validación | Cinco ventanas integradas, ocho menús y HUD con márgenes simulados. test_mobile_safe_embedded_dialogs y test_mobile_safe_menu_content. Falta ciclo físico de Android y teclado virtual. |
| Victoria, derrota, resultados y estadísticas | Pendiente de validación | test_full_battle_results y test_postbattle_results iniciales, test_ost43_battle_session_routing y finales de campaña. Falta inspección visual de cada variante. |
| Online | Bloqueado | Botón deshabilitado. No se acreditó servidor, sincronización, reconexión, abandono ni validación remota de turnos. El modo local intercambia el dispositivo. |
| Comunidad | Implementado | TV1 comparte únicamente el terreno generado con su semilla, tamaño y bioma. Las reglas y los bandos quedan locales. No existe evidencia de catálogo remoto, cuentas o moderación. |
| Accesibilidad y traducciones | Pendiente de revisión | Se adaptaron controles y textos concretos en español. Faltan escalado tipográfico, contraste sistemático, alternativas sin color y localización completa. |

## Sistemas y recursos

| Alcance | Estado | Resultado y validación restante |
|---|---|---|
| Movimiento, alcance, daño, defensa, turnos, terreno y contraataque | Probado correctamente | Pruebas iniciales test_rules, combat, turns, move_actions, battle_actions, move_then_attack, domain_movement, counterfire_doctrine y terrain_tactics. Se comprobó también el pronóstico público frente a la sesión. Falta el barrido de todas las combinaciones. |
| Niebla y observaciones | Probado correctamente | test_visibility con 144 proyecciones y 36 rechazos de colecciones inválidas. test_ai_observation_stock, test_fog_ai y test_fog_self_play. Una decisión no reutiliza información de otra. |
| Economía, suministros y combustible | Probado correctamente | test_urban_economy y test_consumables_supply_return. La prueba inicial de estrés logístico registró 292 acciones en cuatro partidas. test_economy_self_play completó 24, con 1 470 acciones reproducidas, 196 compras y 81 capturas. |
| Campamentos, servicios y construcción | Probado correctamente | test_camp_rules, camp_tactics_core, camp_services, camp_combat y camp_ai. Se verificaron costes, emplazamiento, reparación sanitaria, servicios, daño, destrucción, información oculta y guardado dentro de estas reglas. |
| IA y finales | Probado correctamente | test_ai_self_play completó 12 partidas. test_relay_ai_self_play terminó 24, cinco por objetivo. test_fog_self_play completó 12 sin acciones ocultas ilegales. test_combined_arms_self_play cubrió 12 partidas emparejadas y test_modern_coastal_self_play ejercitó la costa. Son baterías separadas. |
| Equilibrio de iniciativa | Revisado con defectos | El primer jugador ganó 23 de 24 en la muestra económica. En test_economy_initiative_isolation se jugaron 12 partidas por variante con ejércitos iguales. Ganó 11 en legacy, 10 en round_scoring, 10 en opening_only y 10 en elimination. Todas terminaron. No extrapolar estos datos a partidas humanas. No se cambiaron las reglas de iniciativa. |
| Rendimiento de IA | Probado correctamente | 48 decisiones emparejadas conservaron la orden. Medianas locales en microsegundos antes y después, con 16 muestras por tamaño. 10×8 de 6036,5 a 4191. 24×18 de 9328 a 7919,5. 40×30 de 13523 a 12744. Son mediciones iniciales de CPU Linux. |
| Transporte, altura, clima, habilidades, efectos, hundimiento y animaciones | Pendiente de validación | Pruebas parciales de transporte C11, desembarco C15 y C20, terreno C16, visibilidad y rutas navales. test_weather_battles inicial y test_mobile_visual_performance verificaron reglas y estado. Faltan todas las combinaciones, sincronía audiovisual, daños, tormentas y hundimiento por modelo. |
| Integridad de guardado | Probado correctamente | Pruebas iniciales de SaveStore y SaveCodec. 40 combinaciones de recuperación, 12 comprobaciones de preparación, NUL, BOM, archivos ilegibles, plantillas vacías y guardados manuales. 256 ciclos legales de plantilla y 2304 campos inválidos. Se protege el original hasta comprobar los bytes escritos. |
| Interrupciones y reanudación | Probado correctamente | Pruebas iniciales de autoguardado, reinicio con errores reales de escritura, 12 fases interrumpidas de IA, rechazo de carga e independencia del archivo manual. test_save_recovery se repitió después de la integración. |
| Campaña e historial | Probado correctamente | test_campaign_operations y test_campaign_narrative_ledger iniciales. Recuperación de aperturas ausentes en C25, C29, C30, C41, C49 y C50. Rutas de victoria y derrota C30–C50. test_ost43_all_campaign_routes abrió 50 escenas y comprobó 21 rutas con plazos. El inventario distingue las pruebas de juego de la entrada musical. |
| Historia y dificultad | Pendiente de validación | Se conservaron el guion, los desbloqueos y los finales existentes. Falta revisión editorial de cada diálogo, progresión con jugadores y accesibilidad de cada objetivo. |
| Visor, Bastión y G16 | Pendiente de validación | test_studio_model_inventory alternó 29 modelos con geometría visible y transformaciones finitas. Se unificaron dos botones que enviaban g16_damage_0. G16 quedó con 25 acciones únicas. Bastión presentó 859 mallas y 17 controles. Destructor, antiaéreo móvil y patrullero carecen de acciones dedicadas en el panel general. Faltan variantes, otros selectores y animaciones completas. |
| A03 y edificios | Probado correctamente | A03 inicial con 27 variantes, 28 fotogramas GL, restauración y 856 comprobaciones de reproducción. Campamentos en OpenGL tras la integración, defensa 33 imágenes, puesto médico 35, reconocimiento 32 y suministros 18. Se verificaron las propiedades de cada prueba. Queda revisión estética individual. |
| Música y mezcla | Probado correctamente | Catálogo OST43 con hashes, formato, tiempos, reproducción, bucles y finales naturales. test_ost43_native_mix, lifecycle, mix_stress, playback_catalog, battle_session_routing y prologue_route_races. Cuatro controles de volumen, silencio, siete ráfagas y tres suspensiones durante fundidos. Prueba digital del mezclador con salida Dummy. |
| Arte musical y derechos | Pendiente de validación | Dos aprobaciones documentadas de Estandarte de acero V3. Quedan 41 pistas con aprobación artística sin documentar. Ver docs/OST43_ARTISTIC_REVIEW_STATUS.tsv y el informe de tools/music/audit_ost43_artistic_review.py. No se emitió nueva licencia ni autorización de distribución. |
| Audio nativo | Probado correctamente | test_sfx_unified_actual_main completó 47 comprobaciones. Se generaron y contrastaron 67 recursos PCM, 18 bucles y 3 352 912 bytes. Deben probarse en altavoz y auriculares Android. |

## Compilación Android local

**Estado de la exportación de depuración · Probado correctamente**. Paquete `com.edwinrodri12.tarvoka`, versión 0.1.0, código 1, ARM64, orientación horizontal, SDK mínimo 21 y objetivo 34. Exportación de Godot 4.3 con las herramientas Android disponibles en Debian. Godot avisó de la selección de esas herramientas por falta de una versión numerada que coincidiera con el SDK objetivo. Se comprobó el manifiesto final con aapt. No se detectaron permisos solicitados en su listado.

- APK de 116 592 994 bytes. SHA-256 `10e440ee50c39fb2bda646d2c61e574d55db64af011028fb8df17f1ba7715728`.
- Firma temporal de depuración v1, v2 y v3 verificada frente al certificado preparado. No sirve como clave comercial. Verificación de ZIP, recursos del icono en seis densidades, 12 PNG, nueve sedes, ocho módulos M04/M08 y contrato A03.
- Se importó un archivo limpio de Git, se generó el atlas de 32 roles × 4 poses y se horneó el banco de efectos. Los siguientes ciclos reutilizaron la caché de importación sin cambios en los recursos y cotejaron el contenido con el archivo Git de cada revisión. Se repitieron importación, exportación y validaciones.
- En la última revisión se comprobaron 1541 recursos, Main y las 50 rutas con sus escenas compiladas, 613 pares de script y redirección y las referencias literales a scripts. Se retiraron nueve auxiliares del visor, dos informes y el laboratorio G11. Se preservaron los siete módulos con «Studio» que cargan las unidades y el terreno. Se comprobó la transformación del preset independiente de G11. Falta exportar y ejecutar ese laboratorio por separado.
- Los 43 másteres OGG suman 3992,864 s y 78 513 394 bytes antes de importar. La comprobación del APK comparó cada recurso importado, los enlaces y los efectos con los originales. Las ocho pruebas Python de límites de empaquetado pasaron. El flujo .github/workflows/android-debug-apk.yml incorpora estas comprobaciones y el horneado. La ejecución local no certifica una corrida de GitHub Actions.

**Estado de distribución · Bloqueado**. La opción `--require-16k` devuelve error. Los segmentos PT_LOAD de libgodot_android.so y libc++_shared.so tienen alineación mínima de 4096 bytes. Hace falta una plantilla compatible y una nueva verificación de ambas bibliotecas y del ZIP. Revisar también el SDK objetivo vigente, AAB, arte adaptativo definitivo, firma comercial y requisitos de la tienda. No se generó AAB de publicación ni se distribuyó la aplicación.

**Estado de dispositivos · Bloqueado**. Sin Android conectado ni KVM disponible para la prueba física o acelerada. Pendientes FPS, memoria, batería, temperatura, cámara, recortes físicos, botones del sistema, audio, cierre por el sistema, recuperación y actualización conservando datos. El perfil de batería y los márgenes se ejercitaron en escritorio. No se ofrece una cifra de rendimiento Android.

## Reproducción y registro de incidencias

Usar un directorio de trabajo limpio y un perfil temporal por prueba. No borrar el directorio user:// del jugador. Para Godot 4.3, el orden de preparación que se ejecutó fue el siguiente.

```bash
godot --headless --script res://tools/export_unit_atlas.gd
godot --headless --script res://tools/bake_sfx_bank.gd
godot --headless --editor --import --quit
python3 tools/run_isolated_godot_qa.py --godot godot --timeout 180 tests/test_ai_self_play.gd tests/test_save_recovery.gd
python3 tools/run_isolated_godot_qa.py --godot godot --renderer gl_compatibility --timeout 390 tests/test_order_practice.gd tests/test_story_map_touch.gd
python3 tools/test_audit_android_studio_boundary.py
mkdir -p build
godot --headless --export-debug Android build/TARVOKA-debug.apk
python3 tools/audit_android_studio_boundary.py build/TARVOKA-debug.apk --apk --project . --require-m04-motion
python3 tools/music/verify_ost43.py --apk build/TARVOKA-debug.apk --receipt build/music.json
python3 tools/audit_sfx_pack.py --generated assets/generated/sfx_pcm_v32 --apk build/TARVOKA-debug.apk --reference docs/sfx_pcm_v32_reference.json --output build/sfx.json
python3 tools/verify_android_native_elf.py build/TARVOKA-debug.apk --require-16k
```

El último comando debe permanecer en rojo mientras exista el bloqueo. Las pruebas que exigen procedencia de audio necesitan además TARVOKA_QA_SOURCE con el SHA completo y TARVOKA_QA_ORIGINAL_OST=1. Para repetir el ensayo de iniciativa asignar TARVOKA_INITIATIVE_FIXTURE por separado a legacy, round_scoring, opening_only y elimination.

- Revisar los registros aunque el proceso devuelva cero. Una aserción de tamaño falló en el menú de inicio con márgenes. Una vez corregida, las ocho pantallas pasaron la geometría y las transiciones.
- En tres pruebas que cambian el directorio de datos apareció un error de caché de sombreadores de GLES3 durante el dibujo. La repetición con OpenGL y `--disable-render-loop` confirmó la geometría sin ese error. Las capturas de interfaz se tomaron por separado con el dibujo activo.
- Dos pruebas de reinicio de música bajo renderizado por software concurrente superaron la ventana de dos segundos. Pasaron en modo headless y con OpenGL sin bucle de dibujo. Falta repetir con GPU física antes de cerrar la temporización.
- La prueba 3D local y las pruebas de campamentos requieren dibujo activo. Se descartaron las ejecuciones con mallas nulas del renderizador Dummy o capturas vacías sin dibujo y se repitieron con OpenGL real. Los datos de esas ejecuciones descartadas no constituyen evidencia de aprobación.

## Evidencias y punto de reanudación

El [índice de pruebas](REVISION_PRUEBAS_43.tsv) contiene 107 resultados favorables seleccionados, 30 de la fase inicial y 77 del proceso de integración. Se cuenta una fila por script y variante, con el último mensaje de comprobación y la huella del registro. Una repetición de la misma variante sustituye al resultado previo en el índice. Las incidencias y los motivos de repetición se describen arriba. No se ejecutó toda la colección de pruebas del repositorio.

La batería jugable de Godot cubrió los 50 capítulos mediante 30 scripts. Para C01 se ejecutó test_playable_campaign_ui, para C02–C29 se usaron las pruebas individuales y para C30–C50 se ejecutó test_playable_campaign_operations. En este último recorrido se cargó cada escena, se reabrió después de dos órdenes y se comprobó la victoria contra el archivo. El estado acumulado mostró 50 capítulos completados, 23 familias y nueve perfiles. Se revisaron las capturas de los 21 cierres. El acceso a las misiones se preparó mediante recorridos automatizados. Queda pendiente una campaña manual continua en móvil.

La evidencia de trabajo se conserva aparte de los recursos del juego. Incluye 25 capturas de interfaz, 21 finales de operación, 118 vistas de campamentos, 28 fotogramas de la validación inicial de A03, registros de prueba, lista de archivos y recibos locales de Android. Se omitieron el APK, las claves y el perfil de usuario. Los archivos originales de producción musical conservan su formato, incluidos los campos de fecha vacíos del TSV de aprobación.

1. Reanudar desde esta rama. Consultar `git fetch origin`, `git status --short --branch`, `git log --oneline b24c4c4..HEAD` y las diferencias respecto a origin/main antes de combinar trabajo simultáneo.
2. Primer bloqueo de distribución reproducible en `tools/verify_android_native_elf.py`. Validar una plantilla Godot compatible con páginas de 16 KiB, rehacer el APK y repetir exactamente la comprobación estricta sin desactivarla. Conservar el motor acordado salvo decisión explícita de migración.
3. En paralelo, contrastar la ventaja de iniciativa en más mapas, partidas humanas y configuraciones con reglas aprobadas. Los cuatro conjuntos de resultados en Pruebas/economy_initiative_isolation@*.log conservan los hashes de cada partida. Evitar ajustar valores basándose solo en esta muestra.
4. Revisar en teléfono los casos de NEXT_RELEASE, en particular el inicio, gestos interrumpidos, mapas grandes, cambios de vista, reanudación y audio. En escritorio, seguir por las variantes sin acción dedicada del visor, el retorno desde los finales de misión y el contraste de texto en escenas nocturnas.
5. Mantener como pendientes la aprobación artística de los 41 temas, los permisos y licencias de distribución, los materiales para tienda, la validación del servicio multijugador real y el catálogo comunitario. La preparación de una tienda o de un servicio público no se hizo en esta ejecución.
