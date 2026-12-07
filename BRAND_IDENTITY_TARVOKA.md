# TARVOKA — Identidad visual aprobada (2026-11-13)

## Decisión de dirección creativa

La identidad oficial aprobada conserva **el águila metálica plateada sobre la gran T**, su emblema alado, la estrella dorada inferior, el anillo de mando y el **planeta ficticio** como fondo.

Esta referencia **sustituye las versiones anteriores con el planeta Tierra**. El planeta debe mostrar continentes y océanos inventados: nada reconocible como África, América, Asia, Europa, Oceanía o la Antártida.

- **Estilo:** 70 % militar moderno y 30 % tecnología táctica. No ciencia ficción extrema.
- **Paleta de interfaz existente (GameUiTheme.gd):** azul noche `#08131F`, superficies `#102332`, cian eléctrico `#36C3FF`, dorado `#FFD44A`, texto acero claro `#F1F5F2`.
- **Símbolo:** águila de acero, gran T y alas simétricas; aro de mando, estrella dorada y planeta inventado.
- **Aplicación:** icono **sin texto**. El título TARVOKA y la composición cinematográfica pertenecen a la portada/menús, no al icono pequeño.
- **Facciones:** conservar sus 8 paletas diferenciadas y NO recolorear toda la UI según facción.
- **Consistencia:** el símbolo no se sustituye por las propuestas anteriores de monograma «TV», águila con el título superpuesto, laureles gigantes o globo terrestre.
- **Escalado:** producir variantes de 48, 96, 192, 512 y 1024 px desde el arte maestro; revisar contornos en pantalla real antes de exportar a tiendas.
- **Derechos:** esta aprobación visual no constituye autorización legal de uso comercial ni garantía de exclusividad de marca. Queda pendiente una búsqueda de anterioridades por un especialista antes de publicar.

## Recursos en esta rama

`assets/branding/tarvoka_icon_fictional_planet_64.png`: **previsualización de 64 px reducida del icono aprobado con planeta ficticio**; sirve para identificar la referencia sin sustituir el arte maestro. No usar como raster de publicación ni escalarlo a icono 512/1024.

`assets/branding/tarvoka_emblem_fictional_planet_512.webp`: **versión optimizada de 512 × 512 px (WebP ~67 KB) del emblema de 1254 × 1254 px aprobado en esta conversación**, con el planeta ficticio. Ya se usa en la portada mediante `HomeMenu.gd`, conservando la miniatura de 64 px como alternativa. No se ha redibujado ni sustituido el símbolo.

El **PNG maestro original de 1254 × 1254 px** permanece disponible entre los materiales de la conversación y todavía debe almacenarse como original sin pérdidas antes del lanzamiento comercial. También queda pendiente ajustar con ese maestro los iconos adaptativos de Android, los presets y el recurso de tienda; la versión WebP es para visualización dentro del juego, **no** una entrega de identidad comercial final.

## Siguiente fase de interfaz

Diseñar e implementar el menú principal, Campaña, Escaramuza, Multijugador, Arsenal, Ajustes y sus submenús a partir de los colores aprobados. Reutilizar `GameUiTheme.gd`. Las pantallas deben estar conectadas a acciones reales y ser navegables, no solamente mockups.

## 2026-12-07 — Icono interno de APK de depuración (candidato)
El log APK #1447 job `146406382350` registró `No project icon specified` aunque la exportación terminó correctamente. La rama de corrección asigna temporalmente el emblema WebP aprobado de 512 px a `application/config/icon`, sin modificar ningún píxel ni crear arte nuevo. La prueba prevista verifica los 12 PNG reales del APK (seis tamaños normales y seis capas frontales de fallback) comparando sus píxeles con el mismo reescalado Lanczos que usa Godot 4.3. Esto **no constituye un icono comercial final**: maestro PNG original, fondo/foreground adaptativos diseñados para máscaras, pruebas físicas y recursos de tienda siguen pendientes. No cambia firma, ID, versión ni política de distribución. Integrar sólo tras CI aprobada.

La misma propuesta genera un recibo JSON público separado del APK con commit real de checkout, run, ID/versión/etiqueta compilados, ABI ARM64 exclusiva, bytes y SHA-256 del APK, huella pública del certificado y modo de firma. No incluye secretos y marca explícitamente `physical_android_validation: false`. El preflight Python con archivos sintéticos pasó 10/10 (dos válidos, ocho rechazos de identidad/versión/etiqueta/ABI/certificado/modo/ausencia). No equivale a exportar ni verificar una APK real de esta rama; la CI nativa sigue pendiente.

### Comprobador de identidad v2
Se extrae el comprobador a `tools/verify_android_debug_identity.py` y se añade `tools/test_verify_android_debug_identity.py`. La CI valida la actividad lanzable de `aapt dump badging` contra su nodo real del manifiesto binario (`aapt dump xmltree`), exige orientación Android fija landscape (`0`), actividad exportada, rutas ZIP únicas, biblioteca `libgodot_android.so` y ABI exclusivamente ARM64. También rechaza una firma marcada como persistente fuera de un despacho manual de `main`. El recibo schema 2 conserva huellas y añade actividad/orientación; elimina cualquier recibo anterior antes de validar. **22 fixtures sintéticos ejecutados localmente: 3 válidos y 19 rechazos, todos PASS**. Los blobs publicados coinciden exactamente con los archivos probados (`ac062a53` / `19c3aef1`). Esta evidencia prueba el parser, no una exportación real ni el certificado persistente. CI nativa aún pendiente.
