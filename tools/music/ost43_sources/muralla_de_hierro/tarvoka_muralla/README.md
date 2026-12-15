# TARVOKA — Muralla de hierro V1
Tema original de combate terrestre defensivo, asedio y contraofensiva. 64 compases, 112 BPM, do menor, estéreo 44.1 kHz, 137.142857 segundos. Motivo principal: do-sol-la bemol-sol / mi bemol-fa-sol. Ocho secciones de ocho compases: vigilancia, resistencia, asedio, resolución, contraofensiva con solo de guitarra, resistencia, asedio y clímax. Síntesis propia sin grabaciones externas, motor de cuerdas pulsadas y amplificador de Ruptura de límites V2, timbres orquestales de Punta de lanza V2. V1 pendiente de aprobación artística y pruebas Godot. No integrado en GitHub.

## Regeneración
Python con NumPy 2.3.5 y SciPy 1.17.0: `python compose.py muralla.wav`. Codificar con `ffmpeg -i muralla.wav -c:a libvorbis -q:a 6 Muralla.ogg`. `receipt.json` registra la verificación numérica de las pistas entregadas. La continuidad de extremos no sustituye una prueba auditiva en Godot.
