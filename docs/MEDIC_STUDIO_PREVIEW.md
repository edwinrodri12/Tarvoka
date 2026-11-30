# Médico en el visor general — revisión V70

Snapshot aislado de `38fe8ac29e18e6c4777ecd22424629d084062226` (Godot nativo 46379744642, 160 configuraciones y 455 PNG, Android y reglas exitosos). V68 0f72cac8 pasó Chromium: 128 mallas, 10 piezas, cero transparencias/errores y vista nativa. V69 WebGL exitoso. V70 conserva el rig, distintivos y LOD8, y añade cuello protector, contraste de coraza y dos cierres conformados; requiere validación propia del paquete combinado. No es aprobación artística. Ruta `?unidad=medico` en el visor único. No se reemplaza el arte táctico ni los modelos de otros roles. Integración reconstruida sobre main `740718ce0454a8a808f57bba3b9263b02d785955` con hunks localizados de #864, sin descartar A07, IA ni otras modificaciones concurrentes.

## Identidad dinámica de la revisión

La evidencia del modelo ya no queda congelada al entrar por enlace: se vuelve a publicar al seleccionar otra unidad, categoría, facción, LOD o daño. La edición real V1/V2-LOD8/V70 se deriva de la malla y sus metadatos, no del título del selector. Se comprueba el restablecimiento al detalle y la ausencia de recibos médicos en otras unidades. Cambio independiente de la geometría y de la candidatura V70 en validación.

## Candidato V71 consolidado

V71 bd1623af38fc2dcd03e4b853c4cb2d0f51d0d3be: native 46383905146, Android 46383905057 y reglas 46383905305 PASS; Pages pendiente. V70 Pages 46379744919 PASS. Se conserva el recibo dinámico e753bbe0 y se incorpora main 8318ec346257aa58bdfb977c39ec3b6c87a1a5e9 (A07 V3.7) por hunks exactos. El V71 aislado requiere su propia validación combinada; no cambia modelos tácticos. 
