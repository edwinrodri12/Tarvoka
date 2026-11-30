# A02 — auditoría de todas las vistas nativas

Ejecutar con Python 3 y Pillow, usando los ZIP originales de GitHub Actions:

```sh
python tools/review_a02_all_views.py baseline.zip candidate.zip --output build/qa/a02-review
```

Verifica los SHA-256, formato y tamaño de cada captura, las 80 combinaciones de recursos, inventario de vistas y metadatos de cobertura. Produce cinco hojas comparativas (facciones, órbita, inspección, daño y animación), más `review.json` con diferencias y archivos no emparejados. Los límites y la cobertura proceden de los metadatos nativos, no de una nueva segmentación. No es medición FPS, ni calificación artística, ni aprobación final.

Validación del blob exacto e17cbf6cc2acc421ef984b2a81f87f84fb616faf con V27 artifact 15171455702 y V28 artifact 15289441937: 110 PNG verificados, 55 vistas emparejadas, 80 estados de recursos iguales, 55 límites registrados iguales, delta máximo de cobertura 0.00114. Control V28/V28 sin cambios y PNG alterado rechazado. Revisar visualmente las cinco hojas y contrastar con Bastion antes de concluir calidad artística. Mantener el código del juego y el visor sin cambios.

## Control estricto de regresiones de alcance

Para revisiones artísticas con los 55 renders actuales y entornos equivalentes:

```sh
python tools/check_a02_art_regression.py v34.zip v35.zip --allow-change 'a02-v14-wreck-1.png' --require-change 'a02-v14-wreck-1.png'
```

Verifica inventario exacto de 55 vistas, SHA-256 de cada PNG, las 80 combinaciones de recursos sin cambios y lista de imágenes permitidas/exigidas. Sin patrones, exige todas las huellas iguales. Devuelve JSON y código 1 si una invariante falla. No mide calidad estética ni FPS; una nueva cámara, renderizador o compresión puede cambiar las huellas. Las revisiones históricas de 52 vistas se revisan con el comparador original, no este control estricto.

Pruebas locales del blob exacto 5eb31b6a5655a3b39b3f372bbcb990d3331645c8: V34 (15294588233) frente a V35 (15294778118) pasa con exactamente un fotograma intermedio autorizado y 80 estados iguales; V35 frente a sí mismo pasa sin cambios; V34/V35 sin autorización falla; V35/V35 exigiendo cambio falla. No modifica el juego ni la publicación.

## Candidato de cierre V37: presupuesto autorizado

El modo estricto mantiene el valor por defecto de cero cambios de recursos. El argumento `--hero-triangle-delta 240` exige exactamente +240 triángulos en las 40 combinaciones LOD13 y cero cambios de triángulos en LOD8; además exige igualdad en todos los recuentos de instancias, mallas y materiales. Ejemplo para V36/V37 (55 imágenes):

```sh
python tools/check_a02_art_regression.py v36.zip v37.zip --hero-triangle-delta 240 --allow-change 'a02-f*-lod13.png' --allow-change 'a02-v2-*.png' --allow-change 'a02-v19-macro-*.png' --allow-change 'a02-v8-d*.png' --allow-change 'a02-v14-*.png' --require-change 'a02-v19-macro-crown.png' --require-change 'a02-v8-d4.png'
```

La lista no autoriza cambios en las ocho capturas intactas LOD8. Validación local del blob exacto 133fb3e276f0af64a7af2edc87e2e9fb92e198b6: ocho controles correctos (cuatro con archivos reales V34/V35/V36, cuatro con ZIP de prueba sintéticos que únicamente alteran el JSON de recursos). El control acepta el incremento hero autorizado y rechaza incremento LOD8, cambio de materiales y delta hero incorrecto. Estos ZIP sintéticos no constituyen evidencia artística V37. Ejecutar sobre su artifact real cuando esté disponible.
