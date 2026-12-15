# Tormenta de acero V1 — TARVOKA
Original heavy metal sinfónico para batallas terrestres decisivas. Fa sostenido menor, 150 BPM, 80 compases, 128 segundos, estéreo 44.1 kHz. Sin grabaciones de terceros; instrumentos sintetizados. Motivo nuevo de ocho compases y solo independiente. Guitarras de potencia paneadas, bajo, batería doble bombo, metales, cuerdas, madera, campanas y coro. Sin piano.

Secciones de 8 compases (12.8 s): entrada, ofensiva, estribillo, interludio, regreso, solo, desarrollo, breakdown, estribillo final, cierre cíclico. Uso propuesto: misiones terrestres decisivas, no reemplaza los temas de facción en escaramuza.

Regeneración: Python 3 con numpy 2.3.5 y scipy 1.17.0: `python compose.py tormenta.wav`. Codificar: `ffmpeg -i tormenta.wav -c:a libvorbis -q:a 6 tormenta.ogg`. Ver receipt.json para datos de la pista codificada y render.log para mezcla original. No se ha realizado escucha humana ni validación en Godot. Pendiente de aprobación e integración en repositorio.
