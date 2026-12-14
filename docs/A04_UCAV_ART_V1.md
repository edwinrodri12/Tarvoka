# A04 — Dron aéreo de combate reutilizable, arte nativo V1

Estado: EN REVISIÓN, primera escultura funcional aislada. Reserva de alcance A04 (role ucav) a partir de main 66acf4a7a2bd46bf085473af66abae6e07bab840; M06 integrada en #1786. No se altera el motor ni el catálogo: el perfil A04 existente en ModernArsenal conserva sus reglas. No se trabaja A06, que tiene frente propio #1745.

- Identidad artística original: perfil alar barrido y fuselaje integrado, seis piezas de malla cerrada, materiales opacos, marcas de facción como regiones de la propia superficie, tres LOD con silueta conservada y recursos de malla compartidos.
- Primeras poses reversibles de vuelo e impacto. Sin simulación de armamento ni acción autoritativa; completar daños, destrucción, animación de combate, iluminación/materiales, acabado hero y verdadera integración en fábrica/visor/mapa en pasos posteriores.
- QA nativa: 27 variantes, comprobación geométrica de aristas, presupuesto, opacidad, cache, restauración y 17 PNG reales desde seis cámaras, ocho facciones y dos poses. No afirmar aprobación antes de que ejecute el workflow a04-native-v1.yml. No se ha publicado ni integrado este candidato inicial.
- Archivos reservados scripts/ui/A04CombatDroneV1.gd, tests/test_a04_combat_drone_v1.gd y workflow A04. No modificar aún host compartido UnitModels3D/BastionStudioAdapter de otros frentes.
- Siguiente paso: revisar importación Godot 4.3, las capturas reales y corregir geometría; elevar acabado al nivel Bastion antes de promover.
