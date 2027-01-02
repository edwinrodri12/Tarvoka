# TARVOKA · Pulso táctico

Los 43 arreglos sustituyen a los de `1fdc46d` en la rama de audio. Las 43 tomas instrumentales se generaron con Sound para TARVOKA, con descripciones de instrumentación, tempo y arco dramático. Se editaron las frases, las entradas, los fundidos y la dinámica. No se usaron grabaciones de otros juegos. La aprobación de los dos másteres V3 es histórica y se conserva íntegra en `../estandarte_v3/manifest_approved.json`. Los nombres de recurso con sufijo `_v3` se mantienen por compatibilidad. La versión audible figura en `soundtrack_manifest.json`.

## Material de edición

Los OGG del repositorio son directamente utilizables por Godot. Las tomas privadas de Sound en WAV de 48 kHz se conservan fuera del repositorio. El proceso de edición requiere esas tomas exactas. No es posible reconstruirlas a partir de las instrucciones creativas. El renderizador identifica los originales y comprueba las salidas por SHA-256. `edits.json` registra los desplazamientos y las longitudes en muestras de entrada, el solapamiento de cada bucle en milisegundos y el tratamiento de los finales.

Para repetir el renderizado con Python 3.12, NumPy 2.3.5 y SciPy 1.17.0 desde este directorio, usar una carpeta de destino nueva.

```sh
python render.py /ruta/a/tomas /ruta/nueva/wav
```

Se codificaron los WAV estéreo de 44,1 kHz con FFmpeg 7.1.5 y libvorbis a calidad 5. En la codificación para el juego se aplicaron +0,5 dB a `orden_onix` y `sindicato_violeta` antes de medir su ganancia de reproducción. El número de serie de un archivo OGG puede cambiar al recodificarlo. Cada sustitución requiere recalcular los hashes, la sonoridad y la revisión artística.

## Criterios de escucha

- Los motivos de guitarra y metales unen al menú con el combate. En las dos piezas de Estandarte de acero se busca una entrada directa y un pulso reconocible.
- Norte contrapone metales y guitarra. Escarlata usa guitarras pesadas a medio tiempo. Verde se apoya en órgano y percusión. Solar usa bajo en octavas. Violeta alterna sintetizadores con cortes. Ámbar combina guitarra y timbales. Turquesa acentúa el contratiempo. Ónix usa un ostinato grave.
- La campaña pasa de la curiosidad al conflicto y la pérdida, después al espionaje y la resolución. La introducción recupera el piano inicial bajo la última tarjeta y conserva 79 segundos.
- Revisar la transición entre el tema de cada facción y su poder, la fatiga en partidas largas, la claridad del bajo en altavoces pequeños y la diferencia entre menús, alertas y resultados.

El [registro de verificación](../../../../docs/OST43_PULSO_TACTICO.md) distingue las pruebas del motor de la aprobación artística.
