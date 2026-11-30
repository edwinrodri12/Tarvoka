# M01 Patrullero — arte nativo V1.0

Rol `patrol` y código M01 existentes en ModernArsenal.gd y campaña C07. No se cambian reglas, estadísticas, compras ni IDs. Seleccionado por prioridad de introducción naval, no por aprobación explícita de orden artístico. Casco cerrado, pintura por vértice, cabina facetada, detalles LOD13, radar, estela, daño D0–D4 y hundimiento visual. Integración en fábrica y selector original; QA prevista 18 variantes y 8 PNG reales, más regresión de escena compartida. Sin aprobación de arte, publicación ni prueba física Android aún.

## V1.1
Módulo visual de proa articulado, destello temporal, detalles de popa y propulsión decorativa, agua compartida del visor, controles de disparo y parada. 13 PNG previstos, incluidos cuatro fotogramas de hundimiento con cámara fija y comparación contra mar vacío. Captura del mismo visor y regresión de salida a tanque/base naval. Pendiente QA nativa y web; sin reglas nuevas.

## V1.2 — revisión de renders V1.1

Run 45903512754 aprobado (18 variantes, 90 estados, 13 PNG; artefacto 15157745973). Se inspeccionaron las 13 imágenes: cabina simple, superficies demasiado oscuras, daño D1–D3 poco distinguible, popa inferior sin detalle visible. V1.2 añade puerta posterior, visera, ventilaciones, iluminación de navegación, relieves de cubierta, rotores visuales articulados, deformación de registro y efectos ampliados. Materiales opacos propios M01 y luz ambiental de QA corregida. 16 PNG previstos con tres encuadres adicionales. No se alteran reglas ni el destructor. Pendiente prueba nativa/web V1.2.

Seguimiento V1.2: animación continua y reversible del humo y fuego, inspección inferior con ocultación temporal de suelo y agua, regreso automático a superficie para hundimiento y regresiones de cámara, estado y efectos. Publicación destructor V1.12 confirmada por push run 45902848167, PASS PUBLIC STUDIO SOURCE AND PACKAGE 101073b64b2b66b0a76c2aa8c507aa1094ad9585. Main avanzó en paralelo; reconciliar antes de fusionar M01.

## V1.3 — reconciliación y silueta

Main 01a6024eb212bb3d53c2df7a57f25927600323ec (cuatro commits paralelos A02) incorporado mediante merge de árbol. Se mantienen sus cinco capturas A02 requeridas y los archivos BastionStudioAdapter y test A02 exactos de main. Pages: ranuras de concurrencia exclusivas M01 PR/push para no desplazar otras publicaciones. Proa más fina y extendida, cubierta con alturas y ancho derivados de estaciones del casco para mantener contacto, marco de ventanas delanteras, remates de cubierta y material mate de defensas. La pose cosmética D3 no deshabilita movilidad del motor; solo D4 rechaza movimiento. Se añaden dos encuadres de proa, 18 PNG previstos. V1.2 APK y reglas aprobados, QA específica y visor pendientes al editar. Sin modificación de estadísticas.

## V1.4 — revisión visual de V1.2

16 capturas reales inspeccionadas, artefacto 15157664353. Los efectos redondos, mástil rectangular y hélices poco integradas requerían revisión. Se añade mástil facetado con base y radar, ejes de propulsión en contacto, detalles de servicio y pasos de cubierta; humo agrupado y llamas cónicas estilizadas, impacto temporal independiente de daño persistente. Materiales opacos y comprobaciones de geometría, estados y limpieza; 20 PNG previstos. No se modifica el destructor ni reglas de combate. QA V1.3 seguía pendiente al editar; V1.4 no validada.

## V1.5 — contraste, identidad y coste geométrico

V1.3 y V1.4 aprobadas en QA nativa (45907147272 y 45907458558; 18 y 20 PNG inspeccionados; artefactos 15159395048 y 15158303395). V1.5 añade relieves laterales, paneles de facción de cabina y contraste de ventanas sin transparencia. Se mide el número real de mallas y triángulos por LOD en todas las facciones y se exige menor geometría en LOD8. No se afirma FPS sin medición en dispositivo. Reconciliados ocho commits de main 8045d3e64ad4fd33c7f62fac32a0bd9c1fedf3fc: conservados A02 V17 y sus pruebas, sin cambios fuera del conjunto M01. Pendiente QA exacta V1.5 y visor; sin cambios tácticos.

## V1.6 — integración visual en mapa táctico

Se detectó que el límite genérico de 8 modelos detallados convierte las unidades restantes en discos. M01 conserva su silueta en todas las unidades visibles: hasta ocho LOD8 y siguientes LOD6, con teselación reducida de esferas, tamaño 0.64 y ajuste de altura a la superficie. La facción artística procede de la selección real; daño D0–D3 deriva de HP actual exclusivamente para representación, D4 nunca aplicado a unidades vivas. Se conserva niebla, coordenadas, ID, reglas, estadísticas y estado de partida. QA de renderer con doce patrulleros visibles y enemigo oculto, dos LOD, recuento de triángulos y estado sin mutación. Pendiente CI; no se afirma rendimiento físico ni publicación. V1.5 aún en cola al comenzar.


## Reanudación 29/11/2026 — M05 aprobado, M01 prioridad siguiente

M05 V1.36 queda congelado por aprobación expresa del propietario en docs/DESTROYER_ART_V17.md (main fc0d0aa). Se recupera M01 V1.6 desde #707 (3cad40d, QA nativa 45908052070 aprobada), rama histórica 180 commits detrás de la base actual. Se portan sólo la fábrica M01, su integración táctica y QA propia, sin copiar archivos compartidos completos ni alterar reglas. El acabado M01 se aísla del atlas y efectos específicos de M05 V1.36; conserva la proyección original del casco, opacidad, variantes y geometría. Pendiente validar sobre main actual y reconciliar el visor compartido, no publicar ni declarar aprobación artística. Revisión visual y nuevas mejoras siguen después de QA.

## V1.7 — cabina y evidencia reproducible

M01 V1.6 recuperada #806, fusionada en main 6cadca7; 34/36 workflows aprobados, incluido M01 46342124917 y M05 46342124933. Los fallos históricos G13 y ciudad civil reproducen respectivamente los mismos mensajes V11 y la aserción test_civilian_city_battle_v5.gd:127 de 45908051895/45908052046. ZIP 15341969408 SHA-256 42cda7e3ea3e321b38f5dfba5c7d93ca1f550f047a5848003b1332dc6041c7a3 confirmado, 20 PNG decodificados 900×650. Inspección: techo rectangular, óptica plana y superficies poco diferenciadas. V1.7 refina techo con seis estaciones y extremos facetados, zócalo oscuro, seis cristales opacos con gradiente neutro compartido y marcos mates, acabados de cubierta/cabina. Sólo LOD13; delta previsto +48 triángulos, mismas mallas, LOD6/8 intactos. Añade 90 estados de carga y SHA-256 de 20 capturas en QA. El destructor V1.36 permanece congelado; no se toca su implementación. Pendiente CI y visor compartido; sin aprobación artística M01.

### Recuperación de visor unificado V1.7

Se recuperan los controles de #707 adaptados al panel rápido actual, sin escenas/visores paralelos: selector de nueve colores, LOD6/8/13, cinco etapas de daño, animaciones y vista inferior. Reutiliza agua y luz inferior compartidas, restaura controles genéricos y suelo al salir; M05 V1.36 no se modifica. Prueba nativa del mismo SubViewport y cámara, pestañas, tres LOD, capturas D0/D3 y salida a tanque/base naval. WebGL añade enlace ?unidad=patrol, menú compacto y comprobación del estado real del modelo a 1280×720 y 844×390. Candidato apilado sobre V1.7 #809, no publicar enlace M01 como disponible hasta verificar despliegue. El cierre técnico M05 #796 tiene cambios concurrentes en los mismos archivos de publicación: reconciliar sus cambios de auditor D3 sin sustituirlos, tras CI.
### Cobertura móvil LOD6 y reconciliación 29/11

Se amplía QA de 18 a 27 variantes: LOD6/8/13 × nueve identidades, 135 estados D0–D4. Se conserva workload.json histórico de 90 estados y se añade workload_lod6.json de 45 estados; CI verifica cobertura exacta y coste visible LOD6 no superior a LOD8 para cada facción/daño, con reducción real en al menos un estado. Las mismas aserciones de cierre, opacidad, movimiento, hundimiento y reparación se ejecutan también en LOD6. No modifica arte, reglas ni M05; resultado pendiente de ejecución nativa. #810 retarget a main y merge no destructivo 7f8ec080 (main 78f2eadb); conserva 9 rutas concurrentes de AI/terreno sin tocar M01. QA nativa anterior 46346548145 y Studio/WebGL 46346814287 aprobados; evidencia 15344682310, 15344469665 y 15344654632. Fallo anterior G13 V11 documentado, no se altera en esta rama. #796 comparte adaptador y workflow Pages; coordinar antes de integrar. Sin aprobación artística ni medición física Android.

### Candidato de integración naval compartida

Rama de reconciliación aislada: se incorporan los cambios de #796 para conservar el enlace de inspección D3 y la auditoría WebGL del M05 V1.36 junto con los controles M01 de #810. Se aplican los hunks exactos del destructor a la versión actual del visor; las herramientas de auditoría se conservan por SHA de blob y no se cambia la geometría de ninguno de los buques. No sustituye ni publica las ramas originales. Pendiente CI combinada, prueba visual y coordinación antes de integrar.

## V1.8 — ornamentación de esmalte de cabina

Inspección local de las 20 capturas nativas V1.7 (15344682310, SHA-256 302cf5d291f4553aeb76ae7e6c9caefb47b282a87f3759a0888ae6b6b6672536): los 20 PNG de 900×650 y sus hashes individuales coinciden; 90 estados únicos. LOD8 D0: 64 mallas/3664 triángulos; D4: 75/4756. LOD13 D0: 115/4492; D4: 130/6112. Referencia Bastion P06: macros del artefacto 15044551896 (ruedas y paneles, no comparación de cámaras equivalente). Defecto visual: techo de color plano y aspecto plástico, humo todavía segmentado. V1.8 prioriza el techo y paneles de cabina: un atlas ornamental opaco RGBA8 de 128² con mipmaps, compartido, UV triplanar ajustada al volumen y acabado mate. Conserva albedo oficial, geometría, materiales existentes, estados, animaciones, LOD6/8 y reglas. Se exigen 22 PNG (20 anteriores y pareja macro LOD8/13), 135 estados, muestras exactas, opacidad completa y recurso compartido. Revisión artística pendiente de renders propios, auditoría y CI combinadas; no se declara FINAL ni se modifica M05. Efectos de daño se revisarán a partir de evidencia V1.8.
