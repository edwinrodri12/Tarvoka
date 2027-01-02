# TARVOKA · Segunda ronda Android

**Inicio para Claude Code** · [Instrucciones](../CLAUDE.md) · [Orden #1857](https://github.com/edwinrodri12/Tarvoka/issues/1857) · [APK de referencia](https://github.com/edwinrodri12/Tarvoka/releases/tag/qa-fa9af2d) · [Historial técnico](REVISION_1857.md) · [Matriz](REVISION_TARVOKA_43.tsv) · [41 pruebas previas](REVISION_PRUEBAS_1857.tsv)

[Prompt para copiar en Claude Code](PROMPT_CLAUDE.md)

## Integración posterior

[Estado consolidado de la rama jugable](CIERRE_INTEGRACION_43.md). Incluye la captura por puntos, las reglas de Evolución, el avance del muelle, el catálogo, la IA y las pruebas de reconstrucción del mapa. Los APK citados abajo son anteriores.

## Punto de partida

La APK pública de QA se construyó desde `fa9af2d`. La rama de integración llegó a `f29bddb` con los validadores, el visor y documentación. Al revisar, main seguía en `b24c4c4`. Comprobar de nuevo antes de trabajar. El informe de Edwin corresponde a esta ronda, sin confirmación del hash instalado, teléfono, perfil gráfico ni FPS exactos. No descartar sus observaciones por resultados en escritorio.

Hay documentación en GitHub, pero los binarios del visor, capturas, registros locales y dependencias generadas no están todos versionados. No depender de rutas de otra máquina. El [registro de QA](REVISION_CONTINUA_43.md) describe la entrega anterior. No usar su APK como última referencia. La publicación de QA no certifica Google Play ni el juego completo.

## Orden de ejecución y reparto

| ID | Prioridad y estado inicial | Resultado exigido |
|---|---|---|
| F1 | P0 · reproducido | Mover fuera de visión con las mismas reglas físicas |
| F2 | P0 · ausencia comprobada, regla solicitada | Visión de edificios propios sin filtraciones |
| R1 | P0 · reportado en Android | Selección fluida y movimiento sin congelación |
| R2 | P0 · reportado en Android | Recorrido visible y orientación coherente |
| U1 | P0 · reportado en Android | Comprar e inspeccionar con información táctica inequívoca |
| U2 | P0 · reportado en Android | Menús y confirmaciones legibles y seguros |
| A1 | P0 · reproducido en atlas | Diferenciar roles en todas las superficies |
| A2 | P1 · posible regresión | Recuperar el acabado de biomas con evidencia visual |
| D1 | P1 · propuesta de Edwin | Evaluar unificación aérea sin romper partidas |
| C1 | P1 · abierto | Integración, campaña, IA, comunidad y distribución |

**Mayor rendimiento esperado de Claude** en trazado de reglas compartidas, pruebas de regresión, revisión de dependencias y refactorización de UI por componentes. Dejar la medición física al entorno Android y la aprobación estética a revisión visual con referencias. No asumir que una suscripción concede acceso a GitHub, shell, CI o dispositivos. Si se divide el trabajo, F1/F2 comparten motor, R1/R2 comparten presentación y U1/U2 comparten interfaz. Evitar ramas simultáneas sobre los mismos archivos.

## F1 · Niebla y movilidad

Edwin confirma que la niebla no debe recortar la movilidad. Se reprodujo en Godot 4.3 sobre tablero llano 10×8 con A07 en (1,3), alcance de movimiento 8, visión 5, destino vacío (7,3), rival lejano. Sin niebla funcionan resaltado, orden 3D y motor. Con niebla los tres rechazan el destino. El prototipo imponía ese límite deliberadamente para evitar revelar ocupación.

```sh
godot --headless --script tools/qa/probe_fog_orders.gd
godot --headless --script tools/qa/probe_fog_orders.gd -- --require-fixed
```

Las suites previas test_visibility y test_domain_mobility_matrix pasaron en perfiles aislados al preparar el relevo. No cubren el criterio nuevo. Antes de corregir, el segundo comando devuelve 1 y dos casos abiertos. El primero es diagnóstico. Exigir código 0, marcador PASS y ausencia de errores después de F1 y F2. Añadir pruebas formales independientes.

- Revisar `scripts/core/BattleSession.gd::move`, `TacticalHints.gd::_unit_hints`, `MoveActions.gd::movement_field`, `Rules.gd::reachable` y `scripts/ui/Battle3DOrders.gd::legal_intent`. Comprobar también TouchBoard, IA, alcance combinado, servidor y órdenes pendientes. Hay filtros independientes en motor, ayudas y 3D.
- Separar los destinos potenciales basados en información pública de la resolución con estado real. No basta borrar tres filtros. No consultar el mapa privado para dibujar costes, rutas o diferencias que delaten terreno, enemigos o minas desconocidos. Marcar rutas inciertas y respetar los costes reales al resolver. Mantener ataques y contraataques sujetos a visibilidad.
- En mapas equivalentes sin contacto, exigir mismo destino, gasto, combustible y posición final con niebla activada o no. Probar tierra, aire sobre superficie ocupada, mar, carreteras, nieve, montañas, niebla explorada y desconocida, trayectos con giros, guardado y recarga.
- Con ocupante oculto probar dos estados indistinguibles para el jugador. Previsualización idéntica, sin mostrar identidad ni permitir sondeos gratuitos repetitivos. Nunca atravesar ni apilar ocupantes incompatibles. Si no existe regla de contacto aprobada, aislar esa decisión y documentar alternativas y efectos en coste y turno antes de cambiarla. Resolver una vez y animar solo el resultado autorizado.
- Revisar expectativas antiguas en `test_visibility`, `test_fog_ui`, `test_fog_ai`, `test_domain_mobility_matrix`, `test_fog_self_play` y `test_battle_public_motion`. Sustituir solo la expectativa de alcance visual que cambió. Conservar ocultación, integridad y autoridad.

## F2 · Visión propia

El mismo diagnóstico detecta que la ciudad aliada en (2,1) y el vecino (3,1) quedan ocultos sin tropas próximas. `scripts/core/Visibility.gd::visible_cells` suma unidades y campamentos de reconocimiento. El retorno temprano sin campamentos también afecta a cualquier código añadido detrás.

- Incorporar sitios válidos de `economy.sites` al cálculo compartido. El propietario obtiene visión local incluso sin guarnición. Probar radio Manhattan 1 como hipótesis configurable, incluido el centro. Radio final y posibles diferencias entre tipos pendientes de balance. Mantener la línea de visión y la función especial de reconocimiento. No equiparar automáticamente relés y campamentos a edificios económicos.
- Recalcular al capturar, perder, cargar o cambiar de jugador. Quitar visión concedida por el dueño anterior, conservar memoria explorada y otras fuentes superpuestas. No revelar propiedad actual, daño, producción ni unidades a quien perdió visión. Comprobar ambos lados, neutral, bordes, sitios inválidos, niebla desactivada, radar, 2D, 3D, IA y filtrado de red. Probar F1 sin edificios para que F2 no enmascare el defecto.

## R1 y R2 · Rendimiento y orientación

Edwin observa caída fuerte de FPS al seleccionar, bloqueo de hasta un segundo al mover, desaparición del recorrido y unidades apuntando siempre igual. No hay medición física que identifique la causa.

1. Registrar desde el toque hasta el primer cuadro presentado, confirmación, inicio y fin de animación. Medir p50, p95, máximo, cuadros por recorrido, creaciones de mallas, llamadas a Terrain.build y memoria. Comparar primer toque y 30 selecciones repetidas, 10×8 y 40×30, perfiles ahorro, normal y alto, mismo mapa y cámara. Conservar modelo de dispositivo, motor, resolución y semilla. Objetivos de trabajo propuestos a 30 FPS, p95 de cuadro ≤33,3 ms y sin bloqueo ≥100 ms al seleccionar o mover con escena caliente. Documentar desviaciones.
2. Perfilar `Main.gd`, `Battle3DMapView.gd::sync_live_battle`, `_refresh_from_board`, `open_from_state`, `BattleTerrain3D.gd`, cálculo de ayudas y construcción de ficha. Existe una ruta que libera y reconstruye la escena. Medir cuándo se usa. Una selección sin cambio de mundo debe actualizar indicadores y ficha sin reconstruir terreno o todas las unidades. Invalidar por cambios reales, incluidos visibilidad y perspectiva.
3. Revisar `TouchBoard.gd::_process`, `motion_effects`, `unit_headings`, `BattleRouteMotion.gd`, `BattlePublicMotion3D.gd` e `IsoRenderer.gd`. Comprobar si el tiempo de reconstrucción consume el efecto antes de presentarlo. Reproducir con un cuadro largo controlado. Mantener la lógica determinista separada del reloj visual y evitar acciones dobles.
4. Verificar fotogramas reales de inicio, dos intermedios y llegada. Girar hacia cada segmento y objetivo según eje local, conservar el último rumbo al detenerse y al reconstruir escena. Definir orientación inicial por despliegue. No girar el mundo al rotar la cámara. Separar casco y torreta cuando proceda. Cubrir humano, IA, red, interrupciones, zoom, pausa, ataque inmediato, niebla y controladores navales y aéreos específicos. No sumar un segundo controlador.
5. Reutilizar `test_3d_multiturn_hotseat`, `test_battle_camera_continuity`, `test_live_battle_four_biomes_v20`, `test_battle_public_motion`. Simular pasos manualmente no demuestra que el usuario viera la animación. Revisar #1856 antes de duplicar instrumentación.

## U1 · Compra, comparación y ficha al tocar

Una fuente de datos compartida para `CommandMenu`, `UnitComparisonView`, `UnitDossierData`, `UnitDossierView`, `UnitDetailPanel`, `ImmersiveBattleHud` y `ArsenalHomeScreen`. Separar perfil base, situación actual y datos públicos del enemigo. Consultar `ModernArsenal`, `UnitRoles`, `Domains.can_attack`, reglas de combate y economía. No inventar vulnerabilidades, transporte ni daño de área por el aspecto o por una nota histórica.

- Primera vista sin desplazamiento en paisaje. Nombre, retrato inequívoco, función en una línea, coste y saldo al comprar o PV y acciones al inspeccionar. Mostrar movilidad y dominio propios, alcance mínimo y máximo, objetivos permitidos y restricciones. Mostrar «Sin armas» si corresponde. Usar texto e icono, sin depender solo del color.
- Distinguir «se mueve por» de «puede atacar». Tierra, aire y mar son dominios. Infantería y blindados son subtipos terrestres. Distinguir permiso de atacar de eficacia según las reglas. Ejemplo comprobable del A07 en el catálogo moderno, coste base 1000, vuelo 8, visión 5, ataque 1–2 contra aire y tierra, no naval. A01 es reconocimiento sin armas. A02 es consumible contra tierra.
- Segunda vista con fortalezas y debilidades justificadas, visión, combustible, munición, terreno, coste real y motivo de bloqueo. Diagrama de alcance con zona mínima, área de impacto si existe y movimiento diferenciados. Un ataque a distancia no implica daño en área. Comparación A/B conservando selección, posición de lista y disponibilidad al cambiar dinero o turno.
- Validar 32 roles y ocho paletas frente al motor, con cero mutaciones al consultar. Confirmar compra solo una vez. Probar cambio rápido de unidad y enemigo oculto sin revelar reservas ni órdenes. Suites `test_army_production_landscape`, `test_domain_targeting`, `test_dossier_comparison`, `test_landscape_arsenal_ui`, `test_enemy_inspection_ui`.

## U2 · Menús y ventanas emergentes

Crear inventario de entradas, controles, estados, salidas y capturas antes/después. Empezar por confirmaciones de nueva partida, sobreescribir, cargar, reiniciar, abandonar, fin de turno y compra. Revisar `Main.gd`, `GameUiTheme.gd`, `MenuSafeLayout.gd` y todos los usos de ConfirmationDialog, AcceptDialog, Popup y modales personalizados. Ver #1848 y #1853.

- Unificar fondo, bordes, tipografía, contraste, márgenes, foco, botón principal y cancelación. Expresar consecuencia y acción concreta, por ejemplo «Reemplazar autoguardado» y «Cancelar». No cambiar el estado al abrir o cancelar. Atrás cierra una sola capa y restaura foco. Bloquear toques a través del diálogo, doble aceptación y confirmaciones obsoletas.
- Recorrer inicio, modos, facciones, mapas, editor, campaña, tutorial, Arsenal, HUD, compra, pausa, ajustes, guardados, resultados, comunidad, multijugador y créditos. Marcar funciones ausentes o inaccesibles expresamente. Comprobar áreas seguras, texto largo, gesto Atrás, reanudación, controles táctiles y scroll sin anidación conflictiva. Capturas en 960×540, 1280×720 y 20:9, con prueba de estrés de 640×300. Suites `test_mobile_safe_embedded_dialogs`, `test_home_touch_layout`, `test_landscape_arsenal_ui`.

## A1 · Identidades repetidas

Ejecutar `python3 tools/qa/probe_catalog_duplicates.py` con Pillow. En los PNG de fa9af2d hay seis pares con como máximo un píxel de 16 384 distinto por encima de 8/255 en cada paleta. Baluarte y tanque coinciden exactamente en las ocho. El análisis compara píxeles, no certifica la calidad ni detecta todos los parecidos.

| Roles afectados | Hipótesis que verificar en batalla y compra |
|---|---|
| bulwark / tank | Familia tank |
| artillery / spg / mlrs | Tres pares de la familia mlrs |
| apc / ifv | Familia apc |
| mobile_aa / sam | Familia mobile_aa |

Auditar también scout, infantería, talleres de blindados y artillería. Seguir `BattleTerrain3D.tactical_art_role` → `ModelCatalog3D` → `tools/bake_model_catalog.gd` → `UnitArtIcon`. Comprobar roles lógicos, modelos, variantes, índice, región de atlas y caché por facción. Buscar primero modelos aprobados en ramas y visor. Si no existe arte propio, registrar la carencia. Exigir silueta y equipamiento reconocibles en tamaño de lista. Un cambio de color o unos píxeles no resuelven el defecto. Preservar claves de guardado, LOD y un único visor. Regenerar atlas, reimportar y probar `test_arsenal_model_catalog` y `tools/verify_catalog_apk.py` contra el APK final.

## A2 · Biomas

Edwin recuerda un acabado superior. Recuperar referencias aprobadas desde historial y [V21](WEATHER_BIOMES_V21.md). No asumir que una captura del estudio corresponde al perfil móvil. Comparar misma semilla, zoom, cámara, luz y clima en templado, invierno, cañón, costa, desierto y urbano. Cruzar vista previa, batalla 2D/3D, carga de partida y exportación. Revisar visual_biome, materiales importados, vegetación, sombras, relieve, nivel de detalle, ahorro y cambios de perfil. Examinar #1850, `test_weather_3d_v21` y `test_live_battle_four_biomes_v20`. Exigir comparativas visuales y coste por cuadro. No bajar calidad global para disimular R1.

## D1 · Propuesta de simplificación aérea

Edwin propone prescindir del centro de drones. Hoy A01–A03 usan `drone_center` y A04–A08 usan `airbase`. Comparar mantener dos productores frente a unificar las ocho unidades en la base aérea. Medir capacidad por turno, ingresos, coste de oportunidad, control territorial y equilibrio de ambos bandos en mapas con y sin aeródromo. Diseñar migración reversible para campañas, mapas TV1, editor, guardados, IA, tutorial, logística, red y versiones anteriores. Conservar temporalmente el identificador histórico. No retirar edificios ni modificar producción en la rama de integración hasta que Edwin confirme el cambio de regla.

## C1 · Cierre integral pendiente

- Revisar diferencias reales con la rama base antes de reutilizar PR. Priorizar #1854 y #1853 para integridad de guardados, #1856 para rendimiento, #1852, #1851, #1849 y #1847 para arte, #1850 para clima y #1848 para UX. Parte de #1851 y #1855 ya se integró selectivamente. Registrar SHA, archivos, solapamiento, prueba y resolución. No fusionar en bloque.
- Probar campaña C01–C50 de principio a fin, reintento, narrativa, desbloqueos y desenlaces. Completar auditoría de combate, IA, poderes, transporte, suministros, victoria y balance en mapas grandes. Consultar #528, #534 y #519. Contrastar notas del catálogo con capacidades reales. Revisar tiempos y mezcla de audio en dispositivo.
- Red y comunidad tienen pruebas de laboratorio previas. Faltan conexión pública real, reconexión, validación de órdenes, abandono, identidad, moderación y mapas. No presentar servicios sin despliegue como disponibles.
- Android físico ARM64 con páginas de 4 y 16 KiB, calidad y ahorro, suspensión, térmicas, batería, memoria, guardados y actualización. Repetir CI de dossier y AAB completo con los validadores actuales. Verificar SDK exigido al publicar, permisos, firma permanente, icono, accesibilidad, idiomas, licencias, privacidad y distribución. El APK de QA usa firma desechable y no garantiza actualización sobre otra QA.

## Ejecución y relevo

```sh
git fetch origin
git status -sb
git log -3 --oneline
godot --version
godot --headless --editor --import --quit
godot --headless --script tools/qa/probe_fog_orders.gd
python3 tools/qa/probe_catalog_duplicates.py
python3 tools/run_isolated_godot_qa.py --godot godot tests/test_visibility.gd tests/test_domain_mobility_matrix.gd
# Con pantalla OpenGL disponible
python3 tools/run_isolated_godot_qa.py --godot godot --renderer gl_compatibility --timeout 390 tests/test_battle_public_motion.gd tests/test_3d_multiturn_hotseat.gd
```

Usar un clon limpio o perfil aislado. Comprobar dependencias de audio y arte generadas antes de exportar. No dar por buena una ejecución con errores del motor aunque devuelva 0. Actualizar este registro sin borrar evidencia histórica.

| ID | Estado | Evidencia | Siguiente paso |
|---|---|---|---|
| F1/F2 | Implementado en `claude/f1-f2-fog-mobility`, verificado con Godot 4.3 oficial, pendiente Android | [F1_F2_NIEBLA.md](F1_F2_NIEBLA.md). Probe `--require-fixed` código 0 y `test_fog_mobility_f1_f2` 1164 comprobaciones; banco P0-10 adaptado y aprobado en 4.3 (72 muestras, 6 resúmenes de estado exactos) | Aprobar `CONTACT_POLICY` y `SITE_VISION_RADIUS`, animar la ruta interrumpida en R2 |
| A1 | Diagnóstico confirmado, falta arte aprobado | `tools/qa/probe_catalog_duplicates.gd` (Godot, sin Pillow) confirma 6 pares: los alias de `tactical_art_role` ([A1_IDENTIDADES.md](A1_IDENTIDADES.md)) | Decisión sobre G14 y arte propio para baluarte, G08, lanzador y G10 |
| R1 | Mejorado en `claude/f1-f2-fog-mobility`, pruebas aprobadas en Godot 4.3, pendiente Android | [R1_R2_RENDIMIENTO.md](R1_R2_RENDIMIENTO.md). Memo de alcances (selección p50 25,1→7,6 ms), plantillas de unidades (tanque/G13), caché de sectores de terreno y plantillas de instalaciones. 40x30: `Terrain.build` 81→18,7 ms, `_refresh_from_board` ~111→30,5 ms, confirmar movimiento 137→40 ms. Pruebas `test_r1_unit_model_template_cache`, `test_r1_terrain_chunk_cache` (175), `test_r1_site_template_cache` (191) | Medir en Android; actualizar unidades de forma incremental sin reconstruir; auditar ingeniero antes de cachearlo |
| R2 | Implementado en la misma rama, prueba aprobada en Godot 4.3, pendiente validación visual en Android | Rumbo persistente por observador y reloj de efectos limitado a 50 ms. `test_r2_heading_and_effect_clock` (17) | Animar la ruta interrumpida de F1; verificar fotogramas reales de inicio, intermedios y llegada en dispositivo |
| U1 | Casi completo en claude/f1-f2-fog-mobility | `UnitTacticalProfile` usado por compra, comparador, ficha de ejército, ficha al tocar, Arsenal, HUD inmersivo y ficha completa con segunda vista. `test_u1_tactical_profile` (5029), `test_u1_hud_compact_card` (621), `test_u1_comparison_retention` (23), `test_u1_second_view` (6826, Godot 4.3) | Capturas en paisaje y conservar la posición de la lista A/B |
| U2 | Fases 1 y 2 hechas, pendiente Android | Estilo único de confirmaciones con etiqueta por acción también en batalla online, sala y taller (`test_u2_confirmation_dialogs`, 125); Atrás de una capa devuelve el foco a quien abrió la capa (`test_u2_back_focus`, 15). Godot 4.3 | Capturas y prueba del botón Atrás físico en Android |
| A2 | Diagnosticado en escritorio, decisión de Edwin | [A2_BIOMAS.md](A2_BIOMAS.md): materiales equivalentes a V21 con la misma cámara; esta rama no cambia ningún píxel de terreno; la pérdida percibida coincide con el paso deliberado de 52° a 30° de `dd5dda34` | Elegir opción A, B o C; repetir en Android, con clima y en 2D |
| D1 | Pendiente de decisión | [D1_CENTRO_DRONES.md](D1_CENTRO_DRONES.md) recomienda conservar la regla actual | Decisión de Edwin |
| C1 | En desarrollo | #1857 y registros previos | Auditar diferencias y cubrir criterios pendientes |

### Registro de la sesión del 17 de diciembre (el punto de continuación está al final)

- **Rama y PR:** rama `claude/f1-f2-fog-mobility`, creada desde `d70727d`. El [PR #1858](https://github.com/edwinrodri12/Tarvoka/pull/1858) apunta a `integration/qa-playable-43-b24c4c4` y no está fusionado.
- **Commits:**
  - e2d5fed: F1/F2.
  - d88fdf9: memo de alcances e instrumentación de R1.
  - 5c10275: R2.
  - 228599e: plantillas de modelos R1 y corrección F2 en `SupplyNavigation`.
  - e68c8f4: caché de sectores de terreno R1.
  - 6eddfee: plantillas de instalaciones R1.
  - 55be4ac y 9f0079f: U1, perfil táctico único, también en Arsenal y ficha completa.
  - e87655e: corrección de compatibilidad con Godot 4.3. `tools/qa/profile_select_move.gd` usaba una API de 4.4 y rompía el análisis de scripts en todos los workflows.
  - f9f0265: U2, estilo único de confirmaciones ([U2_DIALOGOS.md](U2_DIALOGOS.md)).
  - 7901c59: análisis de D1 ([D1_CENTRO_DRONES.md](D1_CENTRO_DRONES.md)); sin cambio de reglas.
  - 236ef41: U1, tarjeta compacta de `ImmersiveBattleHud` (`compact_text`) y evidencia de que el comparador conserva A/B con créditos y turno (`test_u1_hud_compact_card`, 621 comprobaciones; `test_u1_comparison_retention`, 23).
  - 67c9eb3: cuatro pruebas avanzan el tablero en fotogramas de 50 ms como máximo (reloj de R2); corrige `test_unit_art.gd:75` en CI 4.3.
  - 208ca79: `CampaignChapter01.gd` vuelve a LF (un CR suelto, introducido por f9f0265 de esta misma rama y ausente en la base d70727d, rompía el análisis en 4.3 y 38 de 46 workflows) y adaptador del banco P0-10 para la regla F2 (el brazo histórico recibe la visión de edificios con las mismas guardas; las aserciones A/B no cambian).
  - 9d91ec2: U1, segunda vista en la ficha completa. `UnitRangeDiagram` dibuja movimiento, ataque y zona sin disparo con formas distintas y leyenda; «un solo objetivo, sin daño en área». `UnitTacticalProfile.assessment` deriva fortalezas y debilidades de reglas (bonificaciones en ambos sentidos con `countered_by`, dominios, alcance, reacción, visión, terreno, captura, amenazas). `test_u1_second_view`: 6826 comprobaciones en Godot 4.3, cada celda igual a `Turns.in_attack_range`.
  - ed61bb0: `test_u1_comparison_retention` prueba que la lista de producción y el comparador A/B conservan su desplazamiento con cambios de créditos en vivo (36 comprobaciones); herramienta `tools/qa/capture_u1_second_view.gd` con capturas a 960×540, 1280×720, 1600×720 y 640×300.
  - a1446d5: U2, Atrás devuelve el foco al control que abrió la capa ([U2_DIALOGOS.md](U2_DIALOGOS.md)).
  - 3d89472: U2, etiquetas por acción en batalla online, sala y taller.
  - 1f20982: dos oráculos de prueba anteriores a F1/F2 (`test_economic_ai.gd:128`, `test_friendly_weapon_coverage.gd:634`) alineados con las reglas aprobadas; pasaban en la base y fallaban solo aquí.
- **Entorno:** Windows con Godot **4.3 oficial** (`4.3.stable.official.77dcf97d8`, SHA-512 verificado contra godot-builds), el mismo binario que CI. También hay 4.8, que tolera errores que 4.3 rechaza: verificar siempre con 4.3. Antes de cada commit, comprobar que ningún blob tenga CR sueltos ni finales mezclados.
- **Triaje CI 4.3 de 208ca79** (41 correctos, 13 fallidos, todos clasificados con la base `d70727d` en 4.3 local):
  - Regresiones de esta rama: `test_economic_ai` y `test_friendly_weapon_coverage`, corregidas en 1f20982.
  - Ya fallaban igual en la base: `test_landscape_command_results.gd:267` (volumen; decisión de Edwin), `test_city_v7_perf_hud.gd:98`, `test_campaign_c03_render.gd:97` (clave `rubble`), `test_campaign_c04_render.gd:155` (convoy), `test_engineer_index_live_view` (pausa por gesto), `test_playable_campaign_ui` (errores `Parameter "m" is null` del renderizador ficticio, que el workflow detecta con grep), G05 Ingeniero V12.2 (grep de `engineer_faction,true,8` frente a `engineer_level`) y publicación del estudio de arte (el workflow busca `tools/merge_g09_studio_inspector.py` en otra copia de trabajo).
  - Migración Android entre revisiones: Godot 4.3 abortó con `double free or corruption` al importar la revisión candidata en Linux, después de exportar bien la anterior. La importación local en 4.3 termina con código 0 y sin errores. Parece un fallo intermitente del motor; repetir en el próximo empuje.
  - **CI de ed61bb0:** 10 fallos, todos de la lista anterior; desaparecieron los de `test_economic_ai` y `test_friendly_weapon_coverage`, y la migración Android pasó (el `double free` era intermitente).
  - Los 369 contratos `grep` de los workflows dan el mismo resultado en la base y aquí (`scratchpad/grepcontracts.py`).
  - **Fallos previos corregidos (17-dic, Godot 4.3 local con las opciones de cada workflow):**
    - 29984e5: `test_campaign_c03_render`. La prueba leía `rubble` del estado guardado; ahora lo lee de `Mission.observed()`.
    - ae6b16d: `test_city_v7_perf_hud`. Al alejar la cámara se compara con el LOD2 inicial; la cámara de `dd5dda34` ya arranca en LOD1.
    - 70089a6: `test_engineer_index_live_view`. El gesto se mantiene cuando la vista ya tiene tamaño; el cambio de tamaño anula gestos, como debe.
    - 2a9082e: C01 `playable-campaign.yml` se ejecuta en OpenGL con xvfb. El renderizador ficticio de `--headless` imprime `Parameter "m" is null` al liberar mallas, también con un BoxMesh suelto. El grep de errores no cambia.
    - af7902d: G05 Ingeniero. El grep del workflow pasa a la llamada con `engineer_level`: LOD8 dentro del presupuesto y LOD6 fuera, desde `3507c1ae`.
  - **CI de 5cda17c en Linux (18-dic):** 56 trabajos correctos.
    - Confirmados en Linux: C03 render, la ciudad V7, el índice del ingeniero, C01 y G05.
    - Fallos restantes:
      - `test_landscape_command_results.gd:267`: el volumen, en P0-07, P0-08 y UI quick smoke. Decide Edwin.
      - C04.
      - Publicación del estudio.
      - `Godot 4 headless rules`, cancelado.
      - Ciclo de vida Android.
    - `Godot 4 headless rules`: `test_ai_decisions.gd:92` era un oráculo anterior a F1 (afirmaba que un destino explorado sin visión es ilegal). Tras el assert, el árbol de escena no se cerraba y el trabajo se cancelaba por tiempo. Corregido en 580f268. En Godot 4.3, los 14 tests desde `test_ai_decisions` pasan en la rama y en la base; los 108 anteriores ya pasaban en CI.
    - **Ciclo de vida Android en emulador** (`android-playable-smoke-qa.yml`, run 50103218189). Diagnóstico a partir de las trazas, capturas y logcat del artefacto:
      - **Ajustes no se abre** (`lifecycle normal` y `offline`). Las herramientas de QA son idénticas en la base y en la rama. En Godot 4.3, a 2280×1080:
        - AJUSTES ocupa y=661.5–747 y CRÉDITOS empieza en 756, igual en la base y en la rama.
        - El toque fijo `input tap 456 750` de `tools/qa/android_playable_smoke.sh` caía en el hueco entre los dos botones. En las capturas, la diferencia con la pantalla anterior es 0.0.
        - El regreso (2160,60) sí cae sobre «‹ VOLVER».
        - Corregido a `456 704` (centro medido), junto con su test de host. Lo valida el siguiente run de CI. No es un defecto de la rama.
      - **CI de a9f8176 (18-dic):** 58 trabajos correctos.
        - `Godot 4 headless rules` ya pasa.
        - Con el toque corregido, Ajustes se abre y se vuelve atrás en los tres ciclos (delta 0.5442).
        - El siguiente paso de control falló: `check_android_menu_identity.py`, con `screen_tab` 0.464. Su máscara se tomó el 12-dic, antes del rediseño de Ajustes del 15-dic (5a3ad25f), que ya está en la base.
        - Se sustituyó la máscara `screen_tab` por la etiqueta PANTALLA medida en la captura del run 50332285034: recorte (168,127,300,152), 33×6. `MIN_DICE` y el resto de las máscaras no cambian.
        - Reproduje el checker en el navegador con el BOX de Pillow en dos pasadas, y da los mismos valores que el CI (title 1.0 y screen_tab 0.464).
        - Con la nueva máscara: 1.0 en las 6 capturas de Ajustes y 0.0 en las de inicio. El contrato sintético sigue cumpliéndose: 0.99 sobre sí misma, y 0 con las cabeceras cruzadas y con el marcador ausente.
        - **Pendiente:** que Edwin revise la máscara, como pide el propio checker.
        - Los demás fallos son idénticos al run anterior: el volumen (3), C04, el estudio, `battle-initial` en SwiftShader, `command` y el arranque del emulador.
      - **CI de 5f3c228 (18-dic):**
        - En `lifecycle (normal)`, la identidad de Ajustes ya pasa con la máscara nueva.
        - Siguiente paso de control: `check_android_menu_hud_clear.py`, con `signal` 9.17/0.2188 en la pantalla de inicio. Sus referencias de píxeles son del 12-dic. En inicio, la región `signal` toca el borde del subtítulo dorado actual. En Ajustes, las 4 regiones caen ahora sobre las pestañas PANTALLA y RENDIMIENTO. Verificado visualmente: no hay chips de HUD.
        - Regeneré las referencias desde el ciclo 1 del run 50338295452 (artefacto 17246906231), con el mismo procedimiento que las originales. Umbrales y regiones sin cambios.
        - Comprobación, con el checker reproducido exactamente (mismos valores que el CI):
          - Las 31 imágenes de inicio, Ajustes, regreso y relanzamiento, con sus muestras aceptadas, salen limpias.
          - Las capturas reales de batalla con los chips (artefacto 17245597881) se rechazan en las 4 regiones.
          - Los contratos del test unitario (`DIRTY` histórico rechazado en cada región, por separado, con tolerancia de +3 RGB) se cumplen en Python.
        - **Pendiente:** que Edwin revise las referencias.
        - `lifecycle (offline)` falló por infraestructura: ANR del lanzador de Android antes de que arrancara el juego.
        - Las dos `active-battle` ya fallan igual en `command`; el síntoma es reproducible en el emulador.
      - **CI de 77dbb55 (18-dic): `lifecycle (normal)` y `lifecycle (offline)` en verde.** Ciclo de vida, navegación a Ajustes, identidad y HUD libre superados en el emulador. No es una validación en un dispositivo físico.
        - `active-battle (normal)`: `am wait-for-broadcast-idle`, infraestructura.
        - `active-battle (offline)`: `command`.
        - `pending-orders`: SwiftShader.
        - `Godot 4 headless rules` se canceló al llegar a 10 min.
          - Los 122 tests en serie suman 551 s de pasos en el run verde de a9f8176, que duró 9.3 min.
          - En local, la duración por test es igual a la de la base: `test_road_command_menu` tarda 10.9 s frente a 10.4 s, en tres repeticiones.
          - La rama `faro/biome-finish-recovery-20261217` sufre las mismas cancelaciones (runs 8086 y 8081).
          - Subí `timeout-minutes` de 10 a 15 en `godot-rules.yml`. Cada test conserva su propio `timeout`.
      - **Run de control en la base (19-dic, run #202, `workflow_dispatch` autorizado por Edwin):** rama `claude/control-base-android-20261218`, exactamente d70727d. Leí las trazas y los logcats de sus artefactos:
        - `lifecycle` normal y offline: `Navigation target did not render: settings`. Es el toque obsoleto, ya corregido en esta rama.
        - `active-battle` normal y offline (ANGLE, OpenGL ES 3.1): `battle-initial` y `battle-first` pasan. `command` falla con 25 rechazos, `Command identity missing; changed camera is not command navigation`, igual que en la rama.
        - `pending-orders` (SwiftShader, OpenGL ES 3.0): 38 errores de `GL_MAX_FRAGMENT_UNIFORM_VECTORS (261)`, la misma cifra que en la rama, y `battle-initial` en negro.
        - **Conclusión: los tres fallos Android son previos a esta rama.** Lo que queda es trabajo de la base: el menú de mando tras ☰ en la vista 3D del emulador, y el presupuesto de uniforms para OpenGL ES 3.0, que es una decisión de Edwin sobre el objetivo de dispositivos.
      - **Pedido pendiente, `battle-initial`** (emulador `-gpu swiftshader`, OpenGL ES 3.0). Los demás trabajos usan `lavapipe` con ANGLE y OpenGL ES 3.1.
        - Al entrar en batalla, el logcat muestra 38 veces `SceneShaderGLES3: Program linking failed: Fragment shader active uniforms exceed GL_MAX_FRAGMENT_UNIFORM_VECTORS (261)`, además de un `Scudo OOM`. El proceso sigue vivo, a unos 600 ms por fotograma, con la pantalla negra.
        - La rama no cambia shaders, materiales ni luces, y los renders A2 del terreno salen idénticos píxel a píxel a la base. El exceso viene de contenido ya presente en la base.
        - Este trabajo pasó el 14-dic (run #98). Hay que localizar qué cambio posterior añadió uniforms, o decidir si SwiftShader con OpenGL ES 3.0 sigue siendo un objetivo. Es una decisión de Edwin.
        - Afecta a los dispositivos con ese límite de GPU, que es plausible en gama baja. Sin validar en un dispositivo.
        - **Rastreo, 18-dic:**
          - El éxito del run #98 (571731d9, rama `qa/api36-safe-ui-back-main-m06-20261214`) no es antecesor de la base. Su merge-base es 66acf4a7, a 313 commits de d70727d.
          - Entre ese punto y la base, `Battle3DMapView.gd` y `BattleTerrain3D.gd` suman unas 1.500 líneas. No hay luces ni shaders nuevos en la batalla; sí los hay en la campaña, el catálogo y el estudio de tanques.
          - Atribuirlo exige ejecutar en SwiftShader: o en un dispositivo con OpenGL ES 3.0. Autorizado el 18-dic: se creó la rama `claude/control-base-android-20261218`, que es exactamente d70727d y no necesita la corrección LF porque la base no tenía el CR, y se lanzó el workflow con `workflow_dispatch` (run #202).
      - **Batalla activa offline, `command`**. En la vista 3D, el toque en ☰ (2146,49), que según la captura cae sobre ☰ (x 2109–2183), cierra la vista 3D, pero el menú de mando no aparece. Las 25 capturas siguientes son idénticas: tablero 2D, sin errores de script en el logcat y unos 300 ms por fotograma.
        - En local, con Godot 4.3 y eventos táctiles reales, el menú abre y permanece abierto en la base y en la rama, incluso con fotogramas de 300 ms y con la pulsación y la liberación en el mismo fotograma.
        - También lo probé con render OpenGL real (no headless) y fotogramas de 300 ms, en la base y en la rama: el menú queda visible. El fundido empieza en alfa 0.88, así que no queda transparente.
        - Sin reproducir. Sin pruebas de que sea un defecto de la rama.
      - **Batalla activa normal**: en 5cda17c falló con `Emulator startup did not stabilize`. En a9f8176, `adb shell am wait-for-broadcast-idle` agotó los 60 s antes de instalar el APK. Es infraestructura del emulador; el juego no llegó a arrancar.
  - **Diagnosticados, sin cambios (decisión de Edwin):**
    - `test_campaign_c04_render.gd:155`. La escolta mueve el convoy 2 casillas en diagonal y `animate_public_steps` solo anima un paso cardinal, sin rutas inventadas. La prueba y el código vienen igual de `aea9865`. Hay que decidir cómo animar un movimiento de varias casillas: con la ruta real del motor, o aceptar el salto.
    - Publicación del estudio de arte. `tarvoka-3d-pages.yml` parte de `feat/infantry-barracks-v5-final-corner-clearance-20261116`, que no tiene `tools/merge_g09_studio_inspector.py`. Cambiar la base de ese flujo de publicación no corresponde a esta rama.
    - `test_landscape_command_results.gd:267` (volumen) y la migración Android intermitente siguen igual.
- **Barrido local completo:** descartado. Las pruebas de arte necesitan renderizado y con 8 procesos agotan el tiempo; el CI es la referencia. Para comparar una prueba: ejecutar con 4.3 en la copia aislada de la rama y en la de la base, con los mismos argumentos que su workflow (`--rendering-method gl_compatibility --audio-driver Dummy` si el workflow usa xvfb).
- **U1:** `scripts/core/UnitTacticalProfile.gd` es la fuente única, derivada de las reglas, para compra, comparador A/B, ficha del ejército, ficha al tocar, Arsenal, HUD inmersivo y ficha completa. Pendiente: capturas en paisaje (960×540, 1280×720, 20:9, 640×300) y conservar la posición de desplazamiento de la lista A/B.
- **Fixtures de pruebas que F2 invalidó:** con F2, los edificios propios ven su casilla y las vecinas. Antes de tocar cualquier otra prueba de niebla que falle, comprobar si supone un edificio propio fuera de visión o un enemigo «oculto» a distancia 1 de uno propio, y si su oráculo limita el movimiento en niebla a casillas visibles (F1 usa `FogMovement.public_moves`).
- **Bloqueos externos:**
  - No hay dispositivo Android.
  - `CONTACT_POLICY` y `SITE_VISION_RADIUS` esperan aprobación.
  - La IA aún no usa destinos sin visión.
- **Fallos que ya existían, idénticos en la base:** además de los del triaje, `test_bastion_v9_distance_motion`, `test_live_battle_four_biomes_v20:129`, `test_online_battle_screen`, `test_online_lobby_screen` y `test_g13_main_battle_v70` (9 comprobaciones del sculpt V69).
- **Siguiente paso técnico:**
  0. **Punto exacto de continuación (19-dic, optimización):** Edwin decidió terminar y optimizar el juego por completo antes de preparar la tienda. Prueba en un Galaxy S23 Ultra con el APK arm64 de `android-debug-apk.yml`.
     - Hecho: segundo lote de la caché de plantillas, la corrección del `MultiMesh` por instancia y el workflow `f1-u-r-branch-qa.yml`. Detalle en [R1_R2_RENDIMIENTO.md](R1_R2_RENDIMIENTO.md).
     - Con 52 unidades a 40x30, `_refresh_from_board` baja de 188 a 103 ms.
     - Panel de medición: en la batalla 3D, un toque con tres dedos lo abre. Hay que pedirle a Edwin capturas en el S23 Ultra a 10x8 y 40x30, en reposo, al mover y en el turno de la IA.
     - El tablero 2D ya no se dibuja bajo la vista 3D: a 40x30 las llamadas de dibujo bajan de 5.157 a 1.490.
     - `test_sfx_live_battle` falla en 4 comprobaciones de pisadas (desierto, carretera, montaña e invierno), igual en la base `d70727d`: es un fallo que ya existía.
     - Hecho: `StaticMeshBatcher.gd` fusiona por material las mallas estáticas del cuartel y de la ciudad, incluido el LOD en tiempo de ejecución. La batalla 10x8 baja de 2.365 a 1.405 llamadas. `test_r1_static_mesh_batching` hace 124 comprobaciones píxel a píxel. La base aérea, la base naval y el centro de drones ya eran una sola malla, así que no hay nada que fusionar.
     - Hecho: la fusión del tanque. `UnitModelTemplateCache.battle_ready` conserva las 35 piezas móviles del rig. En batalla normal el tanque baja de 226 a 39 superficies, y la batalla 10x8 de 1.405 a 1.031 llamadas. `test_r1_unit_static_batching` hace 769 comprobaciones.
     - Hecho: la fusión de variantes de color (`vertex_color_use_as_albedo`). La batalla 10x8 baja a 791 llamadas y la 40x30 a 776.
     - Hallazgo: en GL Compatibility, el sol con sombra duplica la pasada de color (895 frente a 453). `BattleWeather3D` la reactiva en cada fotograma salvo en ahorro de batería. Edwin decidió que se puedan desactivar: ya existen opciones individuales en Ajustes → RENDIMIENTO (sombras, resolución 3D, suavizado, lluvia y nieve) en `GraphicsPreferences.gd`, con la prueba `test_r1_graphics_options`. **Actualización 19-dic (tarde).**

- **Biomas de Codex integrados por defecto.** Fusionada `faro/qa-combined-android-biomes-20261219` (incluye `faro/biome-finish-recovery-20261217`) en `051692c`. Las 27 partidas normales de Android arrancan con los biomas del Studio (`test_biome_default_combined`).
- **Congelación al mover (reporte de Edwin en el S23 Ultra).** Causa: el tanque G09 de calidad alta no entraba en la caché por las referencias a nodos de sus metadatos, así que se reconstruía entero en cada movimiento. Corregido en `b6f2c31`. Además, tres roles más en caché (helicóptero, A01, logística) y límite de plantillas a 128. El ingeniero se excluye: sus propias tuberías de malla deben liberar las originales.
  - Confirmar un movimiento pasa de 4–7 s a unos 0,2 s en el PC (`profile_select_move --hq --army 20`).
  - Está pendiente confirmarlo en el teléfono físico.
- **Fusión de mallas.** Antiaéreo G13 hecho en `cb95f9d`. Infantería hecha (ocho roles, sin Guardia ni ingeniero), con todas las piezas que se buscan por nombre protegidas (por ejemplo las suelas de `InfantryGroundContact`).
- **Primera apertura 3D:** de 6,1 a 4,1 s (tanque HQ: copia superficial de materiales y texturas procedurales sin cálculos repetidos; idéntico bit a bit). El ingeniero fuera de la caché cuesta ~117 ms por ingeniero y refresco: el siguiente paso es memorizar la geometría de `InfantryEngineerV17` (ver R1_R2_RENDIMIENTO.md).
- **APK `21a9027`** en Descargas de Edwin para la prueba física.
- **Pausa al empezar cada animación (19-dic, Edwin):** medido con `tools/qa/profile_action_hitch.gd`. Cada orden reconstruye la escena entera: antes 410–540 ms, ahora 320–380 ms (el ingeniero pasó de 117 a 78 ms en `f80565c`). Los ataques tienen además un pico de 200–330 ms en los fotogramas 1–4 que no es compilación de shaders; su causa sigue sin identificar. La solución de fondo es la actualización incremental (siguiente paso 1).
- **Cabezas de infantería V5 (19-dic, Edwin: "sus cabezas no se ven bien"):** `scripts/ui/InfantryHeadV5.gd`, aplicado solo en batalla mediante `UnitModelTemplateCache.battle_art()`, antes de fusionar mallas.
  - Visores, bordes de casco, franja de facción, mandíbula y barbiquejo pasan de cajas planas a conchas curvas con bordes redondeados alrededor de la cabeza.
  - Las orejeras pasan de discos negros enormes a copas redondeadas; en L13, el soporte se convierte en tapa metálica.
  - La cara gana mandíbula, mentón y nariz.
  - Solo se cambian mallas: nombres, transformaciones, materiales, color de facción y visibilidad quedan idénticos.
  - Quedan sin tocar el Estudio, el Arsenal, las revisiones y el ingeniero (V17). La Guardia (`line`) también la recibe desde `6cda74d` (`Cache.build` aplica `battle_art` aunque el rol no esté en caché). Sus pruebas de batalla siguen en verde: primitivas compartidas, LOD8, cara, equipo y agarre.
  - Coste: el soldado tiene de +15 a +20 % de triángulos (cabeza L13 de ~2,4k a ~4k) y las mismas llamadas de dibujo.
  - Prueba: `tests/test_infantry_head_v5.gd` (2173 comprobaciones, en CI con OpenGL). Las pruebas de fusión comparan contra `battle_art()`.
  - Falta que Edwin dé el visto bueno en el teléfono. Las mejillas pueden ser la siguiente pasada.
- **Lentitud continua en batalla (19-dic):** auditoría de dibujo por unidad. El helicóptero A01 (795 piezas), el G15 (765) y el G16 (501) no tenían fusión de mallas. Ahora la tienen, con sus piezas móviles declaradas en `VEHICLE_DYNAMIC` y la equivalencia probada en `test_r1_unit_static_batching` (2605 comprobaciones). Batalla HQ: de 6 371 a 3 384 piezas visibles; fotograma típico tras una orden de 40–60 a 24–30 ms. Lo que más pesa ahora: el ingeniero (226), el tanque (161) y el G13 (138).
- **APK `6cda74d`** (cabezas V5 con la Guardia, fusión de helicóptero/G15/G16, ingeniero más rápido) en Descargas de Edwin: `TARVOKA-debug-6cda74d-cabezas-fluidez.apk`, 114,6 MB, sha256 empieza por `D681B451EAABEE61`.
- **Ingeniero, intentos medidos y descartados (20-dic):** se revirtieron porque la ganancia no justificaba la complejidad.
  - Rejilla espacial en las consultas de superficie de V17. Es idéntica bit a bit, pero no hay ganancia medible frente al ruido.
  - Plantilla con copia privada de mallas y materiales. Es equivalente en contenido y en reparto de recursos, pero copiar ahora cuesta 67 ms frente a 78 ms de construir: solo duplicar 145 materiales ya son 54 ms. Los materiales deben ser privados porque el daño del ingeniero los modifica.
  - Medición: con dos ingenieros en el tablero, confirmar una orden cuesta ~130 ms más.
- **Comentarios Android del 20-dic (tras el APK `6cda74d`):** Edwin confirma que el juego "ya no se lagea con cada movimiento". Lo que se hizo con su lista:
  1. Ficha de instalación que aparecía sola y no se cerraba: ahora solo se abre al tocar el edificio (`489a04d`, `test_building_info_3d`).
  2. Unidades que no giraban al moverse: los 15 roles que mueven otros controladores ya giran el casco hacia el destino (`d05dbd1`, `test_r2_hull_heading_all_roles`).
  3. Desplazamiento táctil: `TouchScrollAssist` permite deslizar en todos los menús, con inercia, sin pulsar el botón que hay bajo el dedo (`test_touch_swipe_scroll`). Menú de compra desde un edificio: sin pestañas Batalla/Ejército/Ajustes y sin comparador A/B, con barras gráficas por modelo y botón PRODUCIR en cada tarjeta. El menú de mando general los conserva (`test_direct_site_actions`).
     - **Pendiente de decisión de Edwin:** el juego no tiene mejoras de unidades ni mejora de edificios. Añadirlas es una regla nueva de economía: hay que diseñarla (coste, efecto, duración, paridad IA/red) antes de ponerla en el menú.
  4. Conquista: insignia sobre el edificio que dice cuándo cambia de dueño, para los dos bandos. La regla actual conquista al terminar el turno: no hay puntos de captura parciales.
  5. Vida y enemigos: barras de vida sobre cada unidad visible (`UnitStatusOverlay3D`). Al tocar un enemigo se abre `EnemyUnitCard`, que pinta su alcance teórico (azul: movimiento; naranja: ataque). La opción de partida "Info. enemiga" (Completa por defecto, Básica) se guarda solo cuando es Básica: `state.enemy_intel="basic"` (`test_enemy_card_status_overlay`).
  6. Sombras aéreas: disco de sombra bajo el avión, en su casilla (`64d8f0f`). Es un `Sprite3D`, no una malla, para que las auditorías del fuselaje no lo cuenten (`ce7facc`).
  7. Vista de pantalla completa: botón ⛶ en la vista 3D. Oculta la barra superior, el radar y la cámara; deja visibles el fin de turno y las órdenes.
  - En Godot 4.3, `get_meta(clave, null)` equivale a no pasar valor por defecto y registra un `ERROR:` (que la CI considera fallo). Usa un centinela no nulo.
  - `test_a06_transport` ya fallaba en `489a04d`: errores de posición y normales de las ruedas A06. Es previo a estos cambios y no está en la CI de la rama. Lo mismo ocurre, en esta máquina, con `test_engineer_index_live_raster` (línea base estable) y `test_sfx_live_battle` (`failures=4`).
  - Barrido local de 221 pruebas relacionadas: sin regresiones atribuibles a estos cambios.
- **APK `3c34798`** (puntos 1–7 del 20-dic) en Descargas de Edwin: `TARVOKA-debug-3c34798-mejoras-android.apk`, 114,6 MB, sha256 empieza por `EDF5FCD20F9B4A4D` (run 50672750145, artefacto 17384528248).
- **Comentarios Android del 21-dic (tras el APK `3c34798`):** Edwin instaló el APK e indicó que varios puntos seguían. Lo encontrado y corregido:
  1. La ficha 2D de instalación aparecía encima de la vista 3D y no se podía cerrar. Se dibujaba encima por z_index, pero el toque lo recibía el 3D, que va después en el árbol. Ocurría después de inspeccionar el tablero o tras el turno de la IA. Ahora no se muestra nunca mientras el 3D cubre el tablero (`a996914`, `test_building_info_3d`).
  2. Orientación en recorridos reales: la infantería tenía el signo invertido en tramos E/O (miraba hacia atrás) y el G15 no giraba. Además, varios controladores saltaban en recorridos con giros: ahora deslizan por la ruta casilla a casilla, mirando a cada tramo. Medido con órdenes reales para los 32 roles (`29c84a1`, `test_r2_move_heading_real_orders`, en CI). Se dejaron como están las torretas del G13 y del APC LOD8 (convención de estudio con pruebas de arte aprobadas).
  3. Barras de desplazamiento: en pantallas táctiles desaparecen en todos los menús, existentes y nuevos, y el deslizamiento sigue desplazando (`06b91e0`, `test_touch_swipe_scroll`).
  4. Conquista: tarjeta con porcentaje, barra de dos tramos (tropa dentro ✓, fin de turno) y "Falta: …" (`test_enemy_card_status_overlay`). La regla no cambia.
  7. Pantalla completa: además de ocultar controles, encuadra todo el tablero con el lado largo a lo ancho de la pantalla y restaura la cámara al salir.
  - Verificado con capturas a 1544x720: barras de vida, ficha enemiga al tocar, sombra aérea en su casilla e insignia de conquista.
  3b. Producción desde el menú ☰ también usa el catálogo simple (barras y PRODUCIR, sin comparador A/B). El comparador queda detrás de `CommandMenu.simple_catalog = false` y sus pruebas lo activan (`f722906`).
  - **APK `f722906`** en Descargas: `TARVOKA-debug-f722906-correcciones-21dic.apk`, 114,6 MB, sha256 empieza por `2E3D2F95`. Run 50706627646 (evento pull_request; la fusión con integración solo añade una prueba no exportada).
  - **Mejoras de unidades y de edificio: NO tocar.** Edwin (21-dic): Codex está definiendo cómo funcionarán.
- **Conquista por puntos (decisión de Edwin, 21-dic: "Por puntos (2 turnos)").**
  - Regla en `UrbanEconomy.finish_turn_owned`, compartida por humano, IA y red:
    - Cada instalación tiene `CAPTURE_POINTS` = 20.
    - Al terminar el turno de su bando, la infantería que está encima resta `capture_strength` = ceil(10 × vida / vida máxima): dos turnos con vida completa, más si está dañada.
    - El avance pertenece a esa unidad (`site.capture = {side, left, unit}`): si sale, muere o la releva otra, se reinicia.
  - Guardado: `SaveCodec` normaliza el campo y `Economy.valid_capture` rechaza valores manipulados. Las partidas antiguas cargan sin cambios.
  - Niebla: `Visibility.observed_state` borra el avance de sitios fuera de la vista.
  - La IA ya mantenía la tropa en el sitio hasta poseerlo.
  - La tarjeta 3D muestra el porcentaje, lo que suma este turno (parpadeando) y los turnos restantes.
  - Pruebas: nueva `test_capture_points` (52 comprobaciones, en CI) y 8 adaptadas a la regla (`test_urban_economy`, `test_ai_pending_captures`, `test_economic_ai`, `test_economy_capture_feedback`, `test_economy_self_play`, `test_map_site_overlays`, `test_urban_economy_ui`, `test_enemy_card_status_overlay`). Barrido de 138 pruebas de economía, IA y relés: en verde.
  - Fallos previos, ya presentes en la base: `test_tile_context_battle:442` (literal mal codificado en la prueba) y `test_economy_initiative_isolation`, que exige `TARVOKA_INITIATIVE_FIXTURE`.
  - Los textos 2D "Captura pendiente al finalizar turno" siguen siendo correctos: el avance se aplica al terminar el turno.
  - **APK `fbf3fec`** en Descargas: `TARVOKA-debug-fbf3fec-conquista-puntos.apk`, 114,6 MB, sha256 empieza por `90AD359F`. Run 50710207573.
- **Reutilización de modelos entre reconstrucciones (21-dic, noche).** Pedido por Edwin.
  - Al confirmar una orden, la escena nueva adopta los modelos de unidad que ninguna animación tocó (`BattleUnitTransfer3D`). Es el mecanismo que ya existía en integración para nueve clases (`517beba2`), unificado con este trabajo: ahora cubre 19, incluidos ingeniero y fusilero, que eran los más caros. La clave exacta (`BattleTerrain3D._reuse_key`) incluye rol, bando, arte, vida, `kit`, `merit`, calidad, cupo de detalle y, en infantería, casilla y suelo. Si algo difiere, se construye como antes.
  - `TOUCHED` marca lo que mueve o decora un modelo vivo (movimiento público, G11, G13). La infantería que termina su animación vuelve a su estado construido y se conserva también.
  - Barcos y aviones de ataque quedan fuera: sus controladores de restos y pose son los dueños. Nunca se reutiliza entre partidas, jugadores ni calidades, y una unidad que entra en niebla se libera.
  - `test_live_unit_transfer` se adaptó en un punto: el ingeniero ahora se conserva en vez de reconstruirse.
  - Prueba `test_unit_model_reuse` (unas 5000 comprobaciones, nodo a nodo contra una escena de cero; en CI). Medidas en `R1_R2_RENDIMIENTO.md`.
- **Defecto corregido: las unidades olvidaban su orientación.** `open_from_board` llamaba a `clear_camera_bookmark()`, que también borraba los rumbos, en cada reconstrucción. Desde la segunda orden todas volvían a la orientación de despliegue. Los rumbos solo se borran ahora con otro tablero u otra partida.
- **Mapa a pantalla completa, rehecho (21-dic, noche).** Edwin lo pidió de nuevo: el modo anterior dejaba márgenes grises.
  - Botón «MAPA» con icono dibujado por código (el símbolo ⛶ podía faltar en la fuente del teléfono); dentro, «SALIR».
  - La cámara se inclina lo justo (`full_board_tilt`) para que el tablero cubra la pantalla de borde a borde sin recortes. En 4:3 el límite es 60° y los extremos se alcanzan arrastrando.
  - Arrastrar, pellizcar, girar o reconstruir no deja márgenes laterales; con zoom, las filas superior e inferior se pueden acercar para librar los botones. El fondo toma el color de la niebla.
  - La elección se conserva al ir a producción o 2D y volver. No se guarda entre sesiones.
  - Prueba `test_full_screen_map` (221 comprobaciones: 1544x720, 1280x720 y 1024x768, con mapas 10x8, 24x18 y 40x30; en CI). Sin verificar en Android: barras del sistema y recorte de la cámara frontal.
- **Fallos previos confirmados en `fbf3fec4` o su base en este PC:** `test_engineer_index_live_raster` y `test_sfx_live_battle` (cuatro pisadas conocidas). Barrido de 119 pruebas de la vista 3D: el resto en verde.
- **APK `6c70226`** en Descargas: `TARVOKA-debug-6c70226-mapa-completo.apk`, 116,1 MB, sha256 empieza por `5A2ECFEC`. Run 50958998278 (workflow_dispatch sobre la rama). Incluye la integración `877458a3`. El PR #1858 ya está fusionado: estos commits aún no tienen PR.
- **Barrido tras la fusión:** 155 pruebas, sin fallos nuevos.
- **Primera apertura de la batalla 3D (22-dic).** Eran dos esperas distintas, medidas por separado en este PC (24x18, HQ, 1544x720):
  - Construir modelos: 4–7 s, casi todo el tanque (~1,2 s de texturas pintadas píxel a píxel y ~1,3 s de malla por bando).
  - Compilar shaders: ~10,7 s en **un solo fotograma**, solo en el primer dibujo tras instalar. Con la caché ya creada, ~0,9 s. Afecta a cada APK de prueba nuevo.
  - Cambio: pantalla «Preparando la batalla» (`BattleLoadingScreen.gd`, `Main._prepare_default_battle_3d`). Prepara un modelo por fotograma y después dibuja las mallas poco a poco (por `layers`, no por `visible`). Solo en la apertura automática del móvil; si no falta nada, abre directo.
  - Fotograma más largo: de ~11 s a ~2,7 s (el tanque). El tiempo total **sube**: ~8,5 s con caché (antes ~5,1 s) y ~19,4 s tras instalar (antes ~14,8 s). Unos 3 s son el arte rival y el resto, el dibujo por partes. Se cambia una congelación por una espera visible; acortarla es el paso siguiente.
  - También prepara el arte rival de los tipos de unidad **propios**, para que el primer tanque enemigo no detenga la batalla. La lista no depende de nada oculto (comprobado en `test_battle_loading`).
  - Defecto corregido antes de entregar: en `61581db2` el reparto iba malla a malla si cada fotograma pasaba de 60 ms, y en un equipo lento no terminaba (lo mostró la CI). Ahora dibuja una malla por **tipo de shader** (66 en la partida medida) y las demás juntas al final. **No usar el APK `61581db`.**
  - Descartado: guardar los modelos construidos dentro del APK. Medido con 13 clases por 8 facciones: ~118 MB y ~29.000 archivos.
- **Toques perdidos en el centro de una casilla (22-dic).** Lo detectó la CI en `test_full_screen_map`. El rayo se colaba entre los triángulos del suelo por redondeo de 32 bits: 487 de 51.840 rayos dirigidos al centro. Corregido en `BattleTerrainPicker3D.SEAM`; prueba `test_tile_picker_seams`.
- **CI de la rama:** `test_r2_move_heading_real_orders` agotaba los 420 s en el renderizador por software (también en `877458a3`). Ahora usa `--sample-gl`. El trabajo OpenGL ejecuta todas las pruebas y falla al final con la lista completa.
- **APK `40d2336`** en Descargas: `TARVOKA-debug-40d2336-pantalla-de-carga.apk`, 116,1 MB, sha256 empieza por `19E065CA`. Run 50979401332. QA de la rama en verde completo: run 50979404879. Sin PR abierto (el #1858 está fusionado): falta la autorización de Edwin.
- **Validado por Edwin en el S23 Ultra con `40d2336` (23-dic):** la pantalla de carga funciona, la batalla arranca rápido y ya no se detiene al iniciar las animaciones.
- **Ronda del 23-dic, a partir de esa prueba.** Todo comprobado solo en PC (OpenGL y pruebas); falta Android:
  - **Acabados** (`f59104717`): el transporte, el IFV, la artillería, el SPG y el lanzador usaban en batalla modelos reducidos incluso en calidad alta. Ahora usan los terminados. El ahorro de batería conserva los reducidos.
  - **Golpes recibidos** (`ad9df5d8f`, `55875ba1e`): impacto, retroceso, número de daño, barra que baja al llegar el disparo, respuesta, restos y sonido de impacto separado del disparo.
  - **Compra** (`910f8d71c`): ficha completa con modelo 3D, qué puede atacar, fuerte y débil contra quién (medido con la regla de daño real, 530 parejas). Solo aparece el edificio en uso.
  - **Conquista** (`1e2d3d9a4`, `ed1ca4952`): poblaciones por todo el mapa. Ver [CONQUISTA_ECONOMIA_V2.md](CONQUISTA_ECONOMIA_V2.md).
  - **Pantalla completa** (`6b0fa1f5e`): modo para jugar turnos enteros, no solo para mirar. Turno, créditos, marcador, minimapa, rangos, objetivos, menú, órdenes y fin de turno sobre el tablero. Se guarda como ajuste del dispositivo (`BattleViewMode.gd`). En este modo las alturas se dibujan al 60 % (`FULL_SCREEN_RELIEF`) para que las unidades no se tapen; el toque se corrige igual. Prueba: `test_full_screen_play`.
  - **Pantalla de carga** (`bbb2e486e`): bandos, modo, mapa, clima, ejército propio y consejos que rotan (`BattleLoadingCard.gd`). Nunca muestra el ejército rival.
  - **Preparación de modelos:** `duplicate(true)` sobre un material copiaba también sus texturas, pieza por pieza. Ahora la copia es superficial (41 sitios: tanque, antiaéreo y helicóptero). Primer tanque 2,5 → 1,9 s; tanque rival 1,5 → 1,0 s; 6,6 → 4,2 MB de texturas y 191 → 177 dibujos por tanque (este PC). Los modelos son idénticos en 24 combinaciones de tipo, nivel y facción, texturas píxel a píxel incluidas.
- **Segunda ronda del 23-dic, tras probar Edwin el APK `760a553`.** Comprobado solo en PC; falta Android:
  - **Montañas sin marco claro** (`8224c36c6`, `695a99950`): una sola superficie continua con el color del suelo real en la base. La huella sigue la línea que une las montañas, no la casilla, y el borde se disuelve también dentro de ella.
  - **Edificios agrupados** (`326fe178e`): una ciudad propia por bando y poblaciones neutrales cerca.
  - **1 contra 2, 2 contra 2, cooperativo local y 1 contra 3** (`49eafcef6`, `34c7c7fb2`). Reglas, límites y equilibrio en [CONQUISTA_ECONOMIA_V2.md](CONQUISTA_ECONOMIA_V2.md).
- **Mejoras de unidades y edificios: no tocar.** Edwin las tiene asignadas a Codex.
- **APK `760a553`** en Descargas: `TARVOKA-debug-760a553-pantalla-completa.apk`, 116,8 MB, sha256 empieza por `7BCD07FF`. Run 51286095978. QA de la rama en verde: run 51286114161. Sin validar en Android.
- **Barrido en PC:** 183 pruebas sobre `bbb2e486e` y 91 de tanque, antiaéreo, helicóptero y carga sobre el cambio de texturas. Fallos previos que siguen: `test_sfx_live_battle` (4, contactos en desierto y carretera) y `test_engineer_index_live_raster`. `test_portable_save_cross_engine` necesita un perfil XDG. Varias pruebas de sonido imprimen `failures=0` sin línea PASS.
- **Límite conocido:** en mapas pequeños a pantalla completa, unidades en casillas contiguas de una misma columna aún se tapan en parte.
- **APK `677c473`** en Descargas: `TARVOKA-debug-677c473-equipos-y-ciudades.apk`, 116,8 MB, sha256 empieza por `BE769AB3`. Run 51459069113. QA de la rama en verde: run 51459088659. Sin validar en Android.
- **Barrido de esa ronda en PC:** 458 pruebas sobre `34c7c7fb2`. Los 16 casos con errores se repitieron sobre `760a5535f` y también fallan allí, 15 con los mismos mensajes; `test_engineer_index_live_raster` varía de una ejecución a otra. Ninguna regresión atribuible a la ronda. Tres eran pruebas desfasadas y ya pasan: `test_economy_self_play` y `test_economy_seeded_opening` (mover o caer anula la captura en curso) y `test_balance_setup` (tilde). Siguen sin pasar, sin investigar a fondo: `test_a03_loitering_art_v1`, `test_a06_tactical_batch`, `test_a08_accumulated_bastion_review`, `test_a08_tactical_parity`, `test_g11_final_audit_v33`, `test_ost43_all_campaign_routes`, `test_sfx_isolated_core`, `test_sfx_live_battle` y `test_engineer_index_live_raster`. Exigen un entorno o argumentos: `test_android_sfx_touch_reference`, `test_save_reset_permissions`, `test_sfx_populated_save_state`, `test_sfx_shared_naval_studio`, `test_portable_save_cross_engine` y `test_workshop_navigation`.
- **Todos contra todos, alianzas y mapas al azar (23-dic).** Hechos en `029124e99`: formatos de 1 contra 1 a 4 contra 4, todos contra todos con 4, 6 u 8 mandos, seis tamaños de mapa y el escenario «Todo al azar». Detalle en [CONQUISTA_ECONOMIA_V2.md](CONQUISTA_ECONOMIA_V2.md). **APK `029124e`** en Descargas: `TARVOKA-debug-029124e-alianzas-y-mapas-al-azar.apk`, 116,8 MB, sha256 empieza por `02E728DC`. Run 51487000360. QA de la rama en verde: run 51487016647. Sin validar en Android.
- **Ronda siguiente, pedida por Edwin el 23-dic.** Comprobado solo en PC; falta Android:
  - Las casillas de movimiento y ataque quedaban debajo de la roca en las montañas 3D. Ahora siguen su relieve (`BattleRanges3D.tile_surface`). Las vistas 2D ya las pintaban encima.
  - Bases navales solo donde el agua sirve para navegar.
  - Siempre el ejército completo: fuera los estilos y el selector de ejército. Casillas para quitar edificios y clima cambiante al azar por defecto.
  - Guardia unida y una sola sombra por pieza: −52 % de llamadas de dibujo con el 4 contra 4 a la vista ([R1_R2_RENDIMIENTO.md](R1_R2_RENDIMIENTO.md)).
  - El mensaje de Edwin terminó cortado en «Otra cosa que creo que deberiamos incorporar por default». Falta saber qué era.
- **APK `00580be`** en Descargas: `TARVOKA-debug-00580be-partida-completa.apk`, 116,8 MB, sha256 empieza por `8C93ACDB`. Run 51501392022. Sin validar en Android. Después solo cambió la comprobación del límite de instalaciones al guardar (16, más el segundo par de astilleros), que no afecta a partidas normales.
- **PR #1867 en `029124e99`:** 94 comprobaciones en verde y 11 en rojo. `rules` era de esta rama (`test_unified_visual_maps` esperaba tres tamaños) y está corregido. `update-emulator` es una caída del propio Godot al importar, sin error del proyecto. Las otras nueve ya fallaban antes de esa ronda; `lifecycle` normal espera permiso de Edwin para bajar el artefacto y regenerar su referencia.
- **Punto exacto de continuación (23-dic, noche):**
  1. Que Edwin valide en el S23 Ultra el último APK de esta lista: alcances en montañas, alianzas, mapas al azar y duración de los turnos de la IA.
  2. Preguntar a Edwin cómo terminaba su último mensaje.
  3. Seguir la PR #1867 hacia la rama de integración (abierta con permiso de Edwin; no fusionar sin su autorización). La nación del aliado y de los rivales extra ya se puede elegir, pero llegó después del APK `677c473`.
  4. Rendimiento: lo que queda en la lista de abajo.
- **Punto exacto de continuación (23-dic, sustituido por el anterior):**
  1. Que Edwin valide en el S23 Ultra la ronda del 23-dic.
  2. Seguir acortando la carga si Edwin la nota larga. Las texturas compartidas del tanque cuestan ~0,65 s una sola vez; `TankSurface3D.apply_finish` (~0,29 s) y `TankWearV25` (~0,25 s) se repiten por facción. Fusionar mallas del tanque son solo ~0,14 s.
  3. Primer fotograma tras reconstruir (110–160 ms), memoria, tamaño del APK e IA en mapas grandes.
  4. PR de esta rama hacia la de integración: esperando la autorización de Edwin.
- **Punto exacto de continuación (22-dic, sustituido por el anterior):**
  1. Que Edwin valide en el S23 Ultra: fluidez al confirmar, orientación, mapa a pantalla completa y tiempo de la primera batalla (tras instalar y en el segundo arranque).
  2. Hornear en la compilación solo las **texturas** compartidas del tanque (~1,2 s), como los sonidos. Son pocas y no se duplican por facción.
  3. Primer fotograma tras reconstruir (110–160 ms).
  4. Memoria, tamaño del APK e IA en mapas grandes.
- **Punto exacto de continuación (20-dic):**
  1. Reutilizar entre reconstrucciones los modelos de las unidades que no cambiaron (paso 1 de la lista). Hay que tener en cuenta:
     - el contacto con el suelo (`align_rest`);
     - restaurar la pose;
     - los recibos de restos M02–A08;
     - el `InfantryEngineerBattleIndexController` de Android.
  2. Que Edwin pruebe el APK `6cda74d` en el S23 Ultra y valide las cabezas.- **Siguiente paso:** que Edwin confirme en el S23 Ultra si el movimiento ya no se detiene (y si "se detiene" era cierre o congelación). Después, la primera apertura de la batalla 3D (la plantilla HQ del tanque tarda ~2,3 s por facción la primera vez: riesgo de "no responde" en Android), el terreno y el HUD 2D (unas 136 llamadas de canvas), el tiempo de la primera apertura 3D (unos 6 s con `--army 20 --hq`) y la memoria.
     - Siguiente paso de dibujo: el antiaéreo móvil (L13: 86 materiales, 23 sin contar color y propiedades), el explorador y la infantería (piezas en extremidades móviles: hay que verificar sus piezas móviles con `discover_dynamic`). Después, el terreno y el HUD 2D (136 llamadas).
     - Siguientes pasos, en orden:
       1. Actualización incremental de la escena 3D al mover, sin reconstruirla entera. Hay que respetar los receptores de restos M02–A08.
       2. Tiempos de carga.
       3. Memoria y tamaño del APK.
       4. IA en mapas grandes.
       5. Auditar y cachear la logística G16.
     - Los límites de uniforms de GLES 3.0 esperan la decisión de Edwin.
  1. **Punto exacto de continuación (19-dic):** CI de 05ddd36: 60 trabajos en verde. Los 8 fallos restantes son previos a la rama o dependen de una decisión. Los Android quedaron confirmados en la base con el run de control #202.
     - Volumen `test_landscape_command_results:267` (3 trabajos).
     - C04 `test_campaign_c04_render.gd:155`.
     - Publicación del estudio (rama base antigua).
     - `pending-orders`: uniforms en SwiftShader.
     - `command` en las dos `active-battle`.
     Para avanzar hace falta, según el caso, una decisión de Edwin o autorización: lanzar el workflow con `workflow_dispatch` sobre la base para atribuir SwiftShader, revisar la máscara y las referencias HUD, el volumen, C04, el estudio, A1, A2, C1 y D1.
  2. U1 y U2 solo esperan validación en Android (capturas reales y botón Atrás físico).
  3. Pruebas con requisitos de entorno, no fallos: `test_workshop_navigation` necesita `TARVOKA_WORKSHOP_NAV_QA=1`, `test_android_pending_order_reference` necesita `TARVOKA_PENDING_REFERENCE`, y `test_online_battle_screen` y `test_online_lobby_screen` necesitan dos argumentos.
  4. A2: diagnóstico hecho ([A2_BIOMAS.md](A2_BIOMAS.md), commit 869e026); la cámara de 30° espera la decisión de Edwin. Herramientas: `tools/qa/capture_a2_biomes.gd` y `tools/qa/compare_png_dirs.gd`.
  5. C1: integrar trabajo pendiente solo con autorización.
  6. D1 y G14 esperan la decisión de Edwin.

## Continuación: historia en pantalla completa, mapas propios y sin 2D (24 de diciembre)

Peticiones de Edwin: misiones de historia como la escaramuza (pantalla completa y ajustes), un mapa diseñado para cada nivel, quitar por completo el botón 2D y dejar gráficos, calidad y visualización solo dentro de Ajustes.

- **Sin 2D.** No queda ningún control que cambie a 2D en escaramuza, red o historia. El tablero plano solo aparece si una batalla no puede abrirse en 3D. Atrás en batalla abre el menú de mando.
- **Pantalla de juego.** Se retiraron 2D, RADAR, giro, RANGO, FPS, COMPLETA y los botones de zoom. Quedan centrar, objetivos y menú. El zoom, el desplazamiento y el giro se hacen con los dedos.
- **Ajustes.** Pantalla completa, minimapa, alcances, ahorro de batería, medidor de FPS, sombras, resolución 3D, suavizado y efectos del clima. Son los mismos en el menú principal y durante la batalla, y se guardan.
- **Historia.** Pantalla completa en los 50 capítulos y 47 mapas nuevos. Detalle en [CAMPANA_INTEGRACION_43.md](CAMPANA_INTEGRACION_43.md).
- **Prueba de C04.** `test_campaign_c04_render` exigía animar un avance de dos casillas que el juego no anima por diseño. Ahora lo comprueba en el segundo tramo, de una casilla.

Pendiente: validación en el S23 Ultra. El tablero de práctica de la Academia sigue siendo plano. Las referencias de HUD de Android en CI pueden necesitar capturas nuevas por los botones retirados.

## Continuación: infantería, campamentos, editor y duelo por Wi-Fi (24 de diciembre)

- **Infantería reducida.** Se compran Guardia, Baluarte y especialistas, solo en el cuartel. El camión de suministros sale del taller de blindados. Rastreador, Asaltante y Rompedor se conservan para partidas antiguas e historia. Ver [DECISIONS.md](../DECISIONS.md) y [EVOLUCION_43.md](EVOLUCION_43.md).
- **Campamentos** abiertos en partidas normales, salvo todos contra todos.
- **Editor de mapas en 3D** y evolución con poderes activos por defecto. Ver [EDITOR_MAPAS_3D.md](EDITOR_MAPAS_3D.md).
- **Online.** Duelo entre dos teléfonos por Wi-Fi, sin servidor. Ver [ONLINE_WIFI_43.md](ONLINE_WIFI_43.md). Falta probarlo con dos teléfonos.
- **Pantalla de carga.** Los consejos quedaban fuera de la pantalla; ya se leen.

- **Paso entre capítulos.** Al ganar, la propia batalla ofrece el capítulo siguiente. Una entrada breve, que se puede saltar, muestra la ruta en el mapa, al comandante, la misión y la unidad en 3D; después la misión empieza sola. Una misión a medias se reanuda sin repetir la entrada. Código: `CampaignInterlude.gd`, `CampaignBattleShell.gd` y `CampaignCards.gd`.
- **Refuerzos en el primer acto.** Tercera edición de las misiones: dron en C02, vehículo de infantería en C04 y C09, transporte blindado en C05, tanque en C08 y helicóptero de ataque en C10. El rival trae los suyos en C08, C09 y C10. Las partidas guardadas y los resultados de las dos ediciones anteriores siguen abriéndose. Tabla en `CampaignMaps.REINFORCEMENTS`.
- **Vista 3D del Arsenal.** Un modelo recién construido podía salir gris y descolocado; se dibuja una segunda vez.

Dificultad medida con partidas aleatorias guiadas (victorias sin refuerzos → con refuerzos): C08 27 % → 35 %, C09 18 % → 19 %, C10 0 % → 1 %. Son comparaciones entre ediciones, no una estimación de lo que ganará una persona.

- **Campamentos en batalla.** En alta calidad (la del teléfono) no se veían el montaje ni los impactos; ya se ven. Cada campamento pasa de 183–424 dibujos a 65–103 con la misma imagen (`test_camp_battle_model`). La IA los construye: de 1 a 6 por partida en cuatro partidas IA contra IA.
- **Suelos muy claros.** El sol quemaba la nieve y la arena. Parte de la imagen en blanco puro, antes → ahora: invierno 70 % → 1,2 %, desierto 47 % → 1,1 %, archipiélago 28 % → 2,3 %. Los otros biomas no cambian a la vista (`test_ground_sunlight`).
- **Edificios en batalla.** Vistos en una partida de archipiélago con su acabado final: taller, cuartel, base aérea, base naval, centro de drones y ciudades. En los 50 capítulos de la historia, todas las instalaciones que se muestran usan también el acabado final. Comprobado en ordenador.
- **Plantilla de infantería.** `test_infantry_camp_roster` prohibía los especialistas hasta que Edwin los aprobara. Ahora exige la regla aprobada: se entrenan en el cuartel y en ningún otro sitio.

- **Duelo por Wi-Fi.** Si se cierra el juego que creó la partida, el duelo se recupera desde Online con el mismo código. También se puede jugar en un mapa propio de dos mandos. Ver [ONLINE_WIFI_43.md](ONLINE_WIFI_43.md).
- **APK de 4eeebe4c3.** No llegó a generarse: la auditoría encontró scripts de taller de la base aérea y la naval, que dependían de otro ya excluido. El juego no los usa, porque carga los modelos ya horneados de `assets/buildings/finished`. Los 23 quedan fuera del APK y la auditoría los rechaza.
- **Costas.** Las puntas de tierra rodeadas de agua terminan en curva; antes un islote parecía una caja en el mar. Vale para todos los biomas y modos. Las carreteras conservan sus extremos rectos por los puentes (`test_coast_corners`).
- **Batalla en negro con OpenGL ES 3.0 (`pending-orders`): el fallo sale también sin el juego.** El 2-ene, un proyecto vacío de Godot 4.3 con un cubo ([ejecución 53343406587](https://github.com/edwinrodri12/Tarvoka/actions/runs/53343406587)) da el mismo error de 261 uniforms con SwiftShader y ES 3.0, con luz y sin ella, y el cubo no se ve. Con lavapipe y ES 3.1 se ve y no hay errores. No lo causa TARVOKA; es de Godot con ese emulador. Sigue sin comprobarse en un teléfono antiguo real.
  - Intento descartado: bajar `max_renderable_lights` de 32 a 16. En `21a09ec5` (run 51587684448, intento 2) siguen 49 errores `Fragment shader active uniforms exceed GL_MAX_FRAGMENT_UNIFORM_VECTORS (261)`, un `Scudo OOM` y la pantalla en negro. El cambio se retiró.
  - Intento descartado el 2-ene: bajarlo a 2. En la rama de ensayo `qa/es30-luces-20270102` (run 53269474824) siguen los mismos errores (142 apariciones en el logcat) y la batalla no aparece. El número de luces no es la causa; el juego no cambia.
  - En ese mismo intento pasan `active-battle` y `lifecycle`, normal y offline, con OpenGL ES 3.1.
  - Al fallar, el trabajo imprime los errores de shader y las últimas capturas rechazadas (`LOGCAT` y `TRACE`).
  - **El trabajo `pending-orders` usa desde el 2-ene `lavapipe` (ES 3.1).** Antes se decía que no, para no ocultar el defecto. Cambió al comprobar que con SwiftShader no se ve ni un proyecto vacío: esa prueba nunca llegaba a tocar una orden. El defecto con ES 3.0 sigue abierto y anotado aquí; ninguna prueba automática lo vigila ya.
- **Nombres de los edificios.** Salen de `scripts/ui/SiteNames.gd`: Cuartel, Taller de Blindados, Depósito de artillería, Base aérea… La lección de producción de la Academia compra una Guardia, no un Rastreador.
- **Pantalla de carga.** El consejo avanza desde el que se ve; antes podía repetirse.
- **Banco P0-10.** La copia congelada de la IA compra ahora con la misma lista que el juego (`tools/qa/p010_shared_purchases.py`). El resto de la copia no cambia y los seis estados finales siguen teniendo que ser idénticos.
- **APK entregado a Edwin:** `21a09ec` (sustituye a `7d9f264`). Falta su prueba en el S23.
- **Comprobaciones con cifras antiguas.** Varios flujos esperaban 32 unidades y 8 menús. Hay 36 unidades registradas (33 a la venta) y 9 menús con la pantalla de Wi-Fi. Las cifras nuevas son las que imprimió cada trabajo. La imagen sintética del ciclo de vida de Android dibuja ahora el botón de fin de turno donde lo busca la comprobación.
- **Siguen fallando sin relación con esto:** la imagen exacta del M04 frente a su referencia V1.2, la auditoría G11 V33 y la publicación del estudio de arte.

- **Equipos por Wi-Fi.** Hasta ocho puestos, con la IA en los libres. Ver [ONLINE_WIFI_43.md](ONLINE_WIFI_43.md). Comprobado con varios tableros en un ordenador, no con teléfonos.

- **Historia con vehículos y poderes.** El C01 tiene un carro de combate (y el rival, un vehículo) y el C03 un helicóptero que pasa sobre los escombros. Desde el C08, el líder usa su poder una vez por misión. Ver [EVOLUCION_43.md](EVOLUCION_43.md). La orden `power` se guarda en `history`: las partidas anteriores se abren igual.
- **C01.** Eliminar a todos los rivales también gana la misión (decisión de Edwin, 24-dic).

### Auditoría comercial y lote del 24 de diciembre (tarde)

Qué falta para vender el juego, por áreas: [AUDITORIA_COMERCIAL_43.md](AUDITORIA_COMERCIAL_43.md).

- **Rendirse y deshacer**, transportes de tropas en todas las batallas, inhibidores, submarinos ocultos con niebla, tres niveles de dificultad y tamaño de textos.
- **Duración de la batalla.** 15, 25 o 40 rondas, o sin límite. Al terminar decide la puntuación (`RoundLimit.gd`).
- **Equilibrio.** Poderes y compensación del segundo jugador medidos en partidas IA contra IA. Cifras en [EVOLUCION_43.md](EVOLUCION_43.md).
- **IA.** Ahorra para unidades pesadas y mejora antes su taller. Mejorar antes las ciudades se probó y se quitó: perdía más duelos (16–12 y 19–11 a favor de no hacerlo, 40 duelos con y sin niebla).
- **Historia.** Tras dos derrotas se puede seguir; el capítulo perdido queda pendiente (`CampaignHelp.gd`). Los códigos internos de unidad ya no salen en los textos.
- **Academia.** Ocho lecciones sobre el mapa 3D y a tamaño grande. Antes el tablero medía unos 120 píxeles y era plano.
- **Niebla.** El terreno sin explorar se ve como bruma, no en negro.
- **Ubicar.** Objetivos y Alertas abren el mapa 3D en el sitio elegido, con una señal. Antes volvían al mapa sin señalar nada.
- **Ficha de edificio.** El nombre no se veía.
- **Menú inicial.** Las nueve opciones caben sin desplazar. En la prueba de Android, el toque de «Ajustes» caía en «Academia»; ahora cae en Ajustes. La referencia de `check_android_menu_hud_clear.py` está calculada con los colores del tema: hay que cambiarla por una captura revisada.

### Turno rival sin congelar y partidas que no se podían guardar

- **La IA piensa en otro hilo** (`AIThinking.gd`) cuando se juega en 3D. Antes el turno rápido lo calculaba todo en el hilo de la pantalla: en un 4 contra 4 avanzado, varios segundos por mando. `test_ai_background` exige la misma batalla con y sin hilo. El teléfono que crea una partida Wi-Fi también lo hace, orden a orden (`LanMatch.computer_in_background`).
- **IA más rápida con las mismas decisiones.** Los rayos de visión se calculan una vez (`Visibility.DIAMONDS`) y las rutas se recuerdan de una orden a la siguiente (opción `memory` de `BasicAI.step`). 4 contra 4 con 99 unidades: 79 → 42 ms por orden. Huella idéntica de órdenes y estado final en 2v2, 3v3, 4v4, 1v2, 1v3, ffa y ffa6. Medido en ordenador.
- **Partidas que no se podían guardar (corregido).** Con niebla, si un enemigo ya visto subía a un transporte fuera de la vista, `SaveCodec` rechazaba la partida entera: ni autoguardado ni guardado manual. Lo destapó el corpus de semillas de la CI. `test_save_every_order` juega batallas completas y comprueba que cada orden se puede guardar y leer.
- **Ajustes de sonido:** se guardan solos.
- **Mapa de la historia.** Cinco relieves propios, uno por acto (`tools/art/story_maps.gd` → `assets/ui/story/`), también en el paso de un capítulo a otro. El tramo superado va en verde y la leyenda dice «Bloqueado» en lugar de «pendiente».
- **Letras de las órdenes.** Muchas misiones dicen «Con D lee el pulso norte». La ficha, la transición y la misión explican ahora cada letra a partir de los datos (`CampaignCards.key`).
- **Retratos.** El recorte del atlas enseñaba una franja del retrato vecino y se ampliaba desde 160 × 113. Ahora son los mismos retratos aprobados, recortados dentro de su marco y ampliados (`tools/art/commander_portraits.gd`, `ART_SOURCES.md`).
- **Sala Wi-Fi.** Explica el código, muestra a cada comandante y no anuncia puestos libres cuando están todos ocupados.
- **Editor y objetivos.** El dinero inicial usa los mismos nombres que la paleta («Tú», «Rival 1»). «Alertas 13» en el primer turno eran tareas: ahora dice «Por hacer».
- **CI de 7c188b0:** 133 correctas, 2 omitidas y 5 fallos, todos ya conocidos: build, benchmark, native, launcher-native-qa y pending-orders. El trabajo de corpus que destapó el fallo de guardado ya pasa.
- **Batalla en negro con OpenGL ES 3.0, hipótesis sin comprobar:** el límite de 261 no debería contar los bloques de uniforms, según la especificación. SwiftShader 4.0 podría contarlos. Hace falta un teléfono antiguo real.
- **Cierre del juego en el turno rival (corregido).** En Godot 4.3 una lista `const` o `make_read_only()` se lee a través de una casilla compartida: si dos hilos la leen a la vez, uno recibe el valor del otro o el programa se cierra. La IA piensa en otro hilo desde 7c188b0, así que **los APK de 7c188b0 y 96a6d91 pueden cerrarse en el turno rival**. En ordenador, `test_ai_background` se caía en una de cada cuatro pasadas; ahora pasa 20 de 20, con las mismas decisiones y la misma velocidad. Las 50 listas que alcanza la IA son `static var`. `test_shared_tables` recorre los scripts y falla si aparece otra. Regla: **ninguna lista `const` en un script que use `BasicAI`.** Los diccionarios sin listas dentro no tienen el problema.
- **Líderes.** Los ocho entre 45 % y 56 % en 448 partidas IA contra IA. Cambian Turquesa, Escarlata, Verde y Solar; las misiones guardadas conservan sus cifras (`power`, `power2`). Ver [EVOLUCION_43.md](EVOLUCION_43.md).
- **CI de 1656e81:** 132 correctas, 2 omitidas y 6 fallos. `build`, `native`, `launcher-native-qa` y `pending-orders`, por las causas ya conocidas. `narrative-contract` leía `const FACTIONS` como texto: adaptado. **`benchmark` era mío**, no heredado: 7c188b0 subió de 16 a 40 las rutas que recuerda la IA. Vuelve a 16 (y 8 los campos de aproximación), con la misma velocidad y sin tocar la prueba.
- **Banco P0-10, comparación A/B.** La referencia pasa de 51e946932 a d420aa7, la IA anterior a su aceleración. La antigua no compila con reglas aprobadas después (submarinos ocultos, ahorro para tanques). En ordenador, 72 muestras y los seis estados finales idénticos. Sustituye a `p010_shared_purchases.py`, eliminado.
- **CI de 96a6d91:** 10 fallos. Cinco conocidos. `rules` y `ui-smoke` venían de los retratos nuevos: sin recursos importados se usaba el recorte antiguo; corregido en `VisualStyle._raw_portrait` y comprobado en un árbol sin importar. `update-emulator` (Godot abortó al importar), `active-battle` y `lifecycle` (el emulador no respondió) fallaron por la infraestructura: hay que verlos pasar en el commit siguiente.

### Dificultad, final del capítulo 50 y venta (25 de diciembre)

- **Cuatro niveles.** Recluta, Soldado, Veterano y Estratega en la escaramuza, los mapas propios, la sala Wi-Fi y la historia, con una sola preferencia (`Difficulty.gd`). Valores, medidas y lo que se probó sin éxito: [DIFICULTAD_43.md](DIFICULTAD_43.md).
  - En escaramuza solo cambia cómo decide el rival (`AIStrategist.gd`). Soldado decide exactamente igual que antes: la misma huella en un 4 contra 4 avanzado.
  - En la historia cambian las rondas y el ataque del rival (`CampaignLevel.gd`). El nivel va en la primera orden de `history` (`nivel:`): las misiones anteriores se abren como Soldado.
  - Las 50 misiones tienen una ruta ganadora probada en los cuatro niveles (`tests/campaign_level_routes.gd`).
- **Final del capítulo 50.** Los tres desenlaces siguen igual. Después, un epílogo deja abierta la segunda parte (`CampaignEpilogue.gd`, `CampaignFinale.gd`; apartado 5.1 de `CAMPAIGN_STORY_50.md`). Se puede saltar y repetir desde el mapa. Falta que Edwin lo apruebe.
- **Mapa de la historia con el texto muy grande.** El selector de nivel empujaba los emblemas fuera de la pantalla. Con poca altura se ocultan los emblemas.
- **Comprobado en ordenador:** 336 pruebas; solo fallan las que ya fallaban o necesitan un entorno especial. Nada de esto se ha probado en un teléfono.
- **CI de d58ab2b:** 133 correctas, 2 omitidas y 5 fallos. `build`, `native`, `launcher-native-qa` y `pending-orders`, por las causas ya conocidas. `production` pasó sus pruebas y falló al subir el resultado (`ENOTFOUND`, red de GitHub).

- **CI de 87a3c5b:** 133 correctas, 2 omitidas y 5 fallos: los cuatro conocidos y `active-battle`, porque el emulador no respondió a `wait-for-broadcast-idle`.

### Bordes, nombres en el mapa, pausas para vídeos y misiones cortas (25 de diciembre)

- **El terreno se cierra en sus bordes.** Se veía el hueco bajo la tierra en el límite del mapa y de la niebla (`BattleTerrain3D._append_cut_earth`, `test_land_edges`). Las carreteras que llegan al borde salen del mapa.
- **Nombres de los objetivos de la historia.** No se tapan entre sí ni con las unidades (`CampaignObjectiveOverlay.spot`). `test_objective_names` lo mide en las 50 misiones a 1544 × 720; necesita OpenGL.
- **Pausas para vídeos.** `AdBreak.gd` marca cuándo iría cada una. Sin el complemento de anuncios no hace nada. Ver [VENTA_43.md](VENTA_43.md).
- **C11, C18 y C41** se ganaban en el primer turno. Tienen una edición nueva; las partidas empezadas conservan la suya. Qué cambia: final del registro de `CAMPAIGN_STORY_50.md`. Medidas: [DIFICULTAD_43.md](DIFICULTAD_43.md).
- **Para el jugador simulado, C25, C27, C28 y C44 son las más difíciles** (ninguna victoria en 64 partidas). Tienen ruta ganadora con rondas de sobra. Falta que las pruebe una persona.

### Ranuras de guardado (25 de diciembre)

- **Una automática y cinco a mano** (`SaveSlots.gd`, `SavedMatchesMenu.gd`, `test_save_slots`). La ranura 1 es el archivo de siempre: nadie pierde su partida.
- **Guardar con un toque** no reemplaza nunca otra batalla: usa la ranura de esta o la primera libre. Con las cinco ocupadas se elige. Reemplazar siempre se pregunta.
- **Defectos corregidos de paso:**
  - GUARDAR PARTIDA no daba ninguna señal de haber guardado.
  - Con niebla, la miniatura de la partida guardada enseñaba todo el mapa y las unidades del rival. Ahora dibuja lo mismo que el radar.
  - «Más opciones», en la escaramuza, sacaba de la pantalla y dejaba el mapa vacío. Todo lo que ofrecía ya está en la propia pantalla: el botón se ha quitado.

### Copia del progreso a otro teléfono (25 de diciembre)

- **Partidas guardadas → LLEVAR A OTRO TELÉFONO.** El progreso viaja en un texto que se copia y se pega: historia, ayudas, nivel, seis batallas y mapas propios. Sin internet, permisos ni cuenta (`SaveTransfer.gd`, `SaveTransferPanel.gd`, `test_save_transfer`).
- **Hace falta para vender una versión sin anuncios con otro nombre de paquete:** no comparten partidas ([VENTA_43.md](VENTA_43.md)).
- **No borra nada.** Antes de cambiar algo enseña qué trae y qué reemplaza, y se elige por partes. Lo que es más antiguo que lo de este teléfono sale sin marcar. La última copia se puede deshacer.
- **Cada archivo se lee con sus propias reglas** antes de salir y antes de guardarse. Un código cortado, cambiado o de otra versión se rechaza y se dice por qué.
- Una historia entera ocupa unas 7.400 letras. El límite es 60.000: si no cabe todo, se quedan fuera los mapas más antiguos y se avisa.
- **Sin comprobar en un teléfono:** el portapapeles de Android y qué aplicaciones recortan el mensaje.

### Carreteras, puentes, orilla y suelo de los edificios (25 de diciembre)

- **Las carreteras son carreteras.** Antes cada casilla era una losa suelta. `BattleRoads3D.gd` une las casillas con curvas, cruces, líneas, finales rectos y plazas (`test_battle_roads`, 12.471 comprobaciones). Sobre el agua sale un puente.
- **Orilla con espuma** alrededor de la tierra. Falta mirar el delta costero y la selva tropical con ella.
- **Los edificios ya no se hunden.** El suelo bajo cada edificio es plano y a su altura.
- **Coste en ordenador:** 24 × 18, entre 56 y 103 ms (antes, entre 73 y 118). 48 × 36, entre 362 y 392 ms (antes, entre 359 y 395).
- **CI de 06c4558:** 130 correctas, 2 omitidas y 8 fallos: los cuatro conocidos, un emulador que no arrancó y tres míos. `test_official_brand_menus` no conocía el archivo que recuerda la ranura de cada batalla. Corregido en fbaff70.
- **CI de f3818f1:** 134 correctas, 2 omitidas y 4 fallos, los conocidos: `build`, `launcher-native-qa`, `native` y `pending-orders`.

### Letra, nombres, minimapa y editor (25 de diciembre)

Repaso de cada pantalla, abierta con sus propios botones, en 1544 × 720 y 1280 × 720 y con los tres tamaños de texto.

- **«Muy grande» agranda de verdad.** Al subir el tamaño, varias pantallas creían estar en un teléfono pequeño y encogían la letra. Ahora los márgenes dependen del espacio y la letra solo se reduce con el tamaño normal (`BattleViewMode.small_letters`).
- **Letra pequeña.** Los textos de 10 a 12 puntos suben a 13 o 14. Queda la leyenda del mapa de reconocimiento (11).
- **`test_large_letters`** abre los menús, la batalla, la base, la compra y el centro de mando. Comprueba que nada se sale, que nada se corta y que cada texto crece.
- **Nombres de facción.** Los mensajes dicen el nombre de cada bando, no «Azul» y «Rojo» (`FactionIdentity.team_name`). Primer turno: «Empiezas tú» o «Empieza el rival».
- **Coordenadas y tildes** corregidas en fichas, avisos y pestaña de evolución.
- **Minimapa** solo cuando parte del mapa queda fuera de la vista.
- **Alcances fantasma (corregido).** Al empezar una batalla se pintaban las casillas azules de la primera unidad sin haberla elegido: tocarlas no hacía nada.
- **Presentación de unidades.** La nota cruzaba la línea diagonal. Los nombres largos ocupan ahora dos líneas.
- **Niveles de dificultad.** Con letra muy grande salía «SOLDAD» y «ESTRATE».
- **Editor.** Se abre con el mapa entero y la cuadrícula puesta. Antes quedaban fuera casi cuatro columnas y la cuadrícula desaparecía al segundo trazo. Dibujarla en 48 × 36 baja de 189 a 3,8 ms (`test_map_editor_view`).
- **Sin comprobar en un teléfono.** Falta decidir si «Grande» debe ser el tamaño inicial en teléfonos.

### Movimiento en la historia, niebla, montañas y unidades apoyadas (25-dic, tarde)

- **Historia y Academia en movimiento (5b940d8b4).** Las unidades marchan, giran, disparan y caen a la vista en los 50 capítulos y en la Academia, con sus sonidos, y el último golpe se ve antes del informe. También se ven en todos los modos los poderes de los líderes, las reparaciones y la pérdida de vida por falta de combustible. Nada de esto entra en el estado guardado. Pruebas: `test_story_motion` (72.758 comprobaciones) y `test_story_motion_screens` (191).
- **Ficha de radio.** El primer mensaje de cada capítulo tapaba medio mapa con una ficha vacía. Corregido.
- **Suelo.** El asfalto ya no se traga botas, ruedas ni la sombra de los aviones, y el mar no tiene costuras cada siete casillas.
- **Unidades apoyadas en el suelo.** Todas las terrestres se dibujaban 0,43 por encima de su sombra y el destructor volaba sobre el agua. Ahora cada familia usa la distancia medida de su modelo (`SOLES` en `BattleTerrain3D.gd`). El soldado espera a la puerta del edificio en vez de hundirse en el tejado, el vehículo no se queda en equilibrio en la punta de la montaña y quien sube una montaña sigue la roca. `test_ground_details` (46 comprobaciones).
- **Antes de eso, ya en GitHub:** montañas de roca continua (456530bc9), bosques por bioma que dejan sitio a las unidades (d82ca7dca) y niebla de guerra nueva (9bd19cbd5). El delta costero y la selva tropical se miraron con la vegetación nueva y están bien. CI de 9bd19cbd5: 134 en verde, 2 omitidos y los 4 fallos ya conocidos.
- **Comprobado.** Para 5b940d8b4, 448 pruebas en este PC: solo fallos ya conocidos. Para las unidades apoyadas, solo las 24 pruebas más cercanas y `test_ground_details`, todas bien.
- **Sin comprobar.** Regresión completa de las unidades apoyadas, decisiones de la IA contra la referencia, compilación de todos los scripts, las tres pruebas al estilo de la CI, la CI de estos commits y cualquier teléfono.

### Batallas sin pausas y modelos definitivos en todas las calidades (26-dic)

- **Escaramuza en movimiento (b5d9b39ab).** Lanzacohetes, antiaérea y aviones recorren su camino y rodean las montañas. Antes el rival aparecía en su destino.
- **Turno rápido del rival (8e1488fbc).** Se cuenta sobre el mapa, también con niebla y con varios rivales, y un toque lo salta. `test_told_turn` (702 comprobaciones). En este PC los turnos más largos duran entre 3,8 y 6,2 s.
- **Comprobado hasta ahí.** Regresión de 350 pruebas sobre 4f4c8e74e y de 389 sobre 8e1488fbc: solo fallos conocidos. Las decisiones de la IA coinciden con la referencia. CI de 8e1488fbc: 136 en verde, 2 omitidos y los 4 fallos conocidos. APK de ese commit entregado en Descargas (ejecución 51882650087).
- **Una malla por unidad.** Las 36 unidades vienen hechas de antemano, con su acabado definitivo y animadas por el mismo código. Con 72 unidades de los 36 tipos, abrir la batalla baja de 59 a 6 s y cada fotograma, de 156–206 a 17–24 ms. Cómo funcionan, cómo se hornean y qué hace Godot 4.3 con ellas: `docs/MODELOS_DE_UNIDADES.md`.
- **Las mejores versiones en todas las calidades.** La calidad normal y el ahorro de batería usan ya las mismas unidades y edificios que la alta: de 60–72 a 17–18 ms por fotograma, y abrir baja de 13 a 5,5 s. A cambio, la memoria de vídeo sube de 51 a 104 MB. Los modelos reducidos solo se usan si falta un archivo; sus pruebas empiezan con `tests/reduced_models.gd`.
- **Pausa al ver algo por primera vez.** La tarjeta gráfica compila un programa por cada tipo de pintura, y eso paraba la imagen hasta un tercio de segundo. Ahora se dibuja una mota de cada tipo detrás de la pantalla de carga (`BattleWarmup3D.gd`). En una partida pequeña, la carga dura unos 9 s la primera vez tras instalar y 2,3 s las siguientes.
- **Capítulos.** Se abren y se cierran detrás de una ficha con el título y las órdenes (`StoryCurtain.gd`, `ChapterCard.gd`), que responde al toque al instante. Con las unidades nuevas, el capítulo 9 pasa de 82 a 18 ms por fotograma.
- **Tablero plano escondido.** El capítulo 1 y la Academia seguían dibujando el tablero 2D antiguo debajo del mapa 3D. Sin él, el capítulo 1 pasa de 28 a 16,5 ms por fotograma (`TouchBoard.covered`).
- **Tienda, Arsenal y miniaturas.** Enseñan las mismas unidades que la batalla. El tanque tarda 0,12 s en aparecer en vez de 2 s. Las miniaturas son nuevas, sin techos quemados por la luz.
- **Piezas mal hechas.** El tanque y la guerra electrónica se veían casi negros porque sus piezas recibían la luz por dentro. También había techos y ruedas huecos. Las fábricas originales no se han tocado.
- **Caídas de aviones.** El caza desaparecía un cuarto de segundo al recibir el disparo, el dron explotado dejaba su sombra en el suelo y el bombardero caía sin fuego. Corregido.
- **Letreros invisibles.** Un texto cuya caja es más baja que una línea no se dibuja: por eso no se veía «CAPÍTULO NN · FACCIÓN».
- **Pruebas nuevas.** `test_finished_units` (9.676 comprobaciones con ventana), `test_battle_warmup` (779) y `test_story_curtain` (166; necesita perfil aislado).
- **Al medir en este PC.** Desde el código fuente, los sonidos se fabrican durante los primeros 14 s y meten tirones de hasta medio segundo; el APK los lleva hechos. El controlador Intel se queda colgado a veces al cerrar, con la prueba ya terminada: no es fallo del juego.
- **Sin comprobar.** Nada de esto se ha probado en un teléfono.

### Niebla sobre las montañas y mapas por puntos (26-dic, tarde)

- **Montañas en la niebla.** Una montaña a medio descubrir salía cortada, con una repisa transparente en el borde. Ahora sale entera: la niebla sigue el suelo casilla a casilla, sube por la roca y baja como una cortina hasta el agua, así que ya no queda una franja oscura entre la niebla y el mar. Reconstruir el mapa tras mover cuesta lo mismo que antes (25–42 ms según el tamaño; antes 27–32). Lo hacen `BattleSight3D.gd` (`lay` y `spread`), `BattleStudioMountain3D.gd` y `mist.gdshader`; `test_battle_sight` tiene 9.357 comprobaciones.
- **Mapas al azar sin edificios o sin repetidores.** En «mapa al azar», entre el 0,2 % y el 3 % de los mapas dejaba en el agua una casilla fija de edificio o de repetidor, y la partida empezaba sin ninguno. Ahora ese puesto pasa a la tierra más cercana de su mitad, igual para los dos bandos (`Scenarios.moved_posts`). Comprobados 1.080 mapas, 180 por tamaño: ninguno falla. El terreno no cambia: las semillas, los códigos de mapa y las partidas guardadas siguen valiendo.
- **Repetidores dentro de un edificio.** Con el ejército de conquista (el que viene puesto) y «Control territorial», el repetidor y el edificio compartían casilla en casi todos los mapas de 10 × 8 y en cerca de la mitad de los de 24 × 18. Ya no ocurre en ningún escenario ni tamaño. `test_random_world` lo vigila.
- **CI de 4b65978a0.** 136 en verde, 2 omitidos, 1 cancelado (la descarga del repositorio se quedó colgada en la máquina de GitHub) y 10 en rojo. Cuatro son los conocidos. Los otros seis eran de pruebas y herramientas:
  - `city-v7-live-3d-zoom` y `fleet` miden los modelos reducidos, que ya no se usan: ahora los piden con `tests/reduced_models.gd`, igual que otras tres mediciones del cuartel general y del taller.
  - `combined` y `motion` avisaban de una unidad retirada, encogida hasta cero (`det == 0`): corregido en `UnitBody3D._carry`.
  - `engineer-live-battle` busca un texto exacto en `BattleTerrain3D.gd`, que ha vuelto a su sitio.
  - `studio` usa una herramienta de A08 que buscaba la identidad en el flujo de trabajo; está en `.github/scripts/tarvoka-studio-identity.sh` desde e27135dd2.

### Campamentos en una sola malla (26-dic, noche)

- **Montar un campamento congelaba la partida.** Hacer uno por primera vez costaba de 0,3 a 0,7 s, y dibujar el primero hasta 2,8 s (medido con otras pruebas en marcha). Cada uno eran de 65 a 103 dibujos. Ahora vienen hechos, como las unidades: una malla y su sombra, en todas las calidades. En una batalla de 15 unidades y 5 campamentos el fotograma en calma baja de 14,0 a 6,4 ms, y la pausa al disparar a uno, de 507 a 38 ms (este PC, calidad alta).
- **Se ven igual**, salvo dos lámparas de taller que iluminaban la casilla entera. Detalle, medidas y cómo hornearlos en `docs/MODELOS_DE_UNIDADES.md`.
- **Historia con ahorro de batería.** Las unidades ya no se leían por adelantado y la primera de cada tipo paraba la partida. Corregido en `CampaignNativeBoard3D.gd`.
- **Pruebas.** `test_finished_units` compara cada campamento con sus piezas y lo sigue mientras se monta (10.186 comprobaciones con ventana). `test_battle_warmup` derriba uno y monta otro. `test_camp_battle_3d` pide ahora el modelo acabado, no el reducido.

### Toques y órdenes sin tirones, y batallas que abren antes (26-dic, noche)

Tocar una unidad, elegir destino y confirmar rehacía casi todo, aunque no hubiera cambiado. Tiempo del código en este PC, en calidad alta (el toque + el fotograma siguiente, de media):

| | 16 × 12, 15 unidades | 48 × 36, 60 unidades, niebla |
|---|---|---|
| Tocar una unidad | 15 + 26 → 7 + 5 ms | 24 + 44 → 9 + 5 ms |
| Elegir destino | 9 + 30 → 6 + 6 ms | 30 + 47 → 16 + 7 ms |
| Confirmar | 40 + 36 → 26 + 9 ms | 127 + 61 → 84 + 15 ms |
| Cada fotograma en calma | 3,4 → 1,2 ms | 4,4 → 1,7 ms |
| Tener la batalla montada | 2,1 → 0,8 s | 3,1 → 1,1 s |

- **Lo que no se ve no se dibuja.** Detrás del mapa 3D seguían refrescándose el tablero plano, su minimapa y sus paneles (`Main.gd`, `TouchBoard.covered`).
- **Lo que no cambia se conserva.** Edificios y repetidores pasan de una escena a la siguiente (`BattleUnitTransfer3D.gd`). Las barras de vida se mueven sin volver a dibujarse (`UnitStatusOverlay3D.gd`). El campo de juego, la visión y las alturas del suelo se calculan una vez (`Rules.field`, `Visibility._sight`, `BattleTerrain3D._survey`).
- **Suelo, roca y bruma ya dibujados.** Son 30 imágenes en `assets/ground` (1,6 MB). Antes se pintaban punto a punto al abrir. Si se cambia su dibujo hay que repetirlas con `tools/bake_ground_pictures.gd`, sin ventana; `test_ground_pictures` avisa de cuál está vieja.
- **Edificios sin maqueta previa.** Al abrir se fabricaban la ciudad, el cuartel y la capital reducidos para tirarlos enseguida.
- **Lanzacohetes.** Su animación buscaba unas 300 piezas por su nombre en cada fotograma: de 4,1 a 1,6 ms, con los mismos movimientos (`G11FinishV2.part`).
- **La IA decide lo mismo y tarda entre un 16 y un 33 % menos.** Misma huella en 2v2, 3v3, 1v2, 1v3, todos contra todos y 4v4.
- **Pruebas.** `test_light_orders` (12.177 comprobaciones con ventana) compara todo lo que se guarda con lo mismo calculado de cero. `test_unit_model_reuse` incluye ya edificios y repetidores (27.661) y `test_finished_buildings`, los que se hacen sin maqueta (4.656).
- **CI de ecaa63012.** 144 en verde, 2 omitidos y 6 en rojo: los 4 conocidos, y `contract` y `navigation`. Estos dos buscaban la identidad de A08 en un archivo del que ya se había mudado; corregido en 12d7fcbe6.
- **Sin comprobar.** Nada de esto se ha medido en un teléfono.

### Convoy y evacuados a la vista, y barridos (26-dic)

- **Capítulo 4.** El convoy es un camión civil (`CivilianModels3D.lorry`) que rueda hasta la casilla ordenada, gira las ruedas y rodea el bosque por la casilla de en medio. Se oye el motor.
- **Capítulo 5.** Los evacuados son dos familias distintas (`CivilianModels3D.people`) que andan sin que resbalen los pies. La que llega sale del mapa.
- **Quién se mueve.** Solo quien acaba de recibir la orden. Una misión que se abre o se retoma enseña a cada uno en su sitio, y con ahorro de batería llegan de golpe. El informe espera a que terminen (`CampaignNativeBoard3D.showing`).
- **La misión no cambia:** ni reglas, ni guardado, ni lo que se guarda en `history`.
- **Pruebas.** `test_story_civilians` (505 comprobaciones, con ventana y sin ella) recorre los dos capítulos en el mapa viejo y en el nuevo. Las capturas de C04 y C05 mueven ahora el reloj a mano.
- **Barridos.** 299 pruebas sobre 1e6417f7d y 575 sobre eec5b9c99, y las 31 de la historia sobre este bloque. Ningún defecto del juego: quedan los fallos ya conocidos y las pruebas que necesitan argumentos o variables de entorno. `test_lan_restore_menu` choca por el puerto en paralelo y pasa sola.
- **Dos pruebas al día.** `test_r1_site_template_cache` y `test_r1_static_mesh_batching` buscaban las maquetas de los edificios en una batalla normal, que desde eec5b9c99 ya no las fabrica. Ahora las piden.
- **Repaso de pantallas.** En la Academia, el botón que pide la lección va el primero: con la letra más grande quedaba fuera de la vista. En el centro de mando, «Evolución y poderes» solo se pone verde con el poder listo. La fragata, que se veía más corta que la corbeta, queda entre esta y el destructor.
- **Carreteras de un carril.** En los mapas «Todo al azar», los caminos que corrían juntos formaban manchas de asfalto. La tercera edición del generador los deja en una casilla. Las partidas guardadas conservan su mapa. Los códigos de mapa y las partidas por Wi-Fi de un APK anterior piden la misma versión.
- **IA en mapas grandes.** Veterano contra Soldado: en 40 × 30 gana 8 de 8, en 29–38 rondas. En 48 × 36 gana 3 de 8 en 40 rondas y en las otras 5 va muy por delante. Busca el contacto y conquista también en los mapas mayores. En 48 × 36, con 60 unidades, el turno entero del rival se piensa en 0,9–1,7 s en este PC (antes 2,7–4,8 s) y la orden más lenta pasa de 1,1 a 0,1 s. Decide exactamente lo mismo: al buscar qué edificio tomar, ya no mide los que quedan demasiado lejos para compensar.
- **Memoria.** Partida de 24 × 18 en calidad de móvil, en este PC: 189 MB propios y 122 MB de vídeo. No crece tras 30 rondas, 8 aperturas de batalla y 8 capítulos de historia. Falta medirla en el S23.
- **Botones.** Pulsados todos los de los menús, los ajustes, la batalla y el centro de mando: ninguno se queda sin hacer nada.
- **CI de ca8af79e0.** 148 en verde, 2 omitidos y los 4 fallos conocidos. `contract` y `navigation` vuelven a pasar.
- **Las otras 285 pruebas.** Primera pasada completa en este PC de las que solo ejecuta GitHub: ningún defecto del juego. No pasan aquí las que piden argumentos o un APK, las ya conocidas y cinco del Estudio web (`test_a06_transport`, `test_city_shared_visual_presence`, `test_hq_v24_main_pages_studio`, `test_m08_shared_studio_v15`, `test_m04_shared_studio_v13`), que no va dentro del juego.
- **Flujo nuevo.** `regression-43.yml` ejecuta las 61 pruebas de `tests/regression_43.txt`, que ningún otro ejecutaba. Al añadir una prueba nueva, apuntarla ahí. Pasan sus cuatro partes: la CI de 68588b7bd deja 154 en verde, 2 omitidos y 3 fallos conocidos.
- **Avisos a pantalla completa.** La bandera ⚑ lleva el número de unidades propias a punto de perderse, sin munición o sin combustible; al tocarla se abre la lista. Los drones FPV, la munición merodeadora, el USV y el UAV salen de fábrica con 2 a 4 puntos de vida y aparecían como «VIDA CRÍTICA» recién comprados: ahora solo avisa la unidad herida (`QuickUnitNavigation.wounds`).
- **Pausa al descubrir terreno con niebla.** La primera montaña, carretera, bosque, base aérea o puerto que aparecía en la partida detenía la imagen de 600 a 900 ms, una vez por instalación. Ahora se prepara en la pantalla de carga (`BattleWarmup3D._in_the_fog`), que la primera vez tarda casi un segundo más. En 18 mapas con todo explorado no queda nada sin preparar; `test_battle_warmup` lo vigila en cuatro.
- **Partidas largas.** Ocho partidas de siete rondas dando las órdenes con toques: duelo, 2v2, 3v3, 1v2, 4v4 y todos contra todos, de 16 × 12 a 48 × 36, en ocho biomas, con y sin niebla. 285 órdenes, ningún error, la memoria se queda en 250 MB y 162 MB de vídeo. Los cuadros de hasta 320 ms que se anotaron aquí salieron de medir varias partidas a la vez. Medido a solas el 2 de enero, en 4v4 de 48 × 36 con 60 unidades: confirmar una orden cuesta 46 ms (la peor, 52), el cuadro entero unos 55 ms, y en el turno del rival 3 de 758 cuadros pasan de 74 ms (el peor, 88).
- **Pruebas sin ejecutar.** `test_armored_workshop_lod_policy` pasa. Las otras siete que faltaban no son del juego: las crean los flujos del Estudio web.
- **Sin comprobar.** Nada de esto se ha visto en un teléfono.

### 2 de enero de 2027: música nueva de Codex

- **Pulso táctico.** Integrada `audio/pulso-tactico-43` (3e62a0392): 43 pistas nuevas con los mismos nombres y contextos. Las 43 huellas coinciden con `docs/OST43_MASTERS.sha256`. La música baja de 74,9 a 51,4 MB.
- **Resultado en pantallas bajas.** Integrada `faro/qa-compact-result-20261229` (1da916796): quién gana se lee sin desplazar.
- **Pruebas.** Las 16 de música y resultados se han ejecutado: 15 pasan y `test_sfx_populated_save_state` necesita un entorno que solo prepara GitHub. Pasan las 25 de `tools/music`.
- **Sin comprobar.** Nadie ha escuchado la mezcla en un teléfono.

### 2 de enero de 2027: inglés, Android 16 y escenas de la historia

- **Inglés.** El juego entero en español e inglés: 4.017 textos en `scripts/lang/English.gd`, buscados por `Words.gd`. El español sigue en el código y en los guardados; la traducción ocurre al dibujar. Ajustes permite elegir; «automático» sigue el idioma del teléfono. Lo que se dibuja a mano (`draw_string`, `append_text`) pasa por `Language.say`. `tools/lang/untranslated.py` falla en `regression-43.yml` si un texto nuevo no tiene inglés.
- **Android 16.** `qa/android16-20270102`: librerías de 16 KB, APK de prueba `com.edwinrodri12.tarvoka.android16` y AAB con clave de usar y tirar, los tres compilados ([ejecución](https://github.com/edwinrodri12/Tarvoka/actions/runs/53262990650)). En el emulador se abre en horizontal. El aviso de pantalla completa de Android se tragaba el primer toque de la prueba; `android16_smoke.sh` ya lo quita, y en la [segunda ejecución](https://github.com/edwinrodri12/Tarvoka/actions/runs/53268627289) el toque abre Ajustes, Atrás vuelve y el juego se reanuda.
- **Escenas de la historia.** Antes de cada misión, la cámara vuela sobre su mapa mientras el líder habla: la tierra, uno o dos objetivos con su rótulo y las tropas que llegan (`CampaignFilm3D.gd`, plano `field` de `CampaignInterlude.gd`). Usa el tablero que ya está construido. Un toque completa la frase o pasa a la siguiente; SALTAR empieza la misión. Con ahorro de batería sigue la tarjeta de antes. `test_campaign_film` comprueba que el tablero, las unidades y la misión quedan idénticos.
- **Por qué la bruma no es la del motor.** Activarla pedía otra versión de cada material y detenía el primer cuadro más de un segundo. Es una lámina sobre la tierra de alrededor.
- **Textos.** Las unidades se nombran «Guardia (5,10)» en los avisos, la lista del ejército, la ficha y Evolución: antes se veía el código interno («P0_4_9»). La academia y las misiones conservan sus letras (`UnitRoles.called`). Corregidos plurales como «1 turnos».
- **Emulador en español.** Las máscaras de la portada son del juego en español y el emulador está en inglés. Las pruebas fijan el idioma de la app con `cmd locale set-app-locales`. En la [ejecución 53270631703](https://github.com/edwinrodri12/Tarvoka/actions/runs/53270631703) pasan `active-battle` y `lifecycle`, con red y sin ella; `pending-orders` sigue igual. Dos de tres veces el emulador agotó los 60 s de `wait-for-broadcast-idle` antes de abrir el juego: la espera pasa a 180 s y la comprobación no cambia.
- **Ficha y privacidad.** Borradores en español e inglés en [FICHA_TIENDA_43.md](FICHA_TIENDA_43.md), con siete capturas por idioma en `docs/tienda`. Nada publicado.
- **Carreteras sueltas.** Uno de cada cinco mapas al azar dibujaba trozos de carretera que no llevaban a ningún sitio. Cuarta edición del generador (`RandomWorld._join`): ninguno en 4.320 mapas. Las partidas guardadas conservan su mapa. Los códigos de mapa y el Wi-Fi piden la misma versión en los dos teléfonos (`LanMatch.PROTOCOL` 5).
- **Pantalla negra al volver al juego.** Al salir y volver deprisa, el juego podía quedarse en negro hasta salir otra vez. Godot 4.3 no espera al cuadro en curso cuando Android retira la superficie: `eglSwapBuffers` falla y `GLSurfaceView` la da por mala para siempre. `tools/android/SurfaceGuard.java` espera a ese cuadro y, si tarda más de 1,5 s, rehace la superficie. Entra en el APK normal, el de pruebas y el de Android 16 a través de `prepare_android16.py` (`--guard-only` en los dos primeros), sin tocar el motor. Ensayo en ocho emuladores con 60 regresos cada uno: [sin la protección](https://github.com/edwinrodri12/Tarvoka/actions/runs/53279124549), 6 pantallas negras en 222 regresos; [con ella](https://github.com/edwinrodri12/Tarvoka/actions/runs/53281542948), ninguna en 471. El ensayo con ella tiene un fallo de otra clase: una vez Android se quedó en su pantalla de inicio y no llegó a traer el juego.
- **Ritmo de cuadros.** El juego no ponía límite: una pantalla de 120 Hz podía dibujar el mapa 120 veces por segundo sin parar. `FramePace.gd` deja 60, y 30 en la batalla cuando no pasa nada y nadie toca la pantalla durante 4 segundos; el primer toque o la primera orden devuelve los 60. Solo en teléfonos. Comprobado con `test_frame_pace`; el ahorro de batería y de calor hay que medirlo en el S23. El panel de medición enseñará 30 en reposo: es lo previsto.
- **Todos contra todos con 6 y 8 mandos.** Bases en anillo en lugar de en fila: nadie empieza entre dos rivales pegados. Medidas en [EVOLUCION_43.md](EVOLUCION_43.md). `test_fair_shared_maps` vigila las distancias.
- **Tamaño del APK.** Con el proyecto oficial de Android, el motor viajaba sin comprimir: de 133 a 175 MB. `compress_native_libraries` lo corrige y el flujo falla si vuelve a ocurrir.
- **Estudio web (`build`), sin arreglar.** `tarvoka-3d-pages.yml` parte de una rama antigua sin `merge_g09_studio_inspector.py`. Copiarlo no basta: el visor de esa rama tampoco tiene el bloque `StudioSfxPlayer` que la herramienta busca. Hay que actualizar la base de la publicación; el juego no depende de ella. Tocar ese fichero activa además dos auditorías antiguas (`medic-evidence-audit` y `sniper-studio-source-audit`), que leen de él un dato que está en `.github/scripts/tarvoka-studio-identity.sh`. Con el dato correcto, la del médico pasa; la del francotirador pide volver a validar `InfantryFamilyV1.gd`, cambiado en `29c84a1`.
- **Tirones de las escenas al medir aquí.** En una copia sin los sonidos fabricados, cada uno se calcula durante la partida y detiene el juego de 45 a 325 ms. El APK ya los lleva hechos (`bake_sfx_bank.gd`); con ellos, cinco escenas van sin tirones. Para medir fluidez en el ordenador hay que fabricarlos antes.
- **Prólogo.** Era una página fija. Ahora pasan detrás del texto ocho vistas del propio juego que se acercan despacio y se funden (`CampaignPrologue.gd`, clase `Reel`). Las compone y retrata `tools/art/prologue_views.gd`; pesan 0,7 MB en total porque se guardan comprimidas (`.res`), sin pasar por la importación.
- **Alrededor del mapa en las escenas.** El mar de fuera salía blanco en los mapas con costa (capítulos 7, 21…) y la bruma quedaba bajo el suelo. Corregido en `CampaignFilm3D.gd`; `test_campaign_film` lo vigila.
- **Un solo número por impacto.** Al atacar salían dos rótulos superpuestos y el primero, «−1 PV · Destruida», se adelantaba al disparo. Queda el que aparece con el impacto. Tampoco queda ya un aro alrededor de la casilla vacía de quien cae.
- **Lugares de las misiones.** «Hospital», «Baliza», «Subestación», «Salida»… eran una casilla amarilla con un letrero. Ahora hay algo construido en cada una (`MissionLandmarks3D.gd`): antena, hospital, transformadores, oficina, casa, almacén, granja, control, tienda de campaña, señal de salida, campo de minas, boya o bandera con el color de quien la tiene. Se elige por la palabra del letrero; las casillas con edificio o convoy y las que no se han visto se quedan como estaban. El convoy, la carga, los equipos, la cuadrilla, las familias y los testigos que solo tenían letrero son ahora un camión o personas, y se les ve ir de una casilla a otra cuando la misión los mueve. En la escena de presentación, las piezas miran a la cámara de cada toma. Es solo presentación: no se guarda, no bloquea el paso ni cambia ninguna regla. La estación de la lección 8 de la Academia usa la misma antena. Prueba: `test_mission_landmarks.gd`.
- **Explanadas de asfalto.** Donde se juntan muchas casillas de carretera quedaba una mancha lisa. Ahora llevan borde pintado, y las avenidas de dos filas, su raya (`BattleRoads3D.yard`). El terreno y sus reglas no cambian.
- **Prólogo la primera vez.** Quien pulsa por primera vez «Iniciar capítulo 01» ve antes el prólogo, con «Omitir», y de ahí pasa a la misión. Se recuerda en los ajustes del dispositivo y no vuelve a salir solo; sigue en su botón. Las partidas que ya tienen terminado el capítulo 1 no lo ven aparecer. Prueba: `test_first_story_start.gd`.
- **Mapas en relieve.** El reconocimiento de Escaramuza, el de la misión 1, el minimapa de la batalla y las miniaturas de las partidas guardadas eran cuadros de colores lisos. Ahora se dibujan con bosques, montañas con sombra, orillas y caminos unidos, con los colores de cada bioma (`ReliefMap.gd` y `relief_map.gdshader`). No se cargan modelos, así que «Otro al azar» sigue siendo inmediato. Con niebla, lo que no se ha visto queda en negro y su tipo ni siquiera llega al dibujo. Prueba: `test_relief_map.gd`.
- **Batalla rápida.** «Continuar operación» llevaba a quien no tenía batalla empezada a un tablero de 10 × 8 con cuatro soldados y nada más. Ahora, sin batalla pendiente o con la última terminada, el botón dice «Batalla rápida» y abre una partida completa de 16 × 12 al azar. El paquete que se prueba en el emulador conserva el tablero pequeño con la marca `qa_plain_battle`, para que sus toques caigan siempre en el mismo sitio; ningún otro paquete la lleva. Prueba: `test_quick_battle.gd`.
- **Tabletas y plegables.** Revisados en 4:3 y casi cuadrado (en ordenador, no en un equipo real). Los menús se adaptan. El mapa no cabe entero a lo ancho y se abría centrado, con el cuartel general a medias: ahora se abre hacia el lado del jugador. La Academia enseña siempre su tablero completo; en la primera lección, las unidades que pide tocar salían cortadas. En un teléfono la cámara es la misma de antes. Prueba: `test_full_screen_map.gd`.
- **APK de prueba.** El último entregado es el de `0795c2efb`, 134 MB, con el inglés completo; antes, el de `ad325b447` ([ejecución](https://github.com/edwinrodri12/Tarvoka/actions/runs/53336417804)). El ensayo de Android 16 es el de `cf68f64bb` ([ejecución](https://github.com/edwinrodri12/Tarvoka/actions/runs/53314166076)) y pasa en el emulador. Ninguno se ha probado en un teléfono.
- **`lifecycle (normal)` en `cf68f64bb`.** Falló antes de abrir el juego: el escritorio de Android del emulador dejó de responder (`EMULATOR_INFRASTRUCTURE_FAILURE`). El mismo APK pasó en `lifecycle (offline)`. **Al repetirlo falló por otra cosa:** el juego se abrió, pero en la primera vuelta la pantalla siguió en vertical 120 s, con el juego delante y dibujando. **No se ha vuelto a ver en 690 vueltas** ([420 normales](https://github.com/edwinrodri12/Tarvoka/actions/runs/53318994967) y [270 con el procesador saturado](https://github.com/edwinrodri12/Tarvoka/actions/runs/53321707237), rama `qa/vuelta-en-vertical-20270102`), así que **la causa sigue sin conocerse y no se da por resuelto**. Un emulador del segundo ensayo se quedó parado antes de la primera vuelta y no cuenta. En ese ensayo `SurfaceGuard` renovó la superficie 34 veces, con cuadros de 1,5 a 4,7 s, y el juego volvió en todas. La prueba normal escribe ahora, cuando falla, cómo está girada la pantalla y quién lo pidió; sigue fallando igual. Falta verlo en un teléfono.
- **Batalla rápida, con final.** Dura como mucho 25 rondas (se ve en pantalla) y gana quien conserve más ejército y edificios. Medido ordenador contra ordenador en 16 × 12: sin límite, 9 de 24 partidas seguían abiertas a las 50 rondas; las que acaban lo hacen hacia la 16.
- **Fallo intermitente de `update-emulator`, explicado.** El guion abría la app segundos después de arrancar Android, con `monkey`, que no dice si se abrió. El escritorio, aún cargándose, se quedaba delante y la app no llegaba a arrancar (registro de `45eb7e946`). Ahora espera al escritorio y la abre una sola vez con `am start -W`, sin reintentos: si la app no arranca o se cae, sigue fallando. Pasan 20 de 20 emuladores ([ensayo](https://github.com/edwinrodri12/Tarvoka/commit/5bdebb2f7fbcb13934aa0af4fa72a15a32e5b919/checks)); antes fallaba 1 de cada 6. Era de la prueba, no del juego.
- **Ficha de la unidad elegida.** A pantalla completa salía siempre abajo a la izquierda: con el ejército en esa esquina tapaba la unidad, sus vecinas y las casillas a las que podía ir. Ahora ocupa, de tres sitios libres, el que menos tapa, y se queda en el de siempre si no estorba. No se mueve al arrastrar el mapa (`Battle3DMapView._seat_unit_card`). Prueba: `test_unit_card_place.gd`.
- **Repaso de pantallas.** Menús, ajustes, créditos, arsenal, editor, batalla, centro de mando y resultado, en español y en inglés con la letra mayor: nada se sale. Corregidos en inglés «RIVAL: · Scarlet Pact», un nombre de escenario cortado y «Turn Northern Alliance» (este último, después del APK de `ad325b447`). CI de `ad325b447`: 155 en verde, 2 omitidos y los 3 fallos conocidos.
- **Arranque más corto.** Antes de la portada se leían 670 scripts (8 MB), entre ellos los constructores y las revisiones de taller de las unidades, que la batalla no usa porque lleva los modelos ya hechos. En `UnitModels3D.gd`, 148 de ellos se leen ahora la primera vez que se construye algo: quedan 536 (6,7 MB). En el PC, cargar la escena principal baja de 9,6 a 7,8 s (una medida por versión) y el pico de memoria de 392 a 309 MB. Las piezas del tanque, `G11Art` y `APCClosedTiresV25` siguen como `const … = preload`, porque `tarvoka-3d-pages.yml` busca y añade esas líneas. 287 pruebas de modelos sin ningún cambio respecto a la versión anterior. Falta el tiempo en un teléfono.
- **Sin comprobar.** Nada de esto se ha visto en un teléfono real.
- **Inglés en textos unidos.** «YOUR TURN · RONDA 1/25» salía a medias: el motor no reconocía un texto escrito para unirse a otro. Pasaba en unos 20 («Sin explorar», «Ayer», «NUEVA UNIDAD», «MISIÓN INCOMPLETA»…). Corregido en `Words.gd` y vigilado en `test_language`. Va en el APK de `0795c2efb`; el de `ad325b447` no lo lleva.

**Punto exacto de continuación:**
1. Leer lo que cuente Edwin de su prueba en el S23 y corregirlo antes que nada: escenas de la historia, inglés, pausas, batería, memoria, mapas grandes y Wi-Fi con dos teléfonos.
2. Mirar la CI de esta rama: solo se esperan 3 fallos conocidos (`build` de páginas 3D, `native` M04 y `pending-orders`).
3. Seguir el orden de «Cuánto falta» y «Decisiones que necesita Edwin» en [AUDITORIA_COMERCIAL_43.md](AUDITORIA_COMERCIAL_43.md). El PR 1867 se fusionó el 2-ene en `integration/qa-playable-43-b24c4c4` (`2ba897c59`) con permiso de Edwin; `main` no cambió. Lo nuevo de esta rama necesita otro PR y otro permiso.
4. OpenGL ES 3.0: probar en un teléfono antiguo. En el emulador falla hasta un proyecto vacío.
5. Android 16: la prueba del emulador recorre portada, ajustes, Atrás y vuelta al juego, y abre una batalla rápida, sale y vuelve ([ejecución](https://github.com/edwinrodri12/Tarvoka/actions/runs/53345072372)). Falta un teléfono.
6. Arranque: preguntar a Edwin cuánto tarda en abrir en el S23 antes de decidir si se separa la batalla de la portada (otro 25 % del código, 15 archivos).
