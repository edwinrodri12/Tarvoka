# A1 · Identidad visual del catálogo

Continúa el diagnóstico de [A1](A1_IDENTIDADES.md) y la revisión Android #1857. Los seis pares coincidían en el atlas de partida (0–1 píxeles de diferencia). Se conservan chasis, IDs lógicos, reglas, coste y guardados. No se ha fusionado el prototipo G14 de otra rama.

**Integrado** en `BattleTerrain3D._make_units` y `ModelCatalog3D.build`. `TacticalVariants3D.gd` monta equipamiento sólido en los pivotes existentes, comparte mallas y materiales por facción mediante la caché y agrupa piezas estáticas. Las variantes son Baluarte con pala y blindaje lateral, Lanzador con dos cohetes, G08 con estación elevada y lanzadores laterales, G10 con cañón largo y freno de boca, G14 con cuatro misiles. Arsenal usa el modelo interactivo. Compras, fichas y lista de Arsenal usan las celdas de `assets/catalog/faction_0..7.png` a través de `UnitArtIcon`. Las 40 celdas se renderizan desde los modelos de Arsenal, sin modificar el atlas neutro.

## Reproducción en Godot 4.3

Ejecutar desde la raíz con pantalla GL disponible. La opción final `--variants` limita el horneado a las cinco variantes. Omitir `-- --variants` para reconstruir también el resto del catálogo.

```sh
godot --rendering-method gl_compatibility --audio-driver Dummy --script tools/bake_model_catalog.gd -- --variants
godot --headless --editor --import
godot --rendering-method gl_compatibility --audio-driver Dummy --script tests/test_catalog_equipment.gd
godot --rendering-method gl_compatibility --audio-driver Dummy --script tests/test_arsenal_model_catalog.gd
python3 tools/qa/probe_catalog_duplicates.py --require-distinct
```

Alternativa sin Pillow para el último paso, `godot --headless --script tools/qa/probe_catalog_duplicates.gd -- --require-distinct`. El modo estricto rechaza cualquier pareja con 163 píxeles o menos de diferencia mayor a 8/255 en cualquier facción. Este umbral detecta regresiones en los recursos, sin certificar por sí solo su calidad artística.


## Visor naval nativo

Se recuperaron cuatro entradas del [PR #1847](https://github.com/edwinrodri12/Tarvoka/pull/1847) con las fábricas y animaciones originales. El selector nativo ofrece 33 entradas de unidad entre modelos y variantes. Se conservaron los índices de las 29 anteriores. La prueba de catálogo cubrió las ocho facciones y la variante neutral, LOD 6/8/13, daño al cambiar de color, navegación, hundimiento y vuelta a Bastion. Se verificó el encuadre en horizontal y vertical con un solo SubViewport.

- [Corbeta M03](qa/integracion/naval/m03_corvette-1280.png)
- [Fragata M04](qa/integracion/naval/m04_frigate-1280.png)
- [Buque de desembarco M07](qa/integracion/naval/m07_landing-1280.png) y [encuadre vertical](qa/integracion/naval/m07_landing-720.png)
- [Dron naval M08](qa/integracion/naval/m08_usv-1280.png)
- [Resultados de Godot 4.3 con Mesa](qa/integracion/naval/resultados.txt)

El helicóptero HAT-29 V14.15 se identifica como A05. A01 corresponde al dron de reconocimiento. Las pruebas de etiquetas se basan en los códigos del Arsenal y los índices de los dos roles.

Las dependencias de las cuatro entradas quedan declaradas mediante precarga. La auditoría de recursos reconoce sus fábricas, controles y cámaras sin referencias faltantes.
