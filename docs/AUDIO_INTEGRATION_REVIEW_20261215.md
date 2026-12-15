# Audio — continuidad de integración 15 diciembre 2026

Base exacta: 9e48d969a1fb2a6cad1dc5582354b7ca14fb4e3d. Fuente histórica recuperada: aea98653208e16279b4ba3b8452a6952a6da0892. No sustituir los 43 OGG ni el banco SFX V32; todas las rutas compartidas de scripts/audio y de los másteres coinciden con la fuente ya incorporada por Codex. Las herramientas e informes recuperados no son pruebas nuevas ni cambian la ejecución.

## Resultados de esta intervención
- Inspección directa de los doce WAV de assets/audio/v1 mediante bytes base64 del repositorio, RIFF y PCM16 mono 22050 Hz. 3 058 424 bytes; cero muestras saturadas; todos inician y terminan en el mismo valor PCM. Métricas por archivo en OST43_LEGACY_WAV_QA.tsv. No se escucharon. El salto entre extremos no acredita unión perceptualmente inaudible.
- Conservación: 3 bucles de respaldo, 6 efectos admitidos por AudioDirector (turn, ui_accept, ui_cancel, ui_denied, victory, defeat). attack, impact y move no pertenecen a esa lista: verificar referencias dinámicas y pruebas antes de excluirlos; no se eliminan. Ningún WAV se modificó.
- Auditor reproducible tools/music/audit_legacy_wav.py y pruebas de formato, identidad e inventario. Tres métodos locales con fixtures pasaron en Python normal y -O; se comprobó identidad del blob de ambas fuentes. No confundir estos fixtures con la lectura anterior de los WAV reales.
- Se recuperaron el generador de revisión offline OST43, prueba JS de sus sesiones, auditoría PCM original y sus tests, auditoría acústica SFX y su test, auditoría de headroom y verificador conjunto APK, además de métricas y evidencia históricas. La evidencia previa corresponde a sus commits declarados, no a esta rama.
- No hay nuevas aprobaciones musicales ni licencia de distribución. Los 2 másteres de Estandarte de acero V3 quedan protegidos por sus hashes; los otros 41 requieren revisión individual.

## Procedencia y derechos pendientes
La manifestación de procedencia técnica del catálogo identifica 9 familias de fuentes en tools/music/ost43_sources: estandarte_v3 (2), facciones_v2 (8), cinco familias individuales (punta_de_lanza, muralla_de_hierro, tormenta_de_acero, oceanos_de_guerra, ruptura_de_limites), nuevas_16 (16) y adicionales_12 (12). La existencia de fuentes no demuestra por sí sola titularidad, licencia de terceros, ni permiso comercial. Mantener inventario de autoría, herramientas, muestras externas si existieran, términos aplicables y autorización escrita antes de publicar. Los efectos nativos tienen implementación en SfxBankV1 y referencia PCM; los 12 WAV antiguos no quedan autorizados por el análisis de señal.

## Reanudación Codex
Desde un worktree limpio basado en esta rama, con Godot 4.3 y ffmpeg:
1. python3 tools/music/test_audit_legacy_wav.py; repetir -O; mkdir -p build/qa
2. python3 tools/music/audit_legacy_wav.py . --receipt build/qa/legacy.json --audition build/qa/legacy.zip
3. python3 tools/music/build_ost43_review.py . build/qa/OST43-review.zip
4. node tools/music/test_ost43_review_session.cjs
5. python3 tools/qa/test_audit_ost43_signal.py; python3 tools/qa/audit_ost43_signal.py . --receipt build/qa/ost43-signal.json
6. python3 tools/test_audit_sfx_acoustics.py; python3 tools/music/test_verify_ost43_android_bundle.py
7. Repetir las pruebas Godot, paquete y dispositivos indicadas en REVISION_INTEGRAL_43.md; verificar compatibilidad del verificador conjunto con recibos reales antes de añadirlo al flujo obligatorio.
8. Construir el ZIP de escucha original, revisar las 43 pistas y las muestras PCM reales (incluidas las 18 uniones); documentar hallazgos por hash, sin alterar aprobados. Coordinar poderes con el frente de mecánicas y los eventos de animación con el frente 3D; no disparar sonidos por UI anticipada ni duplicar las señales existentes.

Límite local: sin Godot ni conectividad git directa; FFmpeg disponible. No se afirma haber escuchado recursos ni ejecutado las pruebas Godot en esta intervención. No se modifica main ni se fusionan ramas divergentes.

## Corrección funcional aislada: inversión de fundido WAV
Se detectó por inspección de AudioDirector._switch que las rutas legacy:menu/battle/campaign no figuran en Catalog.TRACKS. Durante una inversión rápida, el bucle WAV saliente no se reutilizaba y podía seleccionarse simultáneamente como voz saliente y nueva voz entrante, reiniciando el cursor. La condición ahora comprueba también el loop_mode real del AudioStreamWAV. Se conserva el algoritmo de mezcla, las ganancias y la ruta Vorbis existente. Nuevo test tests/test_ost43_legacy_fade.gd: loader anulado únicamente en subclase aislada, tres inversiones con WAV reales, identidad de voces, posición, suma de ganancia, liberación, pausa y efecto turn. Ejecutar con Godot 4.3 y perfil temporal. No se ha ejecutado Godot localmente; no declarar corregido en dispositivo hasta la prueba nativa. No cambia mecánicas ni recursos.
