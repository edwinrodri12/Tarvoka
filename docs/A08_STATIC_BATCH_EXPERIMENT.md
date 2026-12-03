# A08 — experimento aislado de agrupación rígida

Base de medición: 58599ed1; proxy 47025708462 aprobado. No modifica el PR #1053, el modelo V1.6, las reglas ni el visor. El coste de 32 unidades sanas fue 1349 llamadas de dibujo totales y 50016 triángulos visibles A08.

El helper experimental combina superficies opacas por material y ancla rígida en fuselaje y alas, conserva mallas de origen ocultas, deja intactas compuertas, controles, extremos alares y daños/efectos, y comparte las mallas combinadas en una caché limitada. Solo LOD6/8. LOD13 de inspección intacto. No se activa en producción.

QA: render real antes/después en la misma escena de batalla (0/1/8/16/32 sanos, D2 y niebla), misma cantidad de triángulos visibles, reducción de llamadas de dibujo, comparación de píxeles con tolerancia explícita y nueve poses cercanas incluyendo repintado, bodega ventral, D0-D4 y caída. Se congelan los efectos ambientales para comparar luego de verificar el estado original del driver. Se preserva la referencia de las mallas originales, por lo que esta prueba no demuestra todavía ahorro de RAM ni FPS en Android físico. Si CI falla no promover a producción. Integrar solamente tras la publicación A08 y verificar reglas/escena/animaciones y memoria.
