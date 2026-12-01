# Médico en el visor general — revisión V70

Snapshot aislado de `38fe8ac29e18e6c4777ecd22424629d084062226` (Godot nativo 46379744642, 160 configuraciones y 455 PNG, Android y reglas exitosos). V68 0f72cac8 pasó Chromium: 128 mallas, 10 piezas, cero transparencias/errores y vista nativa. V69 WebGL exitoso. V70 conserva el rig, distintivos y LOD8, y añade cuello protector, contraste de coraza y dos cierres conformados; requiere validación propia del paquete combinado. No es aprobación artística. Ruta `?unidad=medico` en el visor único. No se reemplaza el arte táctico ni los modelos de otros roles. Integración reconstruida sobre main `740718ce0454a8a808f57bba3b9263b02d785955` con hunks localizados de #864, sin descartar A07, IA ni otras modificaciones concurrentes.

## Identidad dinámica de la revisión

La evidencia del modelo ya no queda congelada al entrar por enlace: se vuelve a publicar al seleccionar otra unidad, categoría, facción, LOD o daño. La edición real V1/V2-LOD8/V70 se deriva de la malla y sus metadatos, no del título del selector. Se comprueba el restablecimiento al detalle y la ausencia de recibos médicos en otras unidades. Cambio independiente de la geometría y de la candidatura V70 en validación.

## Candidato V71 consolidado

V71 bd1623af38fc2dcd03e4b853c4cb2d0f51d0d3be: native 46383905146, Android 46383905057 y reglas 46383905305 PASS; Pages pendiente. V70 Pages 46379744919 PASS. Se conserva el recibo dinámico e753bbe0 y se incorpora main 8318ec346257aa58bdfb977c39ec3b6c87a1a5e9 (A07 V3.7) por hunks exactos. El V71 aislado requiere su propia validación combinada; no cambia modelos tácticos. 

## Consolidación V72 y comprobación pública

V72 6f9ce970d48afbafb24c4f1986e16df1e5c1b1eb: native 46386157259, Android 46386156928, reglas 46386157028 y Pages 46386157081 PASS. Candidato V71 563779e0: cinco checks principales PASS y recibo WebGL 133 mallas, cero errores/transparencias. Main 3f535daea7bec8b70f057af5c121dc4551105f3f incorpora nueve commits concurrentes A07; se conservan hunks exactos, pruebas y archivos de otros roles. V72 aislada añade prueba de las tres piezas esculpidas y gate post-deploy de revisión, SHA de escultura/kit, enlace y paquete exacto. No implica aprobación artística ni publicación efectiva.

## V73 posterior a la integración V72

V72 fusionada en main a9e9aa96de5062f9dae2e068e13eafbc5756d7ea mediante #882; ejecución pública 46592226364 activada. V73 3e583ea9f634f48047ccd2b2605b30c572b8058a pasó native/Android/reglas/WebGL, artefacto 15456737566 con 458 capturas reales. La candidatura V73 es independiente, no altera el despliegue V72 ni los modelos tácticos. El recibo comprueba seis piezas inferiores; la prueba WebGL médica se conserva como script ejecutable y se repite con el mismo manifiesto tanto antes como después de publicar, en escritorio y móvil horizontal. No se considera aprobación artística. 

## V74 y encuadre real del médico

V72 pública confirmada en 46592226364 (a9e9aa96). V73 candidata 7156bcd2: cinco checks PASS, WebGL escritorio y móvil 133 mallas, sin errores/transparencias; fusionada en ff16e8b0. Artefacto 15460188488 inspeccionado: la captura móvil muestra casco parcialmente fuera del encuadre. V74 d792c9bbcb74a7af13104899d220c1b9f1bc6804 pasó native/Android/reglas/WebGL; 459 capturas totales en 15459753788. Candidato sobre main ff8dadcc6bce381541608db4b0e5f44b13dc785f preserva los cinco cambios concurrentes A07, exige ambas tapas y corrige encuadre con límites proyectados de mallas visibles, centro real y tamaño de viewport; conserva zoom, modo casco y LOD8, restaura cámara al salir y verifica encuadre en Godot y Chromium (también post-deploy). No es aprobación artística.

## Seguimiento de cámara V74 — inspección 360 y casco

V73 móvil real (15460188488) confirma casco recortado. V74 #907 corrige cuerpo completo; esta rama independiente no reinicia sus pruebas. El encuadre del casco utiliza la geometría real de CabezaRig y CuelloProtegido. La vuelta 360 utiliza envolvente radial conservadora de las esquinas de cada AABB, proyectada sobre ejes de cámara; no cambia la cámara cada fotograma. El arrastre manual y cambio de foco cancelan el giro; al terminar vuelve al encuadre ajustado. Pruebas nativas en ambas resoluciones, 24 ángulos por foco y resolución, límites proyectados y restauración al ingeniero. No se modifica geometría ni gameplay. CI pendiente; no fusionar antes de validar #907.

## Candidato consolidado V74 y píxeles reales

V73 pública confirmada en 46595952680, deploy 142472794869 PASS (ff16e8b0; PCK ba86b642fc5f540a27274a4810c419f6bb5c09d365d83f82b5ddb1a600d83da8), Chromium público desktop/móvil V73 133 mallas. Capturas V73 muestran casco recortado en ambas resoluciones. Se consolida #914 con V74 #907 y main 127b03d36bcf0c49a2a6b5ccf58544f93d8a9bf1: cambios de IA P010 y A07 preservados, único solapamiento UnitModels3D resuelto con dos cambios de identidad médica sobre el archivo main. Se añade prueba PNG de fondo/primer plano y cuatro márgenes, con rectángulo nativo normalizado y exclusión del menú HTML. CI exacta pendiente; V75/V76 independientes.


## Seguimiento aislado — ciclo de vida del giro médico

La inspección estática de 85d450d4 detectó que Restablecer cámara no abandona el foco casco ni cancela el Tween 360, Stop sólo detiene la animación de postura y salir a edificios u otra categoría no invalida explícitamente el giro. Candidato independiente: cancelar y limpiar Tween médico antes de reset/Stop/cambio de unidad o categoría, restaurar foco general al reset y reenfocar al detener. Prueba de controles reales, invalidación de Tween, dos fotogramas sin cambio de yaw y liberación de cámara al pasar a edificios/ingeniero. Sin geometría, reglas, táctico ni G05 modificados. Pendiente validación Godot y conciliación con #914; no publicar por separado ni reiniciar su CI existente.


## Consolidación y corrección del contrato Tween (1 dic.)

85d450d4 aprobó native 46599851146, Android 46599851507, reglas 46599851371, A07 46599851165 y Pages 46599851603, incluida prueba PNG de encuadre escritorio/móvil. #928 529de604 pasó native/Android/reglas/A07, pero Pages 46602463874 falló cinco aserciones inmediatas is_valid() en test_infantry_studio_v2_review.gd. Código fuente Godot 4.3-stable tween.cpp: kill() cambia running=false/dead=true, no valid; SceneTree::process_tweens llama clear() cuando step() retorna false. Se conserva el código de cancelación y se prueba is_running() inmediatamente, is_valid() tras dos fotogramas y yaw estable, incluyendo pausa/reemplazo y cambio al ingeniero. Nueva rama sobre main 97d8b6802bef8ff738ed5d66f41b9682a72669e2, cuatro commits de IA/reglas/visibilidad preservados; seis archivos médicos sin solapamiento, blobs originales comprobados antes de copiar. Requiere CI exacta y verificación pública; no fusionar #914/#928 por separado. V77 aa35615c pasó cuatro checks y 298 PNG familia; permanece en rama artística sin afectar esta publicación.


## V78 — candidato aislado del visor único

Preparado sobre #933 9f8fd1730896a9d5b7d4002739a35747a8c6b116 sin reiniciar su CI. Copias de InfantrySculptFinishV2.gd e InfantryVariantsV4.gd del commit de arte f196b782f1177d2bdcdaf21e05b8439bd1df2195, normalizando exclusivamente class_name y preload de escultura al par MedicStudioSculptReview/MedicStudioKitReview. Comparación textual exacta al retirar bloques V75–V78 y sus categorías de materiales recupera los dos archivos V74 byte por byte. No cambia factory, InfantrySculptFinishV2, InfantryVariantsV4, G05, mecánicas ni LOD8 táctico. Recibo nativo distingue V74–V78 mediante mallas y metadatos efectivos; prueba negativa retira un marcador V78 y exige V77; V1/LOD8 no heredan nuevas piezas. Manifest/etiqueta/gate Chromium requieren los cuatro grupos de piezas nuevos. Preparación anticipada únicamente: no fusionar antes de PASS exacto de #933 y #936, revisión de macros V78 y CI propia de este candidato. Publicar sólo tras reconciliar main y comprobar artefacto real después de despliegue.


## V78 — consolidación sobre main actual

#933 9f8fd173: native, Android, A07 y Pages PASS; reglas en curso. WebGL y PCK comprobados en artefactos 15505435898 y 15503368159. G13 V22 falla V11 histórico #755 en las ocho facciones; no cambia geometría ni aserciones G13. #939 b5c2a64c: cinco gates PASS (native 46677642994, Android 46677642895, reglas 46677642828, A07 46677643069, Pages 46677642932). Artefactos V78 15503808609 y 15503759229: 144 mallas, ninguna transparencia, encuadre superior 14.31%/14.36%, raíz 32.548.448 bytes SHA256 f66b980ab57a6d915f2884289d5f3d6f5d5adeb0e388b810e3dc39a2c4e9755f. Módulos exactos del arte f196b782, SHA256 74cd9863... y 794a6aff... coinciden con manifest. V78 vista real frontal conserva silueta y añade nueve mallas respecto a V74; falta revisar macros traseras del arte #936. QA offline #943/#945 fusionadas, 16 tests. Nueva rama sobre main 05d9e5e7419415554c12061903891a746b58909c (incluye último cambio de logística): aplicar únicamente 26 hunks médicos de #933/#939 a Pages, BastionStudioAdapter y UnitModels3D; preservar revisión dinámica M01 y _fighter_queue_web_report concurrente en _switch_category. Otros cuatro archivos sin cambios concurrentes por blob. No publicar hasta QA #936, macros reales y CI exacta de esta consolidación. V78 sustituye V74; no fusionar ramas previas por separado. No aprobación artística final.


## V79 — actualización directa del visor integrado

#947 V78 fusionado en main aaa6f6e5d9ce51a2cf544f29170455bd53692885 después de cinco gates PASS; G13 V11 histórico sigue fallando en #755, no suprimido. Artefactos exactos 15510500889/15510721233: 144 mallas, cero errores, cuerpo completo, margen superior 14.31% escritorio/14.36% móvil, PCK raíz 32600928 bytes SHA256 e8bdbb9cbe5bcd2dd7171b3bd4b4c350753a269122e4cf39325167f5158e6caa y manifest idéntico. Integrado no significa publicado. Arte V79 92535d19694997327a69e6a468496938f5b67814 cuatro gates PASS: native 46682962344, Android 46682962592, reglas 46682962575 y WebGL 46682962517. Artefacto 15508596185: 465 PNG decodificadas, 300 familia; macros posteriores comparadas con V78 muestran borde inferior de la placa limpio, persiste una pequeña transición superior entre tejido y hombrera. 160 configuraciones, médico facción 0 LOD13 23424 triángulos/144 mallas/81 materiales/305816 bytes texturas; LOD8 5500/75/41/0, igual a V78. Copia exacta de InfantryVariantsV4 a MedicStudioKitReview con sustituciones class_name/preload; escultura idéntica. Recibo exige cuatro placas de envolvente V79 y soporte posterior; pruebas negativas del recibo y auditor offline, se conserva V1/LOD8 y cámara. Se publica como revisión, no aprobación artística. No tocar modelos tácticos ni G05. Verificar CI exacta y estado público antes de afirmar despliegue.


## V80 — ajuste proximal de mangas, candidato apilado

Arte V80 8870d23be8693c362bf6494fd994f7a6367521ce: native 46698691041, Android 46698691293 y reglas 46698691094 PASS; Pages 46698691142 en curso al preparar esta integración. Artefacto nativo 15514967150: 465 PNG decodificadas (300 familia), desviación RGB mínima 9.314674 en 96×96. Comparación real de macros posteriores V79/V80: desaparece franja superior verde, borde de cerámica más limpio, silueta frontal y maletín conservados; mejora localizada, no aprobación artística definitiva. Comparación de las 160 configuraciones V79/V80: 0 diferencias en 6 campos de recursos (triángulos, mallas, superficies, materiales, texturas activas y bytes decodificados). Médico f0 hero 23424 triángulos/144 mallas/81 materiales/14 texturas/305816 bytes; táctico 5500/75/41/0/0. Snapshot exacto de escultura V80 sólo cambia class_name; kit V79 idéntico al arte V80 tras normalización. Recibo físico exige dos mangas existentes cerradas (960 vértices de caras), mismo padre articulado, marcador V80; prueba negativa baja a V79, LOD8 no hereda detalle. Manifiesto y prueba WebGL exigen tucked_sleeves=2; auditor rechaza campo ausente, incorrecto o de tipo no entero. Candidato sobre #953 d98d5e4b; no fusionar antes de consolidar su padre y revisar CI exacta. V78 main aaa6f6e5, publicación push 46697463586 todavía en proceso. Sin cambios tácticos ni G05. Validación final de la revisión sigue pendiente.

## V81 — candidato apilado de costuras continuas

Snapshot de arte 2bdc839c00142eb6590c867939d5c14e87da0427 (#963): kit exacto, sólo class_name y preload adaptados; escultura V80 idéntica al arte V81. Conserva dos nodos originales y 96 triángulos por costura, 34 muestras, materiales V76, cruz central y anclaje. Recibo del visor exige dos ArrayMesh reales de 288 vértices de caras, padre maletín y marcador V81; al retirar cualquiera baja a V80, LOD8 no hereda detalle. Manifiesto, WebGL y auditor independiente requieren continuous_seams=2 en escritorio y móvil, incluidos recibos públicos; pruebas negativas de ausencia, tipo y valor. Arte #963 y visor #959 todavía requieren CI exacta y revisión visual, no fusionar ni afirmar publicación antes de validarlos. Sin cambios en factory táctico, G05, A07, M01 ni rendimiento global.

Refuerzo del recibo V81: además de contar las mallas físicas, cada costura debe ser visible en el árbol del visor. QA oculta cada pieza, retira temporalmente su recurso Mesh y verifica que no pueda identificarse como V81; después restaura visibilidad/recurso y exige recuperación del recibo correcto. No modifica geometría, materiales ni otras unidades.


## V81 — consolidación técnica sobre main (1 dic.)

Base d2406824a52b96099481400e592239d32f13ef8f incorpora campaña C02/C03 y cambios concurrentes M01/Pages. Candidato #966 1bc1a6c7c39e6e981369631ee0b0e5a611a1b0bf; arte #963 2bdc839c00142eb6590c867939d5c14e87da0427. Nueve hunks médicos de #953/#959/#966 aplican de forma única al workflow actual y reconstruyen byte por byte el workflow de #966 al aplicarlos a la base antigua. Siete archivos restantes sin modificación concurrente según compare; seis blobs del candidato copiados íntegros, registro ampliado. V79 integración 5/5 PASS; V80/V81 pendientes de CI exacta y revisión visual. Rama de preparación, sin publicar ni tocar G05, factory táctico o mecánicas. No fusionar hasta validar todos los gates y reconciliar main si vuelve a avanzar.
