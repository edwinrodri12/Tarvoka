# Compartir mapas de escaramuza sin conexión

En **Escaramuza**, desplázate por la columna del mapa hasta **Código de mapa**.
Elige el escenario, el tamaño y el bioma. Para un mapa aleatorio, elige
también la semilla. **Copiar mapa** genera el código del terreno actual.
Sin soporte de portapapeles, **Ver código** permite transcribirlo.

El receptor escribe el código o pulsa **Pegar** y luego **Aplicar**.
La vista previa muestra el mapa validado. Los bandos, el clima, la niebla,
las reglas y el turno inicial siguen bajo control del receptor. El terreno
de la partida y el autoguardado se conservan hasta confirmar **Iniciar batalla**.

## Compatibilidad

- `TV1-425-235789-B392A11A` identifica el escenario aleatorio, 40 × 30,
  bioma urbano y semilla 235789. `TV1-311-000000-CD14EC4F` corresponde a
  la costa fija de 24 × 18 con bioma nevado.
- Tras la versión aparecen tres índices de un dígito en el orden escenario,
  tamaño y bioma. Las seis cifras siguientes codifican la semilla de
  1 a 999999. Los escenarios fijos siempre escriben seis ceros.
- Se comparan las ocho primeras cifras hexadecimales de SHA-256 sobre
  la cabecera sin verificador, el identificador interno del bioma y la
  matriz JSON de casillas regenerada localmente, separados por `|`.
  La comprobación detecta errores de transcripción y cambios de generador.
  No acredita autoría ni equilibrio competitivo.
- Se admite escribir en minúsculas y dejar espacios exteriores. Se rechazan
  códigos incompatibles antes de modificar los selectores. El formato no
  admite rutas de archivo, contenido ejecutable, órdenes ni datos de partida.
  La lectura explícita del portapapeles por el botón **Pegar** solo coloca
  códigos válidos en el campo.

## Verificación reproducible

Con Godot 4.3 y recursos importados, ejecuta desde la raíz del repositorio

```sh
python3 tools/run_isolated_godot_qa.py --godot /ruta/a/godot43 tests/test_skirmish_map_code.gd
```

La prueba usa perfiles desechables y cubre los 3 tamaños, los 6 biomas,
las 4 geografías fijas, 6 semillas por combinación, códigos alterados,
previsualización y confirmación de una batalla. La validación de teclado,
portapapeles y tacto en Android físico sigue pendiente. La opción funciona
sin servidor. Continúan pendientes el editor, la biblioteca pública,
las partidas por red y su reconexión.
