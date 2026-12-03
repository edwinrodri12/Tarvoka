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
