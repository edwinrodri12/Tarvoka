# A02 — auditoría de todas las vistas nativas

Ejecutar con Python 3 y Pillow, usando los ZIP originales de GitHub Actions:

```sh
python tools/review_a02_all_views.py baseline.zip candidate.zip --output build/qa/a02-review
```

Verifica los SHA-256, formato y tamaño de cada captura, las 80 combinaciones de recursos, inventario de vistas y metadatos de cobertura. Produce cinco hojas comparativas (facciones, órbita, inspección, daño y animación), más `review.json` con diferencias y archivos no emparejados. Los límites y la cobertura proceden de los metadatos nativos, no de una nueva segmentación. No es medición FPS, ni calificación artística, ni aprobación final.

Validación del blob exacto e17cbf6cc2acc421ef984b2a81f87f84fb616faf con V27 artifact 15171455702 y V28 artifact 15289441937: 110 PNG verificados, 55 vistas emparejadas, 80 estados de recursos iguales, 55 límites registrados iguales, delta máximo de cobertura 0.00114. Control V28/V28 sin cambios y PNG alterado rechazado. Revisar visualmente las cinco hojas y contrastar con Bastion antes de concluir calidad artística. Mantener el código del juego y el visor sin cambios.
