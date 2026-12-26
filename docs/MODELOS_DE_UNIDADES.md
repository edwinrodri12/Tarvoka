# Modelos definitivos: una malla por unidad

Cada unidad se dibuja con una sola malla, hecha de antemano a partir de sus esculturas definitivas. La animan los mismos nodos y el mismo código de siempre.

## Qué hay

| Archivo | Qué hace |
|---|---|
| `assets/units/finished/<tipo>.res` | Los 36 tipos con sus ocho facciones: malla, versiones ligeras, malla de sombra y nodos que la mueven (19 MB) |
| `assets/units/finished/camp_<tipo>_<estado>.res` | Los cuatro campamentos, en tres estados cada uno: entero (0), tocado (1) y medio en ruinas (2) (4,9 MB) |
| `scripts/ui/UnitArtShelf.gd` | Lee los archivos, casi siempre en segundo plano, y entrega la unidad con los colores de su facción |
| `scripts/ui/UnitBody3D.gd` | Mira dónde está cada nodo y lleva consigo esa parte de la malla. También el daño, los quemados y el brillo de los motores |
| `assets/shaders/finished_unit.gdshader` | Color y acabado por vértice, y hasta 96 partes móviles |
| `tools/bake_unit_art.gd`, `unit_art_bench.gd`, `unit_art_sweep.gd`, `unit_art_print.gd` | Fabrican los archivos |

Los usan la batalla, la historia, la Academia, la tienda, el Arsenal y las miniaturas.

## Reglas

- **Las fábricas originales mandan.** Un `.res` no se edita a mano.
- **Si cambia el aspecto o el movimiento de una unidad, se hornea otra vez.** `tests/test_finished_units.gd` construye los modelos por piezas, los compara y dice cuál se ha quedado viejo.
- **Todas las calidades usan estos modelos.** Cuestan menos que los reducidos. Los reducidos solo quedan para un tipo sin archivo, y sus pruebas empiezan con `tests/reduced_models.gd`.
- **Los shaders de las piezas van en archivos `.gdshader`.** Uno creado por código y guardado dentro de un `.res` se convierte en otro objeto: el código que lo busca no lo reconoce y la tarjeta lo compila otra vez.
- **Un efecto con un tipo de pintura nuevo** se añade a `scripts/ui/BattleWarmup3D.gd`. Si falta, fallan `test_battle_warmup` o `test_finished_units`.

## Hornear

Hace falta una ventana: la tarjeta gráfica dice qué triángulos se ven.

```powershell
$env:UNITS="tank,apc"
godot --path . --rendering-method gl_compatibility --script tools/bake_unit_art.gd
```

- Sin `UNITS` salen los 36 tipos y los 12 campamentos (`camp_medico_0`…). Solo los 36, en cinco procesos a la vez, tardan de 12 a 15 minutos en este PC. El tanque solo, unos 160 s.
- `OUT` escribe en otra carpeta. `PRINTS=1` solo actualiza las huellas, para cambios que no se ven.
- Las miniaturas son aparte: `tools/bake_model_catalog.gd` y después `--import`.

## Campamentos

Se montan, se dañan y se dibujan como las unidades: una malla y su sombra. Los hacen las mismas fábricas (`CampModels3DV1.gd`) y se colocan igual que antes.

- **Al abrir la batalla** se leen los cuatro enteros. Los dañados se leen cuando hay uno de ese tipo en el mapa: los doce a la vez ocupan 17,5 MB de memoria de vídeo.
- **Diferencia a propósito:** no llevan las dos lámparas de taller (`V43_InteriorLight` y `V32_StationLight`). En la batalla iluminaban la casilla entera y las vecinas, y obligaban a la tarjeta a compilar programas nuevos. El resto coincide con las piezas salvo en un 0,02 a 0,13 % de los puntos.

En este PC, 16 × 12 con 15 unidades y 5 campamentos, en calidad alta:

| | Por piezas | Una malla | Sin campamentos |
|---|---|---|---|
| Cada fotograma en calma | 14,0 ms | 6,4 ms | 6,3 ms |
| Dibujos por fotograma | 870 | 272 | 260 |
| Pausa más larga al disparar a uno | 507 ms | 38 ms | |

## Piezas que estaban mal

Las fábricas siguen igual; los archivos horneados llevan la corrección.

- **Iluminadas por dentro.** En el tanque, el 70 % de la superficie tenía la luz del revés; en la guerra electrónica, el 28 %; en el antiaéreo móvil, el 18 %; en el SAM, el 14 %. Por eso se veían casi negras.
- **Del revés, con huecos.** Techos del camión de suministros, piezas de la guerra electrónica, del tanque y del helicóptero de ataque, y las ruedas reflejadas de lanzacohetes, artillería, obús y transportes.

## Medidas

En este PC (Intel Iris Xe), 24 × 18 con 72 unidades de los 36 tipos:

| | Por piezas | Una malla |
|---|---|---|
| Calidad alta: abrir | 59,4 s | 6,1 s |
| Calidad alta: cada fotograma | 156 a 206 ms | 17 a 24 ms |
| Calidad alta: dibujos por fotograma | 14.858 | 772 |
| Calidad normal: abrir | 13,1 s (reducidos) | 5,5 s |
| Calidad normal: cada fotograma | 60 a 72 ms (reducidos) | 17 a 18 ms |
| Calidad normal: memoria de vídeo | 51 MB (reducidos) | 104 MB |

La calidad alta por piezas se midió con otro proceso en marcha. En un teléfono no se ha medido nada.

## Lo que hace Godot 4.3 en Compatibility

- **Versiones ligeras.** Con cámara ortográfica, el motor usa una versión cuando su error × la escala no pasa de medio píxel. Para la sombra multiplica por la distancia, así que siempre cogía la más pobre: por eso la sombra tiene malla propia.
- **La pasada de luz** se reconoce en el shader con `CAMERA_VISIBLE_LAYERS`: no existe `IN_SHADOW_PASS`.
- **Formatos `CUSTOM` de 8 bits:** solo llega bien el primer byte. Se usan decimales.
- **Un programa por tipo de pintura.** Cuentan los interruptores del material, no sus colores, números ni texturas. Compilar uno cuesta de 90 a 300 ms aquí. Se guardan en disco, y el motor los suelta de la memoria con el último material que los usa.
- **MultiMesh reflejados:** el motor no corrige las caras de las copias con escala negativa, y en los nodos sueltos sí.
- **`extra_cull_margin` muy grande** cierra el motor. Se usa `custom_aabb`.
- **Barniz:** una luz de frente y a la altura de la cámara convierte los techos planos en manchas blancas. En las vistas previas va rasante.
- **Sin ventana** no se pueden leer las copias de un MultiMesh: las ruedas del antiaéreo móvil y del SAM solo se comprueban con ventana.
