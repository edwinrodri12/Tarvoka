# A04 — Dron aéreo de combate reutilizable, arte nativo V1

Estado: EN REVISIÓN, primera escultura funcional aislada. Reserva de alcance A04 (role ucav) a partir de main 66acf4a7a2bd46bf085473af66abae6e07bab840; M06 integrada en #1786. No se altera el motor ni el catálogo: el perfil A04 existente en ModernArsenal conserva sus reglas. No se trabaja A06, que tiene frente propio #1745.

- Identidad artística original: perfil alar barrido y fuselaje integrado, seis piezas de malla cerrada, materiales opacos, marcas de facción como regiones de la propia superficie, tres LOD con silueta conservada y recursos de malla compartidos.
- Primeras poses reversibles de vuelo e impacto. Sin simulación de armamento ni acción autoritativa; completar daños, destrucción, animación de combate, iluminación/materiales, acabado hero y verdadera integración en fábrica/visor/mapa en pasos posteriores.
- QA nativa: 27 variantes, comprobación geométrica de aristas, presupuesto, opacidad, cache, restauración y 17 PNG reales desde seis cámaras, ocho facciones y dos poses. No afirmar aprobación antes de que ejecute el workflow a04-native-v1.yml. No se ha publicado ni integrado este candidato inicial.
- Archivos reservados scripts/ui/A04CombatDroneV1.gd, tests/test_a04_combat_drone_v1.gd y workflow A04. No modificar aún host compartido UnitModels3D/BastionStudioAdapter de otros frentes.
- Siguiente paso: revisar importación Godot 4.3, las capturas reales y corregir geometría; elevar acabado al nivel Bastion antes de promover.

## V1.1 — superficies y primer daño visual
- Suavizado de normales obtenido de tangentes reales, UV continuas y costura de material compartida; atlas opaco 256×256 con mipmaps reservado a inspección, sin carga de texturas en LOD tácticos.
- Añadidos humo, llama y destello visual con malla cerrada reutilizada, 5 estados de daño, pose de impacto/ataque, restos inclinados y restauración exacta. Se rechaza ataque en destruido e inputs inválidos sin mutar. Sin modificar autoridad ni mecánicas.
- Ampliada QA a 27 variantes, UV/normales, cache, aislamiento de material, 5 estados por variante y 22 capturas esperadas. La revisión anterior 49380808042 conserva su ejecución independiente; ambas requieren inspección real antes de declarar calidad. PR #1810 reserva A04. M06 postmerge 49380181025 aún en curso.

- Diagnóstico del primer run 49380808042: importación válida, pero Godot 4.3 rechazó la asignación condicional de Array sin tipo a Array[Vector3] en _tri:25. Las mallas vacías provocaron los errores de material posteriores; no fue un problema de orden del árbol. Se corrige en V1.1 la construcción del orden de vértices con literal tipado e intercambio explícito de índices, y las dimensiones de la textura se comprueban con get_width/get_height. Se preservan los controles geométricos y de imagen. Validación nueva pendiente.

## Control de inspección y repintado V1.1
- Preflight numérico independiente sobre las estaciones exactas de blob 233157c9: 6 mallas, 520/640/888 triángulos principales por LOD, mallas de efecto 64/64/96, aristas de cada malla con incidencia 2, sin triángulos degenerados, orientación de normales coherente. No equivale a Godot ni a FPS medidos.
- Run V1.1 anterior 49381558145 falló al importar el test por comparación Vector2/Vector2i; el commit 885a1a5 corrige exactamente ese fallo además del Array tipado. Run corregido 49381740373 en cola.
- A04InspectionPlaybackV1 separa reproducción local de combate real: pausa/reanuda con ID persistente, cambio de LOD/facción sin reiniciar, final natural vs cancelación, daño, restauración y actor liberado. Repintado sólo cambia materiales locales, no transforma ni reinicia. 36 casos nativos nuevos preparados, no se afirma ejecución hasta CI. Host compartido intacto.

## V1.2 — acabado de inspección ajustado a la geometría real
- Siete placas cerradas de inspección (identificación A04 en dos alas, hombros, escotilla y cara inferior); proyección directa sobre triángulos originales del modelo. Compartidas entre facciones, siguen el movimiento de sus mallas soporte, repintado y daño. 912 triángulos adicionales sólo LOD13; presupuesto previsto 1800 triángulos de geometría principal+detalle en inspección. LOD6/8 preservados 520/640.
- Preflight numérico sobre exactamente las estaciones originales y malla proyectada, muestreo baricéntrico de seis niveles por triángulo: los siete rectángulos cubiertos, desviación mínima -0.00330, máxima +0.00038 unidades de arte; relieve +0.012 y trasera -0.018 mantienen cobertura. Nueva prueba nativa verifica todos los vértices, centroide de caras, aristas cerradas, presupuesto y caché real.
- Atlas adicional de identidad A04 original y mapa PBR de rugosidad 256×256 con mipmaps, ambos sólo inspección. Daño afecta detalles sin alterar LOD táctico. No afirmar acabado comercial final ni integración: ejecución Godot pendiente. V1.1 corregida y playback siguen en sus respectivos runs 49381740373/49382255879.

## V1.3 — capas visuales de daño y revisión de evidencia
- V1.2 1092dfba, run 49382982265: Godot 4.3 aprobado, 27 variantes, 36 casos playback, 22 PNG; recibo y SHA-256 de todas las capturas verificados localmente. Inspección visual: silueta legible, placas ajustadas; humo/fuego rígidos y restos poco expresivos. No se declara acabado Bastion ni publicación.
- V1.3 sustituye la apariencia de humo aislado por capas opacas animadas de geometría compartida, núcleo luminoso, destellos estilizados y detalles de restos; reduce nodos visibles en LOD tácticos y restablece todos los efectos sin persistencia. Sólo presentación ficticia, sin cambio de reglas, armas o estadísticas.
- Amplía pruebas de aislamiento, presupuesto de efectos y restauración a 25 PNG, con tres comparaciones temporales adicionales. Pendiente CI del candidato y revisión de imágenes; después integrar sólo mediante el host compartido vigente y comprobar visor/mapa.

## Integración candidata V1.3 — fábrica, visor y mapa público
- Se conserva el mismo arte V1.3, sin modificar catálogo ModernArsenal ni reglas. Se añade ucav al final de UnitModels3D.ROLES, con fábrica, repintado, poses y restauración; alias visuales sin autoridad de batalla.
- En BastionStudioAdapter se conecta al selector existente, enlace a04/ucav, mismo SubViewport, doce acciones nativas, cinco daños, tres LOD, repintado in situ y reproducción con identidad preservada al pausar/cambiar LOD. Se libera al cambiar rol/categoría. Encuadre estable dependiente del aspecto; pendiente validación visual móvil.
- BattleTerrain3D crea A04 visible real, 8 plazas LOD8 y resto LOD6, escala 0.40, capa aérea existente y D0-D3 según HP actual (8/6/3). Filtrado niebla/muertos antes de crear geometría, sin mutar estado. No afirma integración de eventos de combate confirmados.
- Test nativo compartido nuevo: 27 variantes fábrica, mapa 10 unidades más oculta/muerta, selector/alias, ocho repintados, botones nativos (emisión de señal, no clicks WebGL), LOD durante pausa, finalización, daños, reparación y salida a M06. Pendiente CI exacto; PR permanece borrador, no publicar hasta validar junto a otros frentes concurrentes.

## Integración candidata — eventos visuales confirmados
- A04BattleActionsV1 reutiliza el contrato de recibos validados de M06 para comprobar identidad de estado, acción, participantes, HP y consumo único; adapta sólo presentación A04. No copia rumbo/posición de un objetivo oculto ni interpola trayectorias multicasilla no verificadas. No cambia ninguna regla, daño real, combustible o IA.
- Battle3DMapView conecta órdenes de jugador tras confirmación real y eventos observables de IA detallada; rechaza canceladas/obsoletas; desconecta señales al cerrar. BattleTerrain3D conserva posición canónica del actor. Reproduce movimiento de una casilla pública, destellos, reacción, caída temporal separada de la selección y humo ambiente en lotes de 8; efectos limitados a 4 acciones/2 restos.
- Test nuevo usa BattleSession real, rechazo de estado copiado/objetivo incorrecto, recibo único, niebla, caída confirmada por antiaéreo y TouchBoard real (preview, cancelar, confirmar movimiento/ataque, desconectar). El caso IA se valida por recibo real de BattleSession, no aún ciclo BasicAI completo. Pendientes: CI, continuidad de restos durante refresh, WebGL real y validación de rendimiento Android. No fusionar este candidato todavía.

- Corrección estática posterior: restauración de meta sólo si presente, referencia de origen explícita y tipado Node3D en ambient. Caída D4 conserva el mismo nodo y fase al reconstruir únicamente si estado anterior/actual contienen exactamente la misma baja pública; revalida niebla, visor y duplicados antes de adoptar. Prueba de identidad y fase añadida. Snapshot de estado ahora se toma antes de avanzar efectos, no después. Pendiente CI exacto.

## Visor compartido — encuadre y evidencia de tres formatos
- Se detectó que el callback de cambio de dimensiones del visor no actualizaba A04. Se conecta a _update_camera y respeta KEEP_WIDTH/KEEP_HEIGHT sin cambiar el ángulo de otras unidades.
- Prueba proyecta vértices reales (incluido daño/humo) en 3 tamaños de SubViewport, 9 giros y 6 poses por tamaño (162 combinaciones previstas), exige márgenes y estabilidad de cámara, genera 6 PNG de visor real y comprueba dimensiones, diversidad de píxeles, diferencia de daño y SHA-256. No equivale a validación de gestos/navegador físico. Pendiente CI.
