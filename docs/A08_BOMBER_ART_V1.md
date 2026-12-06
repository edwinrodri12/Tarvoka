# A08 — Bombardero táctico V1.0, candidato nativo

Fecha: 2026-12-02. Unidad siguiente tras cierre explícito A07 V3.27. Familia aprobada del catálogo, role bomber de ModernArsenal; no modificar sus reglas.

Modelo 3D original: fuselaje ancho de perfil bajo, ala larga de hombro escalonado, dos nacelas, cabina opaca, derivas inclinadas, superficies móviles y bodega articulada visual. Ocho facciones y neutro, tres LOD (6,8,13), pose de vuelo, ataque visual, impacto, cinco estados D0-D4 con humo/fuego y restauración. No es un avión real ni una implementación de nuevas armas o mecánicas.

Archivos: scripts/ui/A08BomberV1.gd, tests/test_a08_bomber_v1.gd, .github/workflows/a08-native-qa.yml. La prueba programada exige 27 variantes, mallas cerradas y orientadas, materiales opacos, orden de presupuesto, poses reversibles, 16 renders reales de seis ángulos, daños y ocho facciones. CI pendiente al registrar; no declarar aprobado ni integrado.

Siguiente: revisar CI y las imágenes; corregir geometría/contactos, materiales y acabado comparado con Bastion/A07. Luego integrar en UnitModels3D y visor común con controles nativos; pruebas WebGL y Android, y enlace de publicación comprobado. Integración real de movimientos, daño y órdenes visuales sin tocar reglas ni campaña. Medir rendimiento físico después del cierre de arte.

## V1.1 — seguimiento 2026-12-02
Corrección de sentido de las compuertas (hacia abajo), D1 con marcas 3D persistentes, D4 con extremo alar ausente y resto cerrado; animación de caída progresiva, recursos geométricos compartidos con caché acotada y material independiente por aeronave. Se amplía QA a 20 capturas, aislamiento de pigmento, bisagras y restauración. Pruebas nativas pendientes; no afirmar acabado final. 

## Integración candidata V1.1
Se añade bomber al final de ROLES, sin desplazar índices. Fábrica compartida, rol seleccionable en Studio, 8 facciones, cinco estados, tres LOD, acciones y cancelación de tween; entrada a08. En mapa 3D se emplea la misma geometría para unidades visibles, tamaño táctico, daño derivado de HP sin mutar reglas y límite de LOD8. Las órdenes confirmadas de combate aún no están enlazadas a animación A08; no afirmar integración final. Validación nativa pendiente. Se conserva la actualización concurrente de médico V93 tomando main 0d2889eb como base.

## V1.2 — acciones de batalla
Se corrige el encastre ventral de la bodega para que las compuertas estén fuera del fuselaje y se fija la pose D4 al terminar. Driver A08 independiente en mapa 3D: vuelo/ataque solo después de confirmar, impactos de supervivientes a partir de HP real, sin mostrar unidades ocultas, reloj residual para contraimpacto y humo a 8 Hz. El derribo de A08 en partida aún requiere efecto temporal D4 aislado, no confundir con el D4 disponible en Studio. QA nativo y dispositivo pendientes.

## V1.3 — destrucción y continuidad
Derribo confirmado en partida: conserva únicamente la malla pública previa, elimina identidad seleccionable, caída temporizada con D4 cerrado, libera tras 2 s y conserva el reloj si el mapa se reconstruye; vuelve a comprobar visibilidad. Prueba de orden real, identidad de instancia, descenso, continuidad y liberación añadida. Auditoría matemática V1.2 de blob 89db0ced36ee8bc094c5ed0405239884098172a6: 57 lofts, cero aristas incorrectas o facetas degeneradas; 2.002 fases de puertas sin inversión; 988/1308/1676 triángulos (estimados, no FPS). Sin cambios geométricos en V1.3. El entorno local carece de Godot y DNS externo; CI sigue siendo la puerta para aprobación e integración principal.

## V1.4 — inspección adaptable
Visor común: panel A08 propio, frente/trasera/laterales/superior/inferior, giro 360° cancelable, encuadre de AABB reales ajustado al aspecto del viewport, luz ventral de inspección aislada, restitución de cámara al cambiar de unidad/edificio. Prueba programada de siete encuadres, límites de ocupación y cancelación. Etiquetas de versión derivadas de REVISION. Sin modificar geometría ni reglas. La publicación WebGL permanece pendiente; no afirmar que la URL pública contiene A08.

## V1.5 — reparación visual y QA
V1.4: CI 46954388427 confirmó 27 variantes y 20 renders, falló la unicidad global de hashes; Android 46954407272 success. Se refuerzan marcas dorsales, fuego e impacto; 22 capturas y 33 comparaciones de píxeles entre estados consecutivos, impacto y facciones. Se conservan siete commits concurrentes de main. QA V1.5 pendiente.

## Publicación unificada V1.5
Pages 46954407717 falló por A08BomberV1.gd omitido en el overlay. Se copia modelo y test del mismo snapshot, añade enlace a08 al menú compacto y manifiesto, prueba Studio nativo antes de exportación y Chromium desktop/móvil, hash en verificación pública. Sin visor separado. Candidato sin publicación hasta CI y merge seguro.

## Auditoría visual V1.4 y reconciliación preparada
Archivo CI 15648989340 descargado y SHA256 verificado c38be9004f6d419a752a95c21f08b3ad85a13b2f2b7a47f5f601c4b890f3e99f. Inspección de 20 PNG auténticos: D1 idéntico a view_5, D2 idéntico a D3; ocho facciones distintas. Geometría inicial claramente básica, fuselaje facetado, plano inferior oscuro, motor y bodega poco definidos. V1.5 ya corrige visibilidad de daños, pendiente CI. Se preparó reconciliación sobre main 4e604f17 con nueve commits del taller, aplicando los hunks A08 sin reemplazar cambios de edificios. Rama independiente de preparación para no cancelar la QA V1.5.

## V1.6 — refinamiento de escultura basado en renders reales
Rama separada, sin cancelar V1.5. Suavizado selectivo en cascos redondeados con tapas duras; nariz y espina dorsal, placas de borde y hombro, raíces de deriva, labios de admisión y profundidad opaca, carenado y collar trasero, paneles de servicio y bodega con guías. Se conserva pigmento exacto de facción. Fuego bicapa más visible. Tres macros adicionales y encuadre de revisión mayor (25 PNG); verificación de presencia por LOD y topología. No se cambian reglas ni unidad A07. QA nativa necesaria para comprobar el resultado; no declarar acabado comercial.

## Bloqueo de publicación adicional — V1.6
Inspección estática del pipeline: `hq-android-v15` se elimina antes de la prueba Chromium, por lo que V1.5 intentaba ejecutar un script inexistente. Se conserva y verifica SHA256 de auditor/modelo antes de eliminar el overlay; se ejecuta copia exacta y se archiva con manifiesto. Tras publicar, se reproduce el mismo auditor contra la URL pública con versión, hash, paquete, selector nativo y capturas desktop/móvil. No se altera la geometría V1.6 ni se dispara otro QA nativo. El candidato todavía no está publicado. CI anterior en cola; mantenerlo intacto para obtener resultados. La nueva prueba WebGL debe ejecutarse al incorporar esta revisión en el PR.

## V1.6 — candidato consolidado para publicación
Godot 4.3: QA 47008861485 success; 27 variantes, 25 renders propios y una captura de visor compartido; órdenes confirmadas de batalla aprobadas. Artefacto 15674510773, SHA256 37371a49b34a4ac19ebea701649963efb7b78bb3aa2c079e60f5d3b0014aca9e comprobado. Inspección visual real: acabado mejorado, ocho facciones, bodega abierta, D0–D4 y macros. Diferencias D0/D1 1476, D1/D2 2680, D2/D3 194, D3/D4 86228, impacto 990 píxeles; D3 fuego aún pequeño, acabado pendiente de aprobación artística. V1.5 47007490112 QA y 47007496880 Android success; Pages 47007497016 superó prueba Studio nativo y exportación, falló exclusivamente al ejecutar auditor ya eliminado (MODULE_NOT_FOUND). Corrección d39433a conserva auditor y verifica WebGL público. Se incorporan 22 commits concurrentes de main 137ae58522e2b6cc7cc2d6fafecc6c516cefdfd5 conservando cambios ajenos; sin cambios adicionales de geometría. El candidato pasa al PR #1053. Falta CI de integración y publicación real, no declarar unidad final.

## WebGL verificado e integración concurrente M07
Candidato 4bf3197: 47019962068 success con exportación completa, PASS A08 REAL UNIFIED WEBGL 1.6, replay 15680166213 y evidencias 15679262357. CI nativo 47019955153/47019961819 y Android 47019961811 success. 46/47 workflows concluyeron satisfactoriamente; el histórico G13 V11 falla por anchura de cabina/torreta también en 47007496947; no se cambia G13, su QA V70 actual pasa. Main avanzó 98 commits a 722f815c0b3b2cfaa3f4caa731e7c2fc9de43793 incorporando M07 y enlaces de infantería. Reconciliados los campos, alias, hash, menús y salidas del exportador manteniendo M07/A08 y auditores de otras unidades. Sin cambios de geometría. Requiere probar combinación y desplegar; no afirmar publicación hasta evidencia real.

## Reconciliación de publicación A08/M07 — siguiente corte
El candidato 203fc1d superó QA nativo A08 (47024296403 y 47024303866), Android (47024303572) y exportación WebGL compartida 47024303772: los pasos A08 y M07 y el archivo de evidencia fueron exitosos; el job deploy se omitió por tratarse de un PR. El proxy de densidad independiente 58599ed1 (47025708462) concluyó success, sin equivaler a una medición en Android físico. Persiste un fallo histórico G13 V22 (47024303895); no cambiar G13 en este frente. Comparadas ambas puntas desde 722f815c: 12 archivos A08 y ocho cambios de main f7093ee sin solapamiento. Se conservan los blobs exactos de modelo, pruebas, adaptador y exportación A08, junto con todos los cambios de main, mediante reconciliación no destructiva. No se modifica arte ni reglas. El PR #1053 requiere CI de la nueva punta, integración segura y replay de Pages público antes de afirmar que A08 está disponible. Mantener V1.6 como candidato, no declarar aprobación artística ni FPS físicos.


### Candidato conjunto posterior a campamentos

Pruebas previas confirmadas: 47028264285 (WebGL real 1.6, replay 15683128460; despliegue omitido por PR), 47030712333 (cinco regresiones campamentos/A08), 47031130476 (batching táctico real y cuatro regresiones), 47030036239 (experimento). En el candidato táctico: 32 A08 1349→677 draws, 50016 triángulos sin cambios y siete escenas con cero píxeles por encima del umbral. GPU Mesa 25.837→23.908 ms, no medición Android físico. Los cambios de campamentos y batching son disjuntos entre sí; nuevo main 3d4a260 conserva 6 modificaciones ajenas sin solapamiento. Este candidato exige nuevas CI conjuntas y publicación con replay real antes de cierre. G13 V11 presenta fallo histórico independiente; no modificar su alcance ni anular pruebas.


## V1.7 — candidato de refinamiento de inspección
Sobre main a2bdec3, captura pública auténtica V1.6 (47036754444, artifact 15688510577): planos alares muy facetados, brillo puntual de cabina y marco rudimentario. Candidato limitado a LOD13: corona de perfil alar con diez vértices, cinco secciones interiores y cuatro exteriores, normales suavizadas solo en estos cascos, cabina de siete secciones, menor brillo y dos marcos cerrados adaptados al contorno. Mantiene alcance visual de ala, bisagras, pose, ocho pigmentos, D0–D4, LOD6/8 sin modificar su construcción ni materiales y sin cambios de reglas. Se añade QA de huella original, materiales, presupuesto de caras y geometría cerrada, más las pruebas previas. La geometría V1.7 sigue pendiente de CI y revisión comparativa de renders; no publicar ni declarar aprobación artística hasta verificar. La V1.6 pública fue confirmada por 47036754444 y auditor independiente 47042415494; prueba de selector manual pendiente (503 límite de egress de GitHub, desacoplado en 85d0749).


## V1.8 — legibilidad del daño crítico en inspección
V1.7 b12d664: native QA 47380532729 success, artifact 15862933384; capturas reales inspeccionadas. D2→D3 solo 194 píxeles sobre umbral; fuego oculto parcialmente por humo. Se añade candidato LOD13 con llama opaca curvada hacia arriba, núcleo desplazado hacia el exterior del ala derecha y placa de quemadura cerrada visible exclusivamente D3/D4. Conserva paleta, geometría y efectos de LOD6/8 sin modificar reglas. QA exige al menos 600 píxeles D2→D3 (no garantía hasta CI), recuperación D0, mallas cerradas y presupuesto existente. V1.6 pública catálogo manual por ratón confirmado 47380267950, artifact 15863168211 (same_selector true, 2584 triángulos visibles, 56 mallas, 0 transparencias, ocho facciones). No sustituir públicamente V1.6 hasta validar nuevo candidato y revisar acabado.


### Validación V1.8 y candidato conjunto
CI nativa 47382633973 success: 27 variantes cerradas, 25 renders, Studio y combate real. Artefacto 15863164842 descargado y verificado 25/25 hashes. D2→D3 2174 píxeles vs 194 V1.7 (11.2×); inspección visual confirma que llama y núcleo emergen del humo. La primera prueba de paridad 47382938378 falló en parseo por API inexistente PackedByteArray.sha256_buffer; se corrigió con HashingContext en b1b2aed, nueva CI 47386683416. No afirmar equivalencia hasta resultado. Se integra candidato aislado con main d2ed773 preservando 13 archivos concurrentes sin solapamiento, más prueba de etiqueta única/activa en PopupMenu real, coexistencia M07 y disparadores CI de paridad. No aprobación artística ni publicación nueva; V1.6 pública intacta. La validación del visor desde el menú V1.6 47380267950 fue exitosa.

La segunda ejecución 47386683416 llegó a 234 comparaciones pero emitió 1044 errores mesh_get_surface_count en el renderizador dummy. Resultado no aceptado. Candidato conjunto corregido para ejecutar OpenGL/Mesa vía Xvfb y exigir superficies no vacías, arrays completos, vértices/normales y batching positivo. Ambas versiones comparten la implementación de VisualStyle del checkout; la comparación valida diferencias entre revisiones en ese entorno, no congela cambios futuros globales de paleta. Mantener estricta detección de errores.


## V1.9 experimental — cobertura del daño crítico
V1.8 multivista 47396955175 success: 24 PNG, 12 restauraciones D0 exactas. D2→D3 V1.6/V1.8: trasera derecha 194/2174; frontal derecha 75/3058; frontal izquierda 4/2457; trasera izquierda 153/4; superior 0/3208; inferior 0/0. Cuatro vistas legibles, dos pendientes. En rama experimental separada del PR #1124 (V1.8, no interrumpir su exportación), añadir dos marcas opacas cerradas de calor y carbonización en cowl posterior izquierdo y superficie ventral de góndola derecha exclusivamente LOD13 D3/D4. No se añade un segundo incendio, no se modifica la silueta intacta ni se altera LOD6/8 o reglas. QA multivista exige >=250 píxeles en las cinco vistas adicionales, >=600 en trasera derecha y >=90% de cada resultado fuerte V1.8. Nuevas pruebas de restauración y visibilidad. No afirmar resultados antes de CI ni publicar sin revisión artística.

V1.9 cb61482: native 47400443381 success; multivista 47400443438 produjo 24 capturas y 12 restauraciones exactas pero falló umbral trasera izquierda. Resultados 2174/3056/2516/177/3415/7766 en el orden habitual; 24/24 hashes verificados localmente del artifact 15874029621. Inspección confirma que ala y deriva ocultan cowl izquierdo; carbono inferior claramente visible. V1.9.1 añade marca superior asimétrica cerrada en ala izquierda, sin nuevas llamas ni cambios D0/LOD6/8. Mantener umbrales sin rebajar. Validación pendiente.


### V1.9.1 — validaciones y candidato conjunto
Native 47401641860 success; multivista 47401641943 success (24 capturas, 12 restauraciones, artifact 15877799625). D2→D3 píxeles en seis vistas: 3918/4462/4104/1840/6599/7766, todos superan umbrales sin rebaja. Aislamiento 47402466451 success: 108 pares, 270 checks de marcas, 9 instancias y 234 comparaciones tácticas exactas. Se conserva geometría visible precrítica V1.8 y LOD6/8 V1.6. Candidato sobre bf5f952f612a68eb6948797ca620ec6153664e29, preserva 6 archivos concurrentes sin solapamiento. Nuevas pruebas PR; no declarar publicación ni aprobación artística antes de verificar WebGL público. V1.8 integrada 2162510; Pages 47401844147 aún pendiente. No modificar publicador compartido reservado por frente de visor/infantería.


### Candidato conjunto de continuidad y cursor A08
05852cf033d007d9b176c69161f1335da45106eb: corrección cursor b0bbe336 aprobada 47416608811; filtro aislado a8ddbc8 aprobado 47417402777 (32 checks). #1150 integrado b08f55b, 4/4. Este candidato conecta los recibos visuales al refresco real, registra identidad/facción/viewer solo en el recibo, filtra ambos snapshots, restaura un solo controlador, evita doble detach en confirmación, conserva inspección explícita, elimina efectos al perder visibilidad. Pruebas reales de refresh a tiempo cero y 0.7, mismo mesh/posición, expiración restante y pérdida de visión. Los frentes #1156/#1157 comparten mapa; NO fusionar sin reconciliar. No cambia reglas ni publicador. CI pendiente.


### Continuidad conjunta: actualización de base y regresiones permanentes
PR #1161 92d845a: 20/20 CI aprobadas. Run 47423654911 success (job 145358408347): 32 checks de continuidad; dos derribos reales, un controlador, expiración escalonada, reapertura explícita. Se conservan las pruebas permanentes de 3fe7566 y se actualiza base a 02a385a37ba5cfc8c756a7c9b329e92f8c637623 con 15 archivos ajenos sin solapamiento. Main incorporó validación de perfiles de reconocimiento/visibilidad de campamentos: se requiere repetir pruebas de privacidad con esa implementación, sin rebajar criterios. Se preserva el historial del candidato y QA. No modificar candidatos M07 #1156 ni campamentos #1157; reconciliar sus cambios de mapa antes de fusión definitiva. Sin cambios artísticos, reglas ni publicación. V1.9.1 integrada, Pages 47415656429 aún pendiente.


### A08 V1.9.1 — WebGL público y candidato de animación IA consolidado
Pages 47415656429: build y deploy/confirmación públicos SUCCESS; marcador PASS A08 REAL UNIFIED WEBGL 1.9.1, artifact 15893068928. Enlace directo ?unidad=a08 confirmado. Estado artístico sigue EN REVISION, no aprobación final ni Android físico. Continuidad #1161 9b71693 21/21 CI; recibo/defensa/ofensa/cadencia c05dd335 run 47429656739 SUCCESS (71+111+86=268 checks); módulo de movimiento bdfde15 run 47430152309 SUCCESS (84 checks). 41ef554 conecta desplazamiento enemigo recto público al mapa y prueba vuelo real, run 47435310103 en cola al crear este candidato. Se traslada a main 901a580 sin solapamiento de archivos; conserva Visibility y todos los cambios externos. Se excluyen tres workflows de experimentos anteriores, se mantiene QA permanente de movimiento/ataque/recibos/impacto y pruebas de jugador, se añade captura real de 12 frames (vuelo, bodega, contra-impacto, impacto, derribo), verificación de inventario, diferencias de píxel y hashes. Nuevo candidato requiere CI propia, reconciliar #1157/#1167 y comprobar evidencia antes de merge. No se cambia modelo, balance ni motor de combate; sin pausa adicional de IA.


### Corrección determinista de evidencia y secuencia real Main
0281ed7 run 47435874612 SUCCESS, 53 checks. 83607cd y 1b17f2a fallaron en captura del contra-impacto, recibos y defensa aprobados. advance() reactiva _process durante await; congelar ambos controladores antes de cada captura. Incorporar suavizado de rumbo aún no validado y prueba Main aprobada. Repetir CI completa y evidencia de 12 PNG sin rebajar umbrales. No fusionar antes de validar.


### Corrección de compilación en arranque frío y derribo continuo
Candidato de evidencia 2b20bde run 47492163602 SUCCESS (532 controles y 12 PNG verificados). Reconciliación 822b7c3 run 47492328891 SUCCESS con HUD de campamentos, PR #1188. c83f1c0 run 47492585023 SUCCESS: impacto inicial visible durante DELAY=0.22, conserva etapa previa y modelo no seleccionable, caída/vida sin cambiar, 38 checks de continuidad y derribos múltiples. En CI general del PR, UI smoke, HUD y rules fallaron al compilar `TarvokaBattleTerrain3D` desde su propia clase anidada sin cache global; G11 también afectado. Inyectar cell_span=CELL desde el constructor de terreno (sin referencia global propia), probar carga fría ANTES del import. No rebajar guardas de privacidad ni declarar aprobación hasta CI nueva. La mejora de pulso de objetivo está en rama separada; no fusionar hasta validación.


### Reconciliación M07 y pulso de objetivo
PR #1167 integrado en main 39e1d14; sus 4 hunks mapa y 1 terreno reproducidos y revertidos exactamente sobre A08. c1eb231 corrige prueba de arranque frío: can_instantiate es método de recurso Script, no estático de clase; HUD general anterior ya pasó. d681559 run 47492924688 SUCCESS 550 checks (109 ofensivos), 12 PNG, campamentos y órdenes jugador; pulso de objetivo confirmado visible. Incorporar cambios aprobados al candidato M07, sumar dos capturas auténticas del impacto en objetivo y reposo, umbral de diferencia y hash, mantener pruebas de continuidad 38 y arranque frío. CI nueva pendiente, no afirmar merge.


### Revisión de legibilidad y evidencia de destrucción (candidato aislado)
La evidencia del arranque frío c1eb231, run 47493407878 SUCCESS, artifact 15921598970, ZIP SHA256 b7c7e4501ec91fd526f277c4dc48b4690827781e2234c15d3bf93325d83b705f, se descargó y verificó de forma independiente: 12 PNG 900x650, 7 diferencias exactas. En el fotograma de impacto defensivo se observa un destello pequeño (240 píxeles con diferencia de luminancia >8). Se prepara énfasis visual exclusivamente LOD táctico 6/8, reutiliza malla existente, escala acotada 1.40–2.10, reset al pose normal; no cambia mallas, facciones, revisión de arte, estadísticas o duración. Se añaden controles de humo/fuego, suelo y eliminación, y dos capturas grounded/cleared (16 totales junto con candidato payload). Rama aislada sin activar push CI adicional hasta que terminen las ejecuciones anteriores; no afirmar aprobación ni fusionar todavía.


### Anclaje del impacto para ambos bandos
El run 47493628943 falló en evidencia visual del objetivo: 0 píxeles de diferencia porque el destello quedaba dentro del tanque. 47493894582 también falló en ese paso, antes de validar ataques del jugador. Incorporar el anclaje de c996f42 al candidato aislado: el recibo humano captura únicamente la malla pública del defensor exacto; al reproducir, comprobar bando/viewer y altura real. Reemplazar la comprobación de altura fija por coincidencia XZ, margen sobre geometría y cota superior, sin bajar el umbral de captura. Mantener pendiente el candidato combinado hasta que c996f42 y pruebas correspondientes pasen.


### Prueba adversarial de geometría y recibo humano
Añadir suite aislada para anclaje con transformación anidada rotada/escalada, escena desplazada, mallas ocultas o en cola de borrado, ID/celda/bando/viewer incorrectos, capa aérea, niebla, valores no finitos/excesivos, superviviente con malla post más alta, desaparición confirmada y rechazo cuando el supuesto derrotado aún existe. Capturar copia profunda del evento humano y referencia exacta al estado en listener; exigir identidad en puente y equivalencia de copia en módulo, y facción posterior igual. No cambia reglas; no ejecutar otra ola de CI antes de resultado de c996f42. Pendiente validación.


### Cobertura de derrota confirmada
Ampliar la suite de dominios a 12 combates reales: ambos jugadores, suelo y mar, supervivencia y derrota; IA en ambos dominios y ambas condiciones. Se comprueba resultado independiente del motor, ID público previo, desaparición del modelo derrotado, altura exacta previa o máximo previa/posterior, límites y limpieza; no resucitar unidad para mostrar efecto. La prueba de mallas se ejecutará en OpenGL nativo para evitar que el renderer dummy invalide AABB. Pendiente CI.


### Cota de radar elevado y evidencia adicional
c996f42 run 47495699040 sólo falla en pulso G13, artifact 15922083778 confirma 1832 píxeles de cambio en objetivo tanque. 82e6a72 candidato aislado eleva cota de geometría pública a 1.5*CELL, conserva margen +0.24 y umbral de diferencia. Incorporar misma corrección aquí, capturar también destello/reposo del G13 (18 PNG totales) y restablecer cámara original para contraimpacto del bombardero. Añadir caso sintético de malla alta real, mantener rechazo de valores extremos. Pendiente CI; no cambiar perfiles ni modelos G13/M07.


### Robustez temporal del pulso en Android
En el candidato visual aislado, cada actualización comprueba que ambos extremos sigan siendo públicos y que el visor sea el original; si la escena o visibilidad cambia, retira el efecto inmediatamente. Si el primer frame lento salta la fase brillante pero aún está dentro de los 0.20 s de vida, presenta una pose temprana sin rebobinar el reloj ni extender el vencimiento. Si ya venció, no reaparece. Añadir pruebas deterministas 0.43/0.476 s, frame expirado y niebla antes/durante el pulso. No altera cadencia de IA ni autoridad. Pendiente de CI nativo, rama separada.


### Reconciliación posterior al roster público de campamentos
6abdb6e run 47495776719 SUCCESS, 533 controles, 38 continuidad, 12 PNG artifact 15923027261, camp HUD y M07 V1.5 27 variantes/135 estados/16 vistas. Main a4046760 incorpora #1197 (public_entries, niebla, overlay). Su hunk exacto _make_camps reproduce el terreno de main desde c9bf02b y se revierte byte a byte sobre 6abdb6e; 8a1a529 merge con dos padres, mantiene los otros 19 archivos A08 exactos y 16 archivos concurrentes (incluyendo terreno reconciliado). Rama preparación, sin actualizar #1188 mientras su CI está en curso; añadir regresión real de camp_battle_3d y camp_map_overlays (24+48 duplicados, perfiles malformed, fog, renderer nativo) a la QA conjunta. No relajar procedencia M07. Pendiente CI de este candidato exacto.


### Reconciliación tras CI completa de #1188
6cff833: 30/30 flujos PR aprobados; listo para revisión, pero GitHub rechazó fusión con HTTP 405 Base branch was modified. No forzar. Candidato c54cdc8 con padres 6cff833 y main 7cf74ff, los 20 blobs A08 exactos y los 40 cambios concurrentes intactos. Nueva QA conjunta sobre esta base porque BasicAI, campamentos y dependencias de Studio/M07 cambiaron. No adelantar #1188 mientras no haya resultado, no duplicar #1161. V1.10 y efectos avanzados permanecen independientes.


### Consolidación visual sobre roster público actualizado
82e6a72 run 47496291815 SUCCESS: 559 controles + 38 continuidad, 14 PNG artifact 15922768326; altura G13 post 2.78798294, terreno 0.23, diferencia 2.55798 supera cota anterior 2.40; pulso creado. Tanque diferencia 1832 píxeles. Combinar todos los efectos candidatos con roster integrado #1197 mediante hunk exacto reversible, conservar pruebas nativas A08, M07, camp HUD y paridad pública, 18 PNG, 12 combates y suite de anclaje temporal. CI pendiente. No fusionar ni afirmar jugador validado hasta ejecución.


### Candidato de acabado facetado del impacto
Separado del candidato completo 517a9e8 hasta validar sus 18 capturas y 12 combates. Reemplazar esferas por destello de tres anillos festoneados con paleta cálida y humo de tres lóbulos facetados en una sola malla; dos superficies, dos instancias por pulso, 72+96 triángulos, materiales y mallas reutilizados. Sin luces dinámicas, partículas GPU, nuevas reglas o extensión temporal. Validar caras cerradas, orientación, límites, atributos, reutilización y uso real; repetir evidencia de objetivo y revisar capturas para aprobar acabado. No tocar Studio V1.9.1 ni publicar antes de CI.


### Evidencia del humo del objetivo
El candidato facetado exige ahora 20 PNG nativos: añadir humo sin destello para tanque y G13, misma cámara y pose congelada de escena, y comparar impacto→humo→reposo con el umbral existente >8 píxeles. Esto distingue humo visible real de una mera propiedad del nodo. No cambia tiempo ni prueba anterior. Mantener rama aislada hasta resultado de 517a9e8.


### Validación del candidato completo anterior al pulido
517a9e8 run 47497064050 SUCCESS: 874 controles (71+126+119+84+118+53+38+27+238), 12 combates reales, M07 y campamentos, 18 PNG y 10 pares. Artifact 15923525339 ZIP SHA256 14ae04aa62d828c765ac186bf7dfdb5549aae00f162dc853d718f536cc53249a; descargado y verificado localmente todos hashes y diferencias. Tanque/G13 1832 px cada uno, impacto recibido 802 px (antes 240), retirada restos 20859 px. Revisión visual: esfera visible y transición correcta, pero demasiado simple; restos en suelo se ven limpios pese a flags de humo/fuego, revisar acabado sin confundir flags con píxeles. Activar QA del candidato facetado 930a6df y sus 20 PNG, no tocar PR estable hasta su CI. Pendiente Android físico.


### Candidato de legibilidad de restos en suelo
La revisión local del artifact 15923525339 (517a9e8 aprobado) mostró restos demasiado limpios: los flags D4 de fuego/humo estaban activos pero el marco inclinado del fuselaje puede ocluir efectos pequeños. Ajustar exclusivamente restos tácticos marcados visual-only, LOD6/8 y D4: interpolar marco de efectos a vertical al caer, subir humo y llama de la misma góndola, escalar las mismas mallas en límites fijos, no agregar nodos ni modificar duración/posición de caída/Studio. Capturar 22 PNG: separar suelo con ambos efectos, sólo fuego y sin efectos en la misma cámara; exigir >30 px por cada efecto, no sólo flags. Restaurar visibilidad antes del vencimiento. Rama aislada, pendiente QA facetado anterior.


### Auditor independiente de evidencias ZIP
Agregar tools/review_a08_live_evidence.py para revalidar archivos descargados sin extraerlos: etapas core/target/full/faceted/wreck, inventario exacto 12/14/18/20/22 PNG y 7/8/10/14/16 pares, dimensiones 900x650, hashes, manifiesto sin claves duplicadas, diferencias reales y límites de tamaño. Ejecutado localmente con los tres ZIP reales anteriores (12,14,18 PNG), SHA256 de código local 82099d379848a2c4166d8d1ce4fe4b6185ca24928cc1e66247d9dca0084d27be; ocho alteraciones deliberadas rechazadas. Los fixtures unitarios nuevos son sintéticos, no prueba de render. El SHA del ZIP no certifica por sí solo la identidad de código: conservar vínculo a run/artifact GitHub. Uso: python3 tools/review_a08_live_evidence.py archivo.zip --stage full --sha256 HASH. Pendiente CI de fixtures del repo; no activar ola adicional hasta resultado facetado.

El auditor y su suite se verificaron localmente con identidad de blob Git exacta: 8b27f57b641401966d0ae512127c82bc24056cad y 9a0ce20e573202ae483fe47feffbfe667a3359dc; unittest 3/3 (5 etapas, 7 manipulaciones y hash incorrecto), además de los tres ZIP reales. Integrar la suite de fixtures y una auditoría independiente del ZIP temporal antes de subir evidencia nativa en la rama wreck. No cambiar nombres ni archivos del artifact; el ZIP temporal no es el ZIP final de GitHub. QA completa aún pendiente de activar.

Facetado 19533b2 run 47497640282 SUCCESS: 896 controles, 20 PNG, humo-only 155 px en tanque y G13, destello 1516 px. Activar candidato de restos con 22 PNG y auditoría independiente; conservar tiempos y reglas.


### Segundo ajuste de legibilidad del humo
19533b2 aprobado con 20 PNG, 896 controles. ZIP real 15923727379: revisión visual confirmó estrella facetada legible pero humo pequeño y claro (155 píxeles tanque/G13). Candidato descendiente del gate de restos aaefd807: mantener dos mallas y 0.20 s, paleta humo gris más oscura, escala 0.42 con crecimiento/sostenido/colapso y menor elevación adicional. Exigir >350 px humo-only vs reposo en ambos objetivos, más comprobación de escala 0.40–0.43. Auditor endurecido sólo en esta rama: los ZIP históricos facetado con 155 px no cumplen este nuevo estándar, conservar la revisión anterior para auditarlos. No activar hasta ver resultado de restos ni declarar mejora visual antes de render.

Restos aaefd807 run 47502425745 SUCCESS: 900 controles, 22 PNG/16 pares y auditor independiente aprobado. ZIP 15926135198 SHA256 b26a906ffdb40b07f96a78e4fb997e007e23c758418c1158153437a79d11d203; hashes y diferencias verificados localmente. Fuego 949 px y humo 9074 px en suelo, retirada 23024. Activar candidato de humo de impacto mejorado, sin modificar efectos de restos ni duración.

### Corrección de métrica del humo, sin reducir el umbral
Run 47582320084 FAILURE en las dos comprobaciones de humo-only. Artifact incompleto 15959750752 ZIP SHA256 efcae09cb6b7537e2896c545a91cd2a18967c803d1dce8b62d0f2f0e00359818. Recalculado localmente en ambos objetivos: 1344 píxeles completos (luminancia de diferencia >8, PIL) frente a 339 muestras del comparador Godot stride-2 suma RGB>0.05. Causa: se aplicó un umbral de píxeles completos a un contador submuestreado de unidad distinta. Conservar efecto y criterio >350 píxeles completos, añadir función nativa específica RGB8 luminancia fija (coeficientes 19595/38470/7471, redondeo), conservar todos los checks anteriores y auditor independiente. Verificar nuevo run completo y manifiesto; el artifact fallido no es una prueba aprobada. Imagen revisada: nube de tres lóbulos visible, no modificar nuevamente arte sin resultado.


### Reconciliación de efectos tácticos tras integración del núcleo
Run 47583201990 SUCCESS sobre 8026fca3: 22 capturas, 16 pares, auditor independiente y pruebas de reglas públicas; ZIP 15959473486 SHA256 7f0e955ad5e1d7e5ddf693fb6bcaaca347ba7c471fc626617cba49a7742acce3 descargado y verificado CRC, 22/22 hashes y 16/16 diferencias. Humo objetivo 1344 píxeles completos en ambos objetivos, restos humo 9074/fuego 949. Candidato preserva main 546cb621 y sus 62 archivos concurrentes, 15 blobs de FX exactos más workflow y bitácora conciliados. No sustituir cambios de M07 #1236 ni arte #1244: reconciliar nuevamente después de integrar esas ramas; CI nativa exacta pendiente. Sin cambio de balance ni duración de animaciones. No abrir PR de publicación aún.


## V1.10 candidato — refinamiento de detalle al estándar Bastion
Solicitud del usuario 5 dic: falta un poco de detalle, comparar con Bastion. Referencias reales P06 V25: APCMicrodetailV20 (uniones y cierres físicos), APCMaterialFinishV21 (grano PBR triplanar), APCWeatherFinishV22 (materiales diferenciados). No copiar piezas ni rediseñar A08. Candidato exclusivamente LOD13: marco transversal cerrado de cabina, seis tornillos hexagonales en carriles existentes, cuatro cierres pequeños de acceso alar, dos juntas de espina, grano procedural de 48x48 para metal/pintura con texturas compartidas y color oficial intacto. 13 piezas nuevas; conservar LOD6/8, presupuesto <4500 triángulos y mecánicas. Comparar 4 pares de capturas mismas cámaras (general, cabina, motor, superior) y pruebas nativas previas, 33 PNG + Studio. Base main 2280703, rama independiente de PR #1188 y FX; no publicar hasta inspección visual. Decisión: incremento sutil, sin cambiar silueta ni añadir hardware ficticio funcional.


### Ajuste físico de microdetalles V1.10
Preparar candidato hijo de 57675f3 sin sustituir su CI. Seis cierres/juntas se construyen como placas cerradas adaptadas a las caras reales de AccessCover y DorsalSpine mediante intersección de rayos en coordenadas locales; cada esquina penetra 0.003 y emerge 0.011. No añadir piezas ni ampliar huella horizontal. QA comprueba los seis soportes, caras finitas y asiento en cada vértice; añade comparación exacta de geometría, pose, visibilidad y materiales con refinamiento activado/desactivado en LOD6/8 para nueve pigmentos y cinco acciones. No es prueba de igualdad contra código histórico, sino de aislamiento del interruptor de acabado. Pendiente Godot; no activar nueva CI hasta conocer el primer candidato.


### Comparación directa con Bastion en visor real
Seis capturas nuevas independientes del comparativo old/new: seleccionar apc V25 y bomber V1.10 LOD13 por OptionButton real, facción 0, D0, mismo SubViewport/iluminación, tres direcciones comunes con encuadre ortográfico normalizado por cajas de mallas visibles; métricas de geometría/materiales informativas, no puntuación de calidad. No modificar adaptador compartido. Análisis independiente de los seis apoyos curvos: 2646 muestras de triángulos según anillos fuente, error máximo interpolado 0.00010035 unidades (<0.003 de asiento); análisis matemático, no ejecución Godot. Mantener rama separada hasta CI del primer V1.10.

V1.10 base 57675f3 run 47498505660 SUCCESS: 27 variantes, 33 PNG, shared Studio, órdenes reales; cuatro comparaciones 2353/5111/4041/4999 px. Activar QA del asiento y comparación P06 sobre este descendiente, sin reemplazar aún modelo público.


## V1.10.1 — refinamiento posterior y alar
V1.10 ajustado aea8885 run 47502417162 SUCCESS, 27 variantes, 33 PNG + 6 comparativas Bastion real, 37 pares verificados. Artifact 15925785255 SHA256 85a82232d0329e8e4abd0ef8236a5e44d8df98cc6ee683eb27beb2fbbb60141e. Inspección comparada: A08 aún tiene grandes superficies lisas y motores traseros poco diferenciados. No perseguir el número de triángulos de P06 (133397 vs A08 3280 visibles): son clases distintas, usar detalle localizado. Añadir cuatro juntas de panel sobre WingShell real y dos aros anulares cerrados de 96 triángulos cada uno, apoyados en cara opaca de escape existente. 240 tris adicionales previstos en LOD13, conservar <4500 total, silueta, color y LOD6/8. Dos nuevos pares de renders contra V1.10 exacto mediante interruptor, inventario 37 PNG + seis de Bastion. QA aún pendiente; no publicar. No modificar Bastion ni adaptador.


### Candidato conjunto núcleo y V1.10.1 con iluminación comparable
240864e run 47582460552 SUCCESS: 27 variantes, 37 PNG + 6 catálogo, 39 pares; ZIP artifact 15959725789 SHA256 f154f5bc38909334bede943271d5bf1acfd6d1d2797d0cbf7b2fe404ddfc7b41; hashes y diferencias verificados localmente. Motor posterior 1913 px, superior 398 px; 3520 triángulos visibles y 75 mallas vs 3280/69 V1.10. Inspección confirma juntas/remates, aún superficies lisas respecto P06; no perseguir 133397 triángulos de Bastion. Detectado que visor aplica iluminación distinta por rol (fondos diferentes): corregir prueba, no afirmar comparación anterior con luz idéntica. Nueva comparación usa cámara con Environment neutro y dos DirectionalLight3D comunes, oculta luces del rol durante captura, restaura después; exige mismo fondo y seis hashes. Conservar 18 blobs exactos núcleo, 3 arte, y reconciliar dos archivos compartidos append-only más test de comparación. Base main 5b427a1c405fc73904aaff424cd549735eddfa45, padres núcleo y arte; no integrar hasta CI. Mantener #1188 intacto hasta validación actual.


### Preparación del PR artístico después de integración estable
#1188 fusionado 54dc830e2b7a323b1173150296b9decb6c27faa9 tras 30/30. #1161 cerrado sin fusionar, respaldo intacto. Construir candidato sobre main integrado, sólo seis ficheros arte (workflow y bitácora append-only preservan núcleo), no reintroducir 20 archivos tácticos. No abrir PR hasta resultado de 47583428001 de comparación neutra; conservar QA general y publicación posterior.


### 5 dic — continuidad del candidato V1.10.1 y reparación preventiva de Pages
Main observado bcadd9f7: c1eb2318 ya es ancestro, no repetir reconciliación táctica. #1188 cerrado e integrado 54dc830e. Arte aislado 837cdb49, seis archivos; comparación contra 54dc830e mostró 11 archivos externos sin solapamiento hasta bcadd9f7. Gate de iluminación neutra 47583428001 sobre 077250c0 estaba en progreso; no afirmar aprobación. Detectada dependencia nueva preload A08InspectionFinishV110.gd sin copia explícita ni filtros en el overlay legacy del publicador. Candidato separado 27dee5f0 añade copia condicional desde el mismo checkout, comparación exacta, disparadores push/PR y hash de módulo junto al modelo. Prueba local sintética de los comandos Bash: 5/5 (versión antigua, fuente ausente, fuente vacía, reemplazo de archivo obsoleto con doble recibo, mutación posterior rechazada). No equivale a Godot/WebGL. Mantener reserva de Pages: coordinar #1231 y no fusionar hasta validar gate neutro, reconciliar contra main actual y comprobar CI nativa y WebGL exactas. No se modifica geometría, lógica ni publicador principal; Android físico pendiente. Rama integration/a08-v1101-pages-closure-20261205 conserva el candidato y esta bitácora.


## V1.10.2 experimental — acabado satinado de inspección
Comparación neutra 47583428001 SUCCESS. ZIP 15960075695 descargado, CRC y SHA256 01ee29e647ae10c695b917b3922ae97461edf134336fc086954168b44a311392, 43/43 hashes verificados localmente. La comparación real muestra el A08 todavía más brillante y liso que Bastion. Candidato material-only: textura de grano cepillado 48x48 con mipmaps, rugosidad esmalte 0.76/piel 0.72/armadura 0.79, conservar color oficial, geometría, metalicidad y opacidad. LOD13 exclusivamente, caché de dos texturas; interruptor independiente reproduce V1.10.1. Nuevas pruebas de 9 pigmentos, geometría exacta, repintado y cuatro PNG, sin cambiar umbrales anteriores. Mantener PR #1244 intacto; no publicar V1.10.2 hasta CI y revisión de capturas. Sin Godot local ni Android físico.


### Gate histórico V1.9.1 frente a V1.10.1
PR #1244 108f8d57: la regresión histórica 47595152083 falló porque exige geometría intacta V1.8 (incluye hash de materiales) comparando contra el acabado de inspección nuevo activado por defecto. El test conserva 108 comparaciones, 270 checks de marcas, control negativo y 9 instancias; selecciona explícitamente build(faction,13,false) sólo para el contrato histórico y conserva la instancia independiente con acabado de producción. Comprueba ambos flags, sin excluir nodos ni alterar fingerprint/umbrales. Las 234 comparaciones tácticas y batching del PR ya pasaron; nueva QA histórica pendiente. Rama separada para no cancelar Pages/Android ni el resto de CI del PR #1244.


### 6 dic — candidato consolidado de arte y efectos
V1.10.2 19641e9f run 47595367464 SUCCESS: 27 variantes, 41 PNG + 6 Bastion, 41 diferencias. ZIP 15964942391 SHA256 bbac019c7e2bd3a158118597a8daa448b6828ece12ce70ff3e514379a11db5d7, CRC y 47/47 hashes, 41/41 diferencias recalculadas localmente. Comparación satinada 25237 y 57135 píxeles; revisión visual confirma brillo reducido sin rediseño. Gate histórico 03bdc71c run 47595458151 SUCCESS (108/270/9; 234 pares tácticos). FX 5c1cbf57 run 47595716118 SUCCESS, ZIP 15965251105 SHA256 398f93465779423b18a567af562c7260780d4794904549d50e32e914b8a08a5a, CRC, 22/22 hashes, 16/16 diferencias recalculadas. Main aca2ad1f: 13 archivos externos desde base artística 4354f09d sin solapamiento. Composición de A08Bomber: insertar exactamente los helpers tácticos y reset del impacto sobre V1.10.2; transformación reversible al blob original de cada frente. 24 archivos previstos, tres workflows específicos activados. PR #1244 sigue intacto durante su WebGL; no reemplazarlo hasta evidencia, coordinar #1231 y #1236. No cambiar balance ni publicar sin CI conjunta. Android físico pendiente.


### Reconciliación con M07 integrado
Durante la CI de 432a9dda, #1236 fusionó 7d9f4abb. Aplicar los tres hunks M07 exactos y reversibles a Battle3DMapView sobre el candidato A08, conservar íntegros test_m07_landing_ship_v1 y ambos workflows externos. Verificación del patch: aplicado al antiguo main reproduce byte a byte el nuevo main; revertido sobre candidato recupera byte a byte el anterior. Sin nuevas reglas ni cambios de arte. Activar sólo QA táctica de esta reconciliación (incluye nuevo M07), dejar tres pruebas anteriores y Pages #1244 sin cancelar. Repetir gates de integración al promover.


### Candidato de revisión comercial: auditor y núcleo de movimiento actual
432a9dda: gates 47596533545/49/50 SUCCESS; 99b99268: 47596726149 SUCCESS con M07 actualizado. Auditor a727d703: 47596909041 SUCCESS, siete unit tests y auditorías exactas V1.10.1/V1.10.2. ZIP consolidado 15964664787 SHA256 84165339ce8777c34a5f27af059a5fa61957cf50eeda58739c2c9ebc1d57b3cf y ZIP táctico 15965346721 SHA256 2ee648d190f4bcdb164cf6caed197f41c23a701de78b47b31de2430bce50855d descargados y revalidados localmente con Python/Pillow: CRC, 47+22 hashes de PNG y 41+16 diferencias exactas; humo 1344 px, fuego 949 px. Ejecutadas de nuevo en contenedor las cinco pruebas Bash de copia/hash (legacy, ausencia, vacío, reemplazo, alteración), 5/5; sólo fixtures, no WebGL. Main adf4f9a0: seis archivos externos sin solape, incluidos BattleSession y su QA. Integrar tres archivos de auditor ya aprobados; 27 archivos A08 previstos. Gate táctico/nativo/histórico exacto para este árbol; conservar #1244 y #1231 durante sus pruebas y no publicar antes de revisión WebGL. No tocar reglas, modelos externos o automatizaciones. Android físico sigue pendiente.


### Validación WebGL V1.10.1 y promoción del PR #1244
Pages 47595152251 SUCCESS, build concluido; deploy skipped por ser PR. Artifact 15964968857 SHA256 8ff906caed362647fe39adbe2544e520bdc1d982764e9811f0dd52e917191217 descargado y verificado en contenedor: CRC, manifest/served exactos, source 108f8d57, bundle 427291429f8011e6a788fc5e40ae437084b3297deabd21e50b3c4a5233950ff5, modelo 43a2def26ae6237d7cdd7178587b068ecc85229c4959f87bb8fae21bd910e225. Dos alias a08 1280x720 / bombardero 844x390, 3520 triángulos, 75 mallas, 8 facciones, 5 estados, 0 transparencias, 0 errores de navegador, encuadre 82% ancho / 58.5–59.3% alto. Es evidencia de predeploy V1.10.1, no publicación V1.10.2. Main eff32203 integra #1231: preservar sus dos disparadores G16 exactos (patch reversible) y dos blobs de BattleSession/test de compras pagadas. Reusar PR #1244 por fast-forward sin force; validar candidato V1.10.2 consolidado y el nuevo WebGL, no fusionar antes de CI satisfactoria. El auditor también requiere los dos archivos fuente exactos. No modificar otros frentes.
