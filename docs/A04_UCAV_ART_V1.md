# A04 — Dron aéreo de combate reutilizable, arte nativo V1

Estado: EN REVISIÓN, primera escultura funcional aislada. Reserva de alcance A04 (role ucav) a partir de main 66acf4a7a2bd46bf085473af66abae6e07bab840; M06 integrada en #1786. No se altera el motor ni el catálogo: el perfil A04 existente en ModernArsenal conserva sus reglas. No se trabaja A06, que tiene frente propio #1745.

- Identidad artística original: perfil alar barrido y fuselaje integrado, seis piezas de malla cerrada, materiales opacos, marcas de facción como regiones de la propia superficie, tres LOD con silueta conservada y recursos de malla compartidos.
- Primeras poses reversibles de vuelo e impacto. Sin simulación de armamento ni acción autoritativa; completar daños, destrucción, animación de combate, iluminación/materiales, acabado hero y verdadera integración en fábrica/visor/mapa en pasos posteriores.
- QA nativa: 27 variantes, comprobación geométrica de aristas, presupuesto, opacidad, cache, restauración y 17 PNG reales desde seis cámaras, ocho facciones y dos poses. No afirmar aprobación antes de que ejecute el workflow a04-native-v1.yml. No se ha publicado ni integrado este candidato inicial.
- Archivos reservados scripts/ui/A04CombatDroneV1.gd, tests/test_a04_combat_drone_v1.gd y workflow A04. No modificar aún host compartido UnitModels3D/BastionStudioAdapter de otros frentes.
- Siguiente paso: revisar importación Godot 4.3, las capturas reales y corregir geometría; elevar acabado al nivel Bastion antes de promover.

## V1.1 — superficies y primer daño visual
- Suavizado de normales obtenido de tangentes reales, UV continuas y costura de material compartida; atlas opaco 256×256 con mipmaps reservado a inspección, sin carga de texturas en LOD tácticos.
- Añadidos humo, llama y destello visual con malla cerrada reutilizada, 5 estados de daño, pose de impacto/ataque, restos inclinados y restauración exacta. Se rechaza ataque en destruido e inputs inválidos sin mutar. Sin modificar autoridad ni mecánicas.
- Ampliada QA a 27 variantes, UV/normales, cache, aislamiento de material, 5 estados por variante y 22 capturas esperadas. La revisión anterior 49380808042 conserva su ejecución independiente; ambas requieren inspección real antes de declarar calidad. PR #1810 reserva A04. M06 postmerge 49380181025 aún en curso.

- Diagnóstico del primer run 49380808042: importación válida, pero Godot 4.3 rechazó la asignación condicional de Array sin tipo a Array[Vector3] en _tri:25. Las mallas vacías provocaron los errores de material posteriores; no fue un problema de orden del árbol. Se corrige en V1.1 la construcción del orden de vértices con literal tipado e intercambio explícito de índices, y las dimensiones de la textura se comprueban con get_width/get_height. Se preservan los controles geométricos y de imagen. Validación nueva pendiente.
