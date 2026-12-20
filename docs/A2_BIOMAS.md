# A2 · Acabado de biomas: comparación con V21 (2026-12-17)

Pregunta de #1857: ¿empeoró el acabado de los biomas? Edwin recuerda un acabado superior.

**Ámbito de esta evidencia:**
- Escritorio Windows con Godot 4.3 oficial, `gl_compatibility`, ventana de 1280×720.
- Clima despejado, semilla 7341, mapa de 24×18, sin niebla.
- Recorrido real: `Main`, después `_open_battle_3d`.
- Sin Android, sin clima variable y sin el tablero 2D.

## Herramientas (reproducibles)

- `tools/qa/capture_a2_biomes.gd -- <salida> [semilla] [tamaño de cámara]`:
  - Captura la vista 3D de los seis biomas.
  - Registra el tamaño de cámara efectivo y la mediana del tiempo por cuadro.
  - Necesita renderizador (no `--headless`). No guarda la partida.
- `tools/qa/compare_png_dirs.gd -- <a> <b> [diferencias]`:
  - Compara píxel a píxel los PNG con el mismo nombre en dos carpetas.
  - Funciona en `--headless`.

## Resultados

1. **El render es determinista.** Dos ejecuciones del mismo commit dan 0 píxeles distintos en los seis biomas.

2. **Esta rama no altera el terreno.** Comparación entre la base `d70727d` y la rama:
   - Cambia entre el 1,0 % y el 1,2 % de los píxeles en cada bioma, y siempre se trata de unidades.
   - Terreno, vegetación, relieve, carretera y edificios coinciden píxel a píxel.
   - Las unidades usan los mismos modelos con el mismo detalle; solo cambia su orientación, por el rumbo persistente de R2.
   - Las cachés de R1 (sectores de terreno, plantillas) no modifican la imagen.

3. **Materiales iguales que en V21.** Se comparó `9b2cdfea` (2 de diciembre, última corrección de superficies V21) con la rama, usando el encuadre de cámara de V21 en una copia temporal sin commit:
   - Paletas, variación de casillas, dunas, vegetación, picos nevados y pavimento son equivalentes.
   - La rama renderiza la vista 3D a resolución completa (1280×720); V21 lo hacía a la mitad (640×360). Hoy la imagen es más nítida, no menos.

4. **La diferencia que se percibe es la cámara.**
   - V21 miraba el terreno desde unos 52° (`posición = dirección·0,64 + arriba·0,83`).
   - El commit `dd5dda34` (16 de diciembre, «restore 2:1 framing») fijó `ELEVATION := PI/6` (30°), el encuadre 2:1 clásico.
   - Con 30°, el suelo se escorza aproximadamente un 37 % más (sen 30° = 0,50 frente a sen 52° ≈ 0,79). Dunas, pavimento y casillas ocupan menos pantalla y se leen más planos.
   - El cambio fue deliberado, así que no se ha revertido.

5. **Perfil Android.** La calidad alta es la opción por defecto en Android. Solo el ahorro de batería limita la resolución a 640×400 y apaga sombras y precipitación (`tactical_render_shrink`, `BattleWeather3D.advance`). No hay otra reducción específica para Android.

## Decisión pendiente de Edwin

Opciones si quiere recuperar la lectura de superficies de V21. Ninguna se ha aplicado.

- **A.** Mantener 2:1 (30°) y reforzar el relieve visual a ese ángulo: contraste de dunas, juntas de pavimento y sombreado de casillas. Exige nuevas comparativas y medir el coste por cuadro.
- **B.** Volver a una elevación intermedia, entre 40° y 45°.
- **C.** Ofrecer la elevación como preferencia de cámara.

B y C cambian el encuadre aprobado el 16 de diciembre, así que necesitan su autorización.

## Pendiente

- Repetir la comparación en un dispositivo Android real (calidad alta y ahorro).
- Repetir con lluvia y nieve.
- Comparar el tablero 2D.
- Comparar la vista previa de escaramuza.
- Los tiempos por cuadro en escritorio están limitados por la sincronización vertical (unos 16,6 ms) y no sirven para comparar rendimiento.
