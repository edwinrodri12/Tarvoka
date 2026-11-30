# A02 — Dron FPV · V1 EN DESARROLLO

Siguiente unidad del catálogo tras A01 FINAL. Escultura ficticia de cuatro rotores protegidos, corona de facción, visor y carcasa. Modelo visual nativo, no especificación física. No se cambian reglas ni estadísticas. Dos LOD, ocho facciones, animación visual de movimiento e impacto. Pendientes CI, refinamiento, daño y revisión del visor.

## V2 — revisión de silueta

V1 pasó la prueba nativa 45659746138 y APK; las capturas 15044940979 muestran una silueta demasiado redondeada y color uniforme. V2 cambia solo la escultura visual de carcasa, corona, parte inferior y uniones decorativas a volúmenes biselados cerrados; pigmento opaco gradual en la geometría existente de los protectores. No se modifican los rotores animados, estadísticas ni lógica. QA añade cierre, winding, colores y cuatro vistas. Pendientes CI y revisión; se mantiene en desarrollo.

## V3 — acabado de la escultura exterior

V2 validada en Godot (45662099742) y APK (45662099726). Inspección del artefacto 15045202607: nueva silueta correcta, frontal aún redondeado y protector de color excesivamente uniforme. V3 cambia la cara decorativa por dos volúmenes biselados opacos, incorpora pigmento tonal en la carcasa existente y modera la pintura de los protectores. Conserva ocho colores oficiales, animaciones y LOD. Añade verificación de cierre, solapamiento visual y quinto ángulo de inspección. No se cambia la lógica de juego. Pendiente QA V3 y publicación.

## V4 — normales y lectura de superficies

V3 aprobada en QA nativa 45662716883; 21 renders del artefacto 15046441455. V4 conserva exactamente las posiciones y triángulos de la escultura V3. Asigna normales exteriores por cara para separar ópticamente tapas, biseles y paredes; conserva winding horario y verifica el cierre por posiciones. Corona y distintivos comparten pigmento opaco por vértice, con el color oficial completo en la parte superior y transición sombreada en el borde; se aclara ligeramente el tono neutral inferior. QA comprueba normales unitarias y planas, pigmentos, siete vistas y 16 combinaciones. Solo arte ficticio, sin cambios de catálogo ni de mecánicas. CI y publicación pendientes.

## V5 — identidad gráfica de la escultura

V4 pasó QA nativa 45663568352 y compilación Android 45663568410. Se revisaron 23 capturas reales del artefacto 15046861780. V5 añade relieves ornamentales cerrados de la corona y parte posterior en los dos LOD, más dos acentos y una insignia inferior solo en LOD13. Se conservan la silueta, colores principales, lógica y animaciones previas. QA verifica presencia, cierre, solapamiento AABB y separación de LOD. Pendientes nuevas capturas, CI y publicación. Sin cambios a otros modelos ni mecánicas.

## V6 — coherencia de materiales y recursos visuales

Acabado tonal opaco en el frontal decorativo y su marco, carcasa gris ligeramente más clara y contraste neutro automático para la insignia superior según luminancia de la pintura oficial. Los cuatro protectores comparten una sola malla y material por instancia; se mantienen posiciones, topología y cantidad de triángulos. QA añade comprobación de recursos compartidos, contraste, pigmentos y opacidad. V5 aún estaba en CI al iniciar V6; ambas revisiones requieren validación. Sin cambios de armamento, mecanismos reales, animaciones, estadísticas ni otras unidades.

## V7 — animaciones de presentación

V6 QA nativa 45665256338, APK 45665256201 y reglas 45665256190 aprobadas. V7 añade una pose de suspensión puramente visual, suaviza los movimientos de presentación y la reacción a impacto, restablece exactamente la pose al inicio y final, incorpora controles en el catálogo del Studio compartido y cancela el tween al cambiar de unidad o facción. Pruebas de poses intermedias y restauración en 16 combinaciones. Sin cambios a geometría, mecánicas, armamento, navegación ni estadísticas. Pendiente CI y publicación V7.

## V8 — cinco estados de daño puramente visual

D0 restaura los materiales originales; D1–D4 aplican tonos de desgaste progresivos, D2–D4 muestran volúmenes de humo estilizados y D4 una pose de ruina. Controles en el mismo Studio, daño conservado al cambiar facción y al detener animación. No cambia HP ni reglas, ni representa mecánica física real. QA verifica 80 estados, materiales opacos, restauración, bloqueo de pose de presentación D4 y cinco capturas reales. V7 aún no tenía ejecuciones registradas al comenzar; V8 requiere CI y publicación.

## V9 — acabado del daño de presentación

Variación tonal de desgaste entre superficies ornamentales, preservación del color de facción en D1–D3, humo opaco estilizado con transición tonal y oscilación de presentación, caída D4 interpolada en el mismo Studio. Detener o cambiar de facción conserva el estado; D0 restaura todos los recursos originales. QA amplía verificación de la caída y restauración de cada material. V7/V8 todavía no mostraban ejecuciones al iniciar esta revisión; no se afirma validación ni publicación. Sin cambios a reglas o mecánicas reales.

## V10 — inventario de recursos de presentación

Se añade informe JSON de las 80 combinaciones de las ocho facciones, dos LOD y cinco estados visuales, con instancias visibles, triángulos y recursos únicos de malla y material. Se conserva la geometría y el presupuesto existente de triángulos; se verifica un máximo inicial de 40 instancias visibles. No se presentan estos conteos como FPS, memoria o batería medida en Android. Pendientes ejecución, sincronización segura con main y publicación. No se alteran mecánicas ni modelos de otras unidades.

## V11 — candidato de revisión y validación del visor

V10 verificada en 80 estados (45672543112, artefacto 15049803591); APK 45672543084, reglas 45672543209 y construcción Studio 45672542959 correctos. En D0 LOD8: 27 instancias / 2436 triángulos; LOD13: 34 / 5688. Máximo D3: LOD8 29 / 2636, LOD13 36 / 5888. El trabajo no mide FPS o RAM de teléfono. V11 conserva el arte V10 sin cambios: añade evidencia de entrada WebGL de solo lectura y prueba Chromium de las dos rutas A02/fpv, selector, opacidad y catálogo de animaciones. La marca de revisión de Studio identifica el código exacto. El despliegue público está reservado a main, no se declara publicado ni aprobado. Pendiente prueba de navegador V11, decisión artística y regresión independiente G13.

## V12 — acabado estilizado del humo para revisión

V11 nativa 45679598133 y APK 45679598443 correctas. La construcción WebGL V11 seguía ejecutándose al comenzar. V12 refina exclusivamente el efecto de presentación D2–D4 con tres volúmenes opacos superpuestos, tonalidad moderada y una malla compartida; LOD8 conserva segmentos y anillos previos, LOD13 mejora suavidad. D0 y geometría del cuerpo intactos. QA verifica solapamiento, reutilización, LOD y presupuesto. El informe de recursos se identifica V12. Prueba WebGL y publicación pendientes; no se afirma aprobación artística ni se cambian reglas.

## V13 — reparación de la integración editorial

V12 nativa 45680700033, APK 45680699952 y reglas 45680699891 correctas. Publicación 45680699971 falló al preparar los campamentos: el candidato estaba desfasado respecto de main y faltaba CampMedicalSculptV3.gd. Se integra main 71387f6b con sus archivos de campamento médico V3 y se conservan las siete rutas del A02; no se omite ninguna comprobación. Se añade un mensaje de error explícito con el archivo faltante y se fija la fuente de main a la revisión del evento. Sin cambios a arte V12 ni lógica. Pendiente nueva ejecución WebGL y publicación efectiva.

## V13.1 — compatibilidad con la revisión del ingeniero

QA nativa 45684237774, Android 45684238037 y cuatro campamentos 45684237874 correctas. Preparación de fuentes del Studio 45684237658 superada; exportación pendiente al sincronizar. Main 398650a5 incorpora tres commits adicionales del ingeniero; se aplican únicamente los cambios del A02 sobre esa revisión sin modificar su arte ni sus pruebas. El conflicto editorial se resuelve manteniendo ambos conjuntos de cambios. No se considera publicada ni aprobada esta unidad hasta verificar el navegador y el despliegue.

## V16 — refinamiento visual del deterioro (candidato)

Rama independiente desde e2532da3 para no cancelar las pruebas de V15. Los tres volúmenes decorativos de humo conservan una sola malla opaca y los presupuestos de detalle. Se ajustan la asimetría, anchura, inclinación y movimiento visual; D4 conserva visibles y estáticas las piezas de presentación, sin desapariciones abruptas. D0 conserva el modelo intacto. QA amplía la verificación de inclinaciones, estados inválidos, piezas visibles y restauración exacta. Los identificadores del visor y del manifiesto se actualizan a V16. Pendientes compilación Godot, comparación real de los renders, navegador, Android y publicación. Sin cambios a estadísticas, reglas, navegación ni otras unidades.

## V16.3 — inspección integrada

Auditoría pública 45902899868 confirmó V16 (commit bd44a74a), paquete íntegro y WebGL en ambas resoluciones. V16.3 incorporó cámaras frontal, posterior, laterales, superior e inferior y giro 360°, conservando foco al cambiar facción. QA 45903346923, 45903346947, 45903346982 y 45903347076 correctas; cinco capturas del Studio (15157765682). Integrada en main 01a6024e. Publicación de cámaras pendiente de comprobación independiente.

## V17 — acabado satinado y transición de normales (candidato)

Suaviza únicamente las normales horizontales de paredes y biseles (42 % hacia la dirección radial) sin alterar vértices, silueta, triángulos, planos superior/inferior ni cierre. Ajuste moderado de rugosidad y reflectancia de pigmentos opacos. Pruebas de topología exacta, normales unitarias hacia afuera, diversidad angular, pigmento y acabado; conserva estados D0–D4 y controles. Identidad V17 en Studio y manifiesto. Pendientes compilación Godot, comparación visual y despliegue. Sin cambios de catálogo, juego ni otras unidades.

## V18 — revisión del acabado inferior (candidato separado)

V17 nativa 45906266524 y APK 45906266416 correctas; comparación visual de los 52 renders y 80 estados confirma suavizado discreto, inventario idéntico a V16. La V18 conserva la geometría de la carcasa inferior, diferencia su pigmento, recupera contraste de la insignia y añade dos relieves ornamentales cerrados e integrados, solo LOD13. LOD8 intacto en triángulos e instancias. D0 LOD13 previsto: 36 mallas/5808 triángulos; D4 máximo previsto 39/6672. Estos conteos son expectativas a comprobar en Godot, no mediciones. QA y manifiesto preparados; rama separada para preservar CI de V17. Sin cambios de reglas ni otras unidades.


## V18.1 — iluminación de inspección inferior (candidato)

La V17 se integró en main 8045d3e6 tras superar QA nativa, Android, reglas y WebGL. La publicación V16.3 45906128221 verificó la revisión 01a6024e y su paquete público. En capturas V17 se detecta iluminación inferior insuficiente para revisar el acabado. V18.1 añade únicamente una luz direccional blanca moderada, hija de la cámara del Studio y activa exclusivamente en la inspección inferior del A02; se desactiva al salir, cambiar de unidad o restablecer cámara. Pruebas verifican aislamiento y reutilización. No modifica el entorno compartido, geometría, materiales, animaciones ni juego. Rama separada para conservar CI V18. Pendiente validación Godot y comparación real de capturas.

## V19 — referencia artística Bastion (candidato)

El usuario solicita elevar el acabado de A02 al estándar visual del Bastion, no considerar la unidad terminada por pasar QA técnica. Comparación de capturas reales P06 15156604740 y A02 V18 15158576987: el A02 tiene superficies lisas y menor riqueza visual a corta distancia. Primera revisión: pigmentación ornamental opaca de múltiples tonos sobre la corona, textura UV compartida 128×128 con mipmaps, segmentación decorativa de color en las superficies anulares; sin añadir partes, modificar dimensiones, mecanismo, animaciones o reglas. Se preservan triángulos, contornos cerrados y colores oficiales. QA comprueba textura opaca, reutilización, UV, presupuesto y navegador. El Bastion es referencia de acabado, no de estructura. Pendientes renders Godot y evaluación artística; no FINAL.

## V20 — atlas ornamental de cuatro familias (candidato)

V19 proyectaba UV desde arriba, dejando paredes con coordenadas colapsadas. V20 separa las familias superior, inferior, lateral y extremos mediante un atlas opaco compartido de 256×256 con mipmaps; aplica motivos gráficos distintos a corona, casco y base, sin añadir geometría ni piezas funcionales. Comprobación matemática independiente de las 60 caras: 4 regiones ocupadas (6/6/36/12 triángulos), ningún cruce de zona, coordenadas locales 0.03125–0.96875 y área UV no degenerada (producto cruzado mínimo 0.008005). Esto no sustituye la compilación ni render real. Se conserva el presupuesto de V18. Rama independiente para no cancelar V19. Referencia global de calidad en docs/UNIT_ART_QUALITY_STANDARD.md. Pendientes renders, revisión y aprobación del usuario.

### Ampliación V20 — relieve y contraste real de materiales

Antes de abrir la revisión V20 se añade un mapa de rugosidad opaco de 256×256 con mipmaps, compartido por corona/casco/base, y dos relieves puramente ornamentales de la corona en una sola malla cerrada. No representan mecanismos ni piezas funcionales. El cálculo independiente de los 16 vértices del contorno máximo de los relieves confirma una distancia mínima de 0.0146 unidades de escena al borde del plano superior; cruzan ese plano con solapamiento positivo de 0.016 y sobresalen 0.016. LOD8 mantiene exactamente la geometría previa. Presupuesto esperado D0: LOD8 27 mallas/2436 triángulos, LOD13 37/5928; máximo D4 LOD13 40/6792. Pendientes medición real, 55 capturas, revisión de materiales, WebGL y Android. El estándar Bastion exige evaluación visual, no sólo pruebas numéricas; A02 sigue EN REVISIÓN.

## V21 — identidad ornamental frontal y trasera (candidato aislado)

La revisión de V20 detectó que los extremos compartían un motivo. V21 asigna familias de pigmentación independientes al frente y a la parte trasera, con formas gráficas amplias y contrastadas. Conserva silueta, geometría, animaciones, reglas y todas las piezas de V20. Dos texturas opacas compartidas de 512×256 con mipmaps, cinco regiones ocupadas de 128×128; coste teórico sin comprimir RGBA8 de ambas cadenas: 1,398,104 bytes, frente a aproximadamente 699 KiB/KB de V20 (no medición de RAM real). Comprobación matemática independiente: 60 triángulos UV, repartidos 6 superior, 6 inferior, 36 laterales, 6 frontal y 6 trasero; margen local 0.03125–0.96875, producto cruzado UV mínimo 0.00400254, ningún cruce de región. Presupuestos previstos de V20 sin cambios: LOD8 D0 27/2436; LOD13 D0 37/5928. Esta rama no se envía todavía a CI para no aumentar la cola de V19 y V20. Requiere comparación visual, compilación real y aprobación artística expresa antes de integrar. No FINAL.

### Revisión real V19/V20 y encuadre V21

V19 23/23 y V20 21/21 comprobaciones correctas. Artefactos nativos 15161372880 y 15162931479: 55 PNG verificados por huella y 80 estados cada uno; V20 D0 LOD8 27/2436, LOD13 37/5928; picos 30/2736 y 40/6792. Todas las geometrías LOD8 coinciden con V18. Las capturas muestran capas de pigmento y relieves en corona más definidos, pero los exteriores todavía se ven demasiado simples respecto al Bastion. Las dos macros de extremo anteriores quedaron recortadas; V21 centra sus sujetos usando las AABB reales transformadas y comprueba los ocho vértices proyectados en pantalla. Pendiente render de las macros V21. V20 integrada en main 018047aac902fe265b0890446fda153ee721212d con árbol idéntico al candidato validado. V21 sigue EN REVISIÓN y no se considera aprobada artísticamente.

## V22 — coherencia ornamental exterior (candidato)

V21 native artifact 15164821186 y V20 artifact 15162931479: 110 huellas PNG verificadas, matrices de 80 estados idénticas. La macro frontal/trasera V21 ya centra el modelo; la macro superior recorta deliberadamente parte del exterior. Comparación real muestra cambio de pigmento de extremos discreto; las superficies grises externas siguen demasiado planas respecto al Bastion. V22 aplica a las cuatro superficies ornamentales existentes el recurso de malla de pigmentación y el material opaco compartidos de la carcasa central, con la textura y la rugosidad ya existentes; sin geometría nueva ni cambios de dimensiones, animación, mecanismos, comportamiento o reglas. Pruebas verifican reutilización exacta de malla/material en ambos LOD y conservan presupuestos esperados. Requiere revisión de render real, no aprobación artística. Rama aislada hasta reconciliar V21.

## V23 — revisión de paleta ornamental (candidato aislado)

Comparación real de V21 (15164821186) y V22 (15164738390): 55 imágenes por versión verificadas por SHA-256; 80 estados de recursos idénticos. La textura en las superficies exteriores mejora, pero el conjunto sigue pareciendo demasiado brillante y simple. V23 modera los pigmentos exteriores y las insignias claras, sin alterar el color oficial de facción de la corona ni la geometría, animaciones o reglas. Comprobación independiente de la diferencia de luminancia de las ocho facciones respecto a la insignia: 0.339–0.492, superior al umbral existente 0.25. Pendiente render real de V23 y aprobación artística; no FINAL.

## V24 — reducción del brillo ornamental (candidato aislado)

V23 artifact 15167006226 y V22 artifact 15164738390: 110 PNG con SHA-256 comprobado y 80 estados de recursos iguales. 54/55 rectángulos de máscara coinciden; D2 varía de [230,312,730,521] a [230,312,729,516], cobertura 0.07599 a 0.06789. La imagen muestra la misma composición y humo, con áreas más oscuras; la métrica no prueba geometría idéntica. Las ocho facciones siguen reconocibles, pero el cambio de paleta es insuficiente para el acabado sobrio de Bastion. V24 modifica exclusivamente valores de materiales de ornamentación: rugosidad corona 0.88, superficies neutras 0.86, exteriores 0.90 y relieve 0.80; especular 0.20–0.25. Conserva la pintura oficial, todas las mallas, UV, animaciones y mecánicas. Pruebas nativas verifican parámetros; render aún pendiente. No se considera aprobación artística.

## V25 — jerarquía gráfica ornamental (candidato aislado)

V24 superó las 23 comprobaciones y se integró en ba9c1adc con árbol idéntico al candidato validado. Comparación real V23/V24: 110 PNG con SHA-256 verificado, 80 estados idénticos, 54/55 límites de máscara iguales; luminancia media descriptiva de píxeles compartidos de las 16 vistas de facción/LOD 113.71 a 107.29 (escala RGB 8 bits, no reflectancia física). Se observan reflejos más moderados, pero los campos exteriores aún parecen uniformes. V25 intensifica la separación gráfica entre zonas neutras y pigmento de facción sobre las mismas superficies decorativas. Sin geometría, recursos extra, cambios funcionales o mecánicas. Pruebas de color y render pendientes. No es aprobación artística.

## V26 — identidad gráfica central (candidato aislado)

V25 y V24: 110 PNG verificados, 80 estados iguales, 55/55 límites de máscara iguales y delta máximo de cobertura 0.00078. El contraste exterior mejora, pero la composición central aún es demasiado simple. V26 añade un motivo gráfico impreso de identificación A02 y un borde de contraste al atlas opaco compartido; conserva geometría, UV, dimensiones de atlas, animaciones y reglas. La legibilidad en el modelo y los ocho colores debe comprobarse con renders reales. No es aprobación artística.

## V27 — profundidad tonal ornamental (candidato aislado)

V26 integrada en 4599b299 tras finalizar las comprobaciones disponibles. V27 incorpora pares de pigmento claro y oscuro en los campos ornamentales exteriores y sus bordes existentes, conservando la inscripción V26 y el atlas compartido de 512×256. Sin geometría, UV, texturas adicionales, animaciones ni cambios de reglas. Se comprueban muestras exactas y contraste de los pares, identidad del Studio y recursos existentes. Pendientes renders nativos comparativos, WebGL y evaluación artística frente al Bastion. No es aprobación artística.

## V28 — campos ornamentales por cara (candidato aislado)

La revisión independiente V26/V27 verificó 110 PNG de 960×680, 80 estados de recursos iguales, 55/55 límites de máscara iguales y delta máximo de cobertura 0.00030. Las ocho facciones siguen distinguibles visualmente; los cambios V27 son muy sutiles frente al Bastion. V28 introduce campos de pigmento opaco más amplios y diferenciados en corona, base, laterales y extremos; conserva la inscripción A02, los cinco campos del atlas, colores oficiales, UV, dimensiones, geometría, animación y reglas. Se conserva la rama V27 para su propia integración. Requiere renders reales y revisión artística; no es aprobación final.

## V29 — acabado ornamental mate de los anillos (candidato aislado)

Comparación V27/V28: 110 PNG de 960×680 verificados por SHA-256, 80 estados de recursos exactamente iguales, 55/55 límites de máscara iguales, delta máximo de cobertura 0.00114, 55/55 hashes cambiaron. El acabado de los anillos exteriores continúa visualmente dominante y uniforme. V29 acentúa la separación de campos de pigmento existentes y añade una transición tonal neutra, con rugosidad 0.96 y especular 0.12 en el material compartido de anillos. No cambia geometría, recursos, UV, colores oficiales, animación ni reglas. Conserva V28 y exige revisión nativa y WebGL antes de integrar; no es aprobación artística.

## V30 — coherencia de pigmento neutro (candidato aislado)

V29.1 corrigió una aserción antigua V24 de brillo sin modificar el arte. Comparación real V28/V29: 110 PNG verificados, 80 estados de recursos iguales, 54/55 límites registrados iguales, diferencia máxima de cobertura 0.00689; el único límite diferente corresponde a D2 y no implica cambios de geometría. Los ocho colores se conservan, pero la transición entre anillos y carcasa sigue visualmente poco cohesionada. V30 modifica exclusivamente pigmentos neutros de la carcasa y el acabado compartido (rugosidad 0.92, especular 0.17). Conserva los colores oficiales, anillos V29, atlas V28, mallas, UV, recursos, animaciones y reglas. Las muestras exactas de pigmento y material se comprueban en pruebas nativas. Pendientes capturas reales y evaluación artística; no es aprobación final.

## V31 — jerarquía gráfica ornamental (candidato aislado)

V30 integrada en 611fa51a tras 21/21 workflows; V29.1 integrada en 9787641a tras 23/23. Auditoría real V29/V30: 110 PNG verificados, 55 vistas emparejadas, 80 estados de recursos iguales y 55 límites registrados iguales; delta máximo de cobertura .00688. Las ocho facciones se distinguen; el contraste entre campos ornamentales todavía es discreto frente a Bastion. V31 introduce un marco impreso oscuro, campo interior más claro y tono intermedio en corona, con acentos simétricos laterales y franjas gráficas exteriores. Mantiene la inscripción A02, los muestreos previos, colores oficiales, geometría, UV, atlas compartido de 512×256, materiales, recursos, animación y reglas. Pruebas exactas de pigmento y contraste; pendientes renders nativos y WebGL. No es aprobación artística. La macro superior es un recorte intencional de la corona; la vista superior completa sigue disponible.

## V32 — composición de campos ornamentales amplios (candidato aislado)

V31 integrada en f804cbff tras 23/23 workflows. Auditoría V30/V31: 110 PNG verificados, 55 vistas emparejadas, 80 estados de recursos iguales, 55 límites registrados iguales y delta máximo de cobertura .00113. Se revisaron las 16 vistas de facciones/LOD, las 10 de inspección y las secuencias de daño y animación. La corona gana contraste pero los anillos conservan parches irregulares. V32 sustituye la frecuencia gráfica anterior por dos campos de pigmento amplios y opuestos; exclusivamente arte de color por vértice. Conserva geometría, UV, material mate V29, atlas V31, colores oficiales, recursos, animación y reglas. Las pruebas comparan distancias de color de los campos superiores en ambas LOD y ocho facciones. Pendientes renders reales y WebGL. No es aprobación artística final.

## V33 — contraste visual progresivo de daño (candidato aislado)

V32 native artifact 15292364465 comparado con V31 15293181174: 110 PNG verificados, 55 vistas emparejadas, 80 estados de recursos iguales, 54 límites registrados iguales, diferencia máxima de cobertura .00182 (D2). La distribución de color de los anillos es más ordenada, pero D1 y D2 todavía se distinguen poco. V33 modifica únicamente el tinte ornamental por etapa, la rugosidad progresiva y el gradiente gris de las tres formas de humo ya existentes. Mantiene geometría, recursos, UV, texturas, colores oficiales D0, poses, animación, visibilidad escalonada y reglas. Pruebas exactas de materiales de todas las piezas en los cinco estados, ocho facciones y dos LOD; no modifica la lógica de daño. Pendientes capturas reales y WebGL; no es aprobación artística final. Rama apilada sobre V32 mientras termina su validación y se resuelve la integración con main actualizado.

## V34 — continuidad visual del humo ornamental (candidato aislado)

V33 superó 21/21 workflows; la comparación de los artifacts nativos V32 15292364465 y V33 15293574122 verificó 110 PNG, 80 estados de recursos idénticos, 48/55 huellas idénticas y siete cambios previstos (D1–D4 y tres capturas de destrucción). El humo aún recuerda formas sólidas separadas. V34 acerca y ensancha las tres formas existentes y reduce el contraste entre capas mediante un gradiente gris más uniforme. Mantiene malla compartida, presupuesto geométrico, opacidad, visibilidad por etapa, animaciones, materiales D0 y reglas. Pruebas de posiciones, escalas, gradiente, solapamiento y restauración exacta. Pendiente render nativo y visor WebGL; no es aprobación artística final. Rama apilada sobre integración V32/V33 #759; no sobrescribir cambios independientes en main.

## V35 — transición artística de destrucción (candidato aislado)

V34 superó la prueba nativa (artifact 15294588233). Comparación real con V33 15293574122: 110 PNG verificados, 55 vistas emparejadas, 80 estados de recursos iguales, 49/55 huellas idénticas, 51/55 límites registrados iguales y delta máximo de cobertura .00084. Solo D2–D4 y tres vistas de destrucción cambian. El humo sigue siendo estilizado y opaco. V35 incorpora una inclinación intermedia y transición de giro más suave en la demostración artística D4, manteniendo los mismos extremos, tiempo, desplazamiento vertical, recursos, materiales, visibilidad y reglas. Pruebas de poses deterministas, muestreo no secuencial, descenso monótono, extremos y restauración. Parte del árbol combinado A02 V33 + destructor V1.31 (#762); conserva V34 y requiere validación nativa/WebGL del conjunto. No es aprobación final.

## V36 — contraste del acabado frontal (candidato aislado)

V35 pasó la prueba nativa y compilación Android. Comparación real V34 15294588233 / V35 15294778118: 110 PNG verificados, 80 estados de recursos iguales, 54/55 huellas y límites registrados iguales. Solo cambia el fotograma intermedio de destrucción (delta máximo de cobertura .00647). V36 distingue el panel ornamental frontal satinado de su marco mate oscuro mediante pigmento opaco y acabado de los dos materiales existentes. Mantiene las mallas cerradas, texturas, UV, identidad de facción, recursos, animaciones y reglas. Pruebas de extremos del pigmento, rugosidad, especular y opacidad en ambas LOD y ocho facciones. Pendiente render y validación del conjunto; no aprobación artística final.

## V37 — candidato de cierre artístico

V36.1 native run 46224385839 superó la comprobación de pigmento con tolerancia máxima de un nivel de canal. Auditoría real V35 15294778118 / V36 15294814669: 110 PNG verificados, 55 vistas, 80 estados de recursos iguales, 55 límites iguales, delta máximo .00231 y 2 huellas idénticas. Candidato V37 parte de main 2ef8657b (incluye destructor V1.33) y conserva las cinco fuentes A02 de V36.1 como base artística. Mejora sustancial final: seis motivos ornamentales cerrados, integrados en el mismo recurso hero de relieve (antes dos); humo ornamental esculpido con pigmento opaco por vértice, igual topología, recuento y recursos que la esfera previa. No cambia geometría de la unidad de partida, colores oficiales, reglas, animaciones, visibilidad ni instancias. Presupuesto previsto: LOD8 D0 27 instancias/2436 triángulos, D4 30/2736; LOD13 D0 37/6168 y D4 40/7032 (240 triángulos ornamentales adicionales, solo inspección). No son mediciones FPS. Pruebas de presupuesto exacto de 80 estados, pigmento opaco, topología de humo y seis relieves cerrados/embebidos. Requiere 55 capturas reales, comparación P06, pruebas nativas/Android/WebGL y publicación verificada. Evitar nuevas iteraciones cromáticas marginales; si el resultado cumple el estándar, presentar al usuario como candidato para aprobación, nunca FINAL sin su aprobación explícita.

## Cierre artístico aprobado por el usuario — 29 de noviembre de 2026

El usuario aprueba expresamente el nivel artístico del A02 y autoriza cerrarlo e integrarlo. V37 queda congelada como versión artística definitiva; no más revisiones ornamentales salvo defectos críticos. Evidencia nativa real 15296349839 (SHA-256 cc653e16112fcc0cf9c8a126536689d14f56be841e233156bb2382cebf9fbbb4): 55 PNG, 80 estados de recursos, LOD8 D0 27/2436 y D4 30/2736; LOD13 D0 37/6168 y D4 40/7032. Comparación independiente V36.1/V37: 110 PNG verificados, 40 estados LOD8 idénticos, 40 estados LOD13 con exactamente +240 triángulos y otros recuentos idénticos, 53/55 límites de máscara idénticos, delta máximo de cobertura .00072. Los PNG LOD8 no son idénticos por hash; diferencia de píxeles por encima de 6 niveles de canal .00002604 en las ocho capturas intactas. No se afirma identidad pixel a pixel ni medición FPS. La revisión V37 pasó 23/24 workflows, incluido nativo, reglas y Android. El único fallo del navegador (46226646451) compara erróneamente 5928 triángulos históricos con los 6168 observados; se corrige la expectativa exacta y se registra la aprobación en el selector y manifiesto, sin cambiar la geometría ni las mecánicas. Pendiente validar el commit corregido, integrar y comprobar la publicación real. No confundir cierre artístico aprobado con publicación confirmada.
