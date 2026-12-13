# M08 — Dron naval de superficie (USV), V1.0

Fecha: 2026-12-13. Reserva de arte naval posterior a la aprobación definitiva de M07. Rama art/m08-usv-v1-20261213. Base main 30b281e6d0069adcd54ec9e3dc5df831d3518bb2. Consulta de PR abiertos y ramas por M08 sin coincidencias; no se encontraron módulos dedicados en scripts/ui. No intervenir M01/M02/M03/M05/M07 ni archivos compartidos durante el desarrollo inicial.

## Alcance

- Familia existente M08 / usv en MILITARY_UNIT_CATALOG.md, UNIT_ROSTER_AUDIT_V02.md y ModernArsenal.gd. No alterar reglas, producción, estadísticas, guardados ni comportamiento de combate. Las acciones del modelo son exclusivamente visuales.
- Fábrica nativa scripts/ui/M08SurfaceDroneV1.gd: casco cerrado estilizado, cubierta y carenado sensor facetados, pigmento de las ocho facciones, óptica, antenas, registros de servicio, elementos de popa, estela, tres LOD (6/8/13), caché de mallas inmutables, material procedural de cubierta con mipmaps para LOD8/13. Animaciones visuales de navegación, barrido de sensor, impacto, humo, fuego, hundimiento y reparación. Primera iteración, no afirmar calidad equivalente a Bastion.
- Commits 23f9b104 y 4437f6d9 (fábrica, reset de impacto; blob 22cee93fac48acbf36e4c08e32b91c58de29e705). Tests ce7108d9 y 19bb8c91 (blob b0fed97e05d3864cf52336aae402158908c3338e); workflow e33e77f9789e9fee6e2ee73892929e5241b9907d.
- Preflight matemático independiente de los literales exactos: casco 76 triángulos, 114 aristas, volumen orientado -.6588724183333333, área mínima .00086944; cubierta 60/90, volumen -.148862968, área mínima .00135014; módulo 60/90, volumen -.04533250533333333, área mínima .0011286. Cero aristas de incidencia u orientación incorrectas. No equivale a importación ni render Godot.
- QA nativa programada: 27 variantes, paridad de facción, inventario y presupuesto progresivo, opacidad, caché de casco, geometría cerrada, estados de daño D0-D4, reparación exacta, rechazo de entradas inválidas y seis capturas reales 1000x750 con auditor SHA PNG/RGB. El run [49176829419](https://github.com/edwinrodri12/Tarvoka/actions/runs/49176829419) del commit e33e77f9 está QUEUED. No iniciar otra ejecución sin motivo.

## Reanudación

Recuperar el run exacto, resolver cualquier error real, descargar ZIP y verificar SHA256/CRC/PNG/RGB. Inspeccionar proporciones, acoplamiento de cubierta/sensores y propulsión, aspecto de daño y lectura a distancia; comparar con Bastion. Refinar únicamente defectos demostrados. Luego conectar el rol existente al mapa y al visor único, con pruebas de integración y publicación coordinadas. No afirmar modelo final, integración, APK o FPS sin evidencia. M07 queda cerrado artísticamente; su publicación pendiente sigue en run 49175335763, no duplicar ni alterar su modelo.
