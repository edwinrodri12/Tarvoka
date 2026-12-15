# TARVOKA — Colección musical V1 de facciones y eventos

**Estado: 14 composiciones originales completas en borrador, renderizadas localmente y auditadas; no aprobadas artísticamente ni integradas en el juego.** Rama aislada derivada de `fe8e0a2e6dcf293279202dd521dc4e894d700a1f` (Estandarte de acero V3). No cambia el tema aprobado, los WAV existentes, AudioDirector, SFX, proyecto, exportador ni main.

## Facciones oficiales

| ID | Título | Identidad propuesta | BPM |
|---|---|---|---:|
| alianza_norte | Horizonte de acero | Marcha de cornos y cuerdas | 116 |
| pacto_escarlata | Corona de fuego | Metales agresivos, modo frigio | 138 |
| union_verde | Raíces de hierro | Viento y cuerda pulsada, dórico | 104 |
| confederacion_solar | El primer amanecer | Brillo lidio, cornos y campanas | 124 |
| sindicato_violeta | Geometría del silencio | Pulso electrónico y síncopas | 120 |
| legion_ambar | Aliento del dragón | Metales, cuerda y galope | 132 |
| dominio_turquesa | Mareas de conquista | Ondulación melódica dórica | 108 |
| orden_onix | Juramento de obsidiana | Marcha pesada y oscura | 96 |

## Eventos y narrativa

| ID | Título | BPM | Uso |
|---|---|---:|---|
| campaign | Cartas desde el frente | 92 | Bucle narrativo |
| intense_battle | Fuego cruzado | 146 | Bucle de tensión |
| final_battle | El último estandarte | 132 | Bucle de clímax |
| victory | La bandera en pie | 116 | Una reproducción |
| defeat | Cenizas del honor | 76 | Una reproducción |
| credits | Después de la tormenta | 100 | Una reproducción |

Las 14 piezas suman 949.8224716553 segundos y 12.259.680 bytes OGG locales. 11 bucles, 3 pistas con final definido. Vorbis estéreo 44.1 kHz; instrumentos procedurales, sin grabaciones ajenas. Se comprobó decodificación, número exacto de muestras, pico, RMS, diferencia de extremos, cuatro secciones distintas, diferencia estéreo y cola de las tres piezas no cíclicas. Auditoría normal y -O idéntica. No se ha realizado escucha humana ni prueba real de Godot/Android de estas pistas. La síntesis es una maqueta instrumental; no presupone nivel de orquesta grabada.

## Fuentes y reproducción

- `fd674ea5103d1f633c7562721edb816a1989fbad`: compositor facciones `tools/music/compose_factions_v1.py`, blob c0c7549ba65d0ac524540fb6be464993e6ce0a84.
- `5b086312355496d3cda94efdc8be6cd0fea9f80d`: recibo local de facciones.
- `83b54ffeaf009c47b5574cae13d2ad09eaa2ced9`: compositor narrativa/eventos `tools/music/compose_story_v1.py`, blob 9c8a4e41d4a27751c0c24fd52f8f54314db83512.
- `b1fdbfcd8b84191383bb34d703d94d3eaef54302`: auditor independiente `tools/music/verify_music_drafts_v1.py`, blob 0038fbe0c43e489f75930450d4b136097312d866.
- `e72c7fa552e7314707168919903657356d119e41`: recibo local de eventos y colección.

Instalar NumPy 2.3.5, SciPy 1.17.0, FFmpeg/ffprobe con libvorbis. Ejecutar:

```sh
python tools/music/compose_factions_v1.py build/qa/music-drafts/factions
python tools/music/compose_story_v1.py build/qa/music-drafts/story
python tools/music/verify_music_drafts_v1.py build/qa/music-drafts/factions build/qa/music-drafts/story
```

Paquete original entregado en chat: TARVOKA_Banda_sonora_14_temas_V1.zip, 11.766.290 bytes, SHA256 0c57a2bb8fd897d9aeb4bc9fb3055fff9cdea47e6ef9c7d18b0960a06db56093. Contiene las 14 pistas, fuentes exactas y recibos/auditoría. Los OGG locales no están transferidos directamente al repositorio; la receta de CI los puede regenerar y guardar solo en esta rama. El resultado binario de otra máquina puede variar por codificador o redondeos. No confundir la fuente preservada con publicación de OGG.

## Reanudación y restricciones

Escuchar y aprobar las pistas antes de sustituir música existente. Afinar la mezcla con SFX, identidad y desarrollo melódico según revisión; no declarar calidad artística comercial por análisis de señal. Reconciliar con la rama audio/unified-main-candidate y el tema aprobado, usar selección de facción pública y resultados de batalla autorizados, sin revelar estado oculto ni modificar reglas. Mantener fallback, preferencias, pausa y volumen. Realizar pruebas de cambios de pista, bucle, finalización de eventos, guardado, navegación y rendimiento Android antes de integrar. La receta de esta rama no modifica escenas ni exporta APK; la futura integración es trabajo separado.
