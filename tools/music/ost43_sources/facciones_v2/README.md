# TARVOKA — ocho temas de facción V2, edición ampliada

Candidatos de escucha del 14 de diciembre de 2026. No sustituyen las V1 ni han sido integrados en main. Cada pista conserva los 64 compases, tempo, progresión armónica y motivos originales. Se reequilibraron las capas de acompañamiento y se añadieron voces internas, respuestas melódicas, pasajes instrumentales y refuerzos del clímax, con diferentes paletas por facción. No se utilizaron grabaciones externas: instrumentos sintetizados mediante código.

| Facción | Tema | Arreglo añadido |
|---|---|---|
| Alianza Norte | Alas del Norte | Trompeta, cello, clarinete, pizzicato, guitarra eléctrica, flautín |
| Pacto Escarlata | Juramento Escarlata | Trombón, cello, oboe, piano de acompañamiento, guitarra distorsionada, trompeta |
| Unión Verde | Raíces de acero | Oboe, violín, clarinete, cuerdas pulsadas, pizzicato, flautín |
| Confederación Solar | Horizonte solar | Trompeta, violín, flautín, timbre cristalino, sintetizador, guitarra |
| Sindicato Violeta | Pulso de titanio | Lengüeta, cello, clarinete, pulsación metálica, guitarra, sintetizador FM, trompeta |
| Legión Ámbar | Colmillo de fuego | Trombón, cello, oboe, cuerda pulsada, guitarra distorsionada, trompeta |
| Dominio Turquesa | Mareas de libertad | Trompeta, cello, clarinete, pizzicato, cuerda frotada, violín y flautín |
| Orden Ónix | Protocolo de medianoche | Clarinete, cello, oboe, timbre cristalino, guitarra distorsionada y FM |

## Reproducción y regeneración

Los OGG estéreo de 44,1 kHz están en audio/. Activar loop en AudioStreamOggVorbis con loop_offset=0. No publicar ni reemplazar archivos aprobados hasta recibir aprobación artística y realizar pruebas en Godot/Android.

Cada fuente en sources/ es autocontenida. Requisitos: Python, NumPy, SciPy y FFmpeg. Ejemplo:

```
python sources/compose_norte_v2.py norte.wav
ffmpeg -i norte.wav -c:a libvorbis -q:a 6 norte.ogg
```

Los recibos QA registran duración, pico y RMS decodificados, diferencia entre extremos y SHA-256 de cada OGG. Comprobación estática de las asignaciones de partitura V1/V2 superada en las ocho pistas. No equivalen a evaluación de escucha ni a prueba de bucle en motor.
