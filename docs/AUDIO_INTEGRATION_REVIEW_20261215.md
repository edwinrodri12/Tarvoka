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

## Revisión de ramas posteriores y paquete de escucha real
- integration/ost43-api36-session-review-20261215 @ 59289ab8e63470a9f6a6c565e95f8cbf5911828d e integration/ost43-v32-retirement-api36-20261215 @ 51e593834651df45baa597dfcb10791c2bd353be: 43 OGG presentes; comparación de blobs con 9e48d96 sin cambios de los scripts/audio ni assets/audio compartidos. No importar indiscriminadamente sus cambios de Android/3D.
- qa/ost43-review-artifact-20261215 @ 0eff9eaefd0f714840aebffd5209e032bba7df32: 43 másteres y runtime de audio coinciden con base. Run 49508567822 confirmado success; artefacto 16863097058, TARVOKA-OST43-escucha, 77 370 280 bytes, no expirado a la consulta. https://github.com/edwinrodri12/Tarvoka/actions/runs/49508567822/artifacts/16863097058 . Contiene ZIP de escucha, comprobaciones y recibo de origen; no se descargó ni se escuchó en esta intervención. Se recupera el generador determinista y atómico más reciente con sus 8 pruebas previas, además del verificador de entrega AAB/APK y sus pruebas. No se reejecuta la generación ya certificada.
- qa/ost43-release-provenance-20261215 @ 0542193811f82f003d9d0ceede277e3dbc0e0464: mismos másteres y scripts/audio que base; su herramienta de entrega verifica bytes y origen, no licencia artística.
- qa/sfx-mechanical-loop-centering-20261215 @ 99df6514180a9e28ace962a25cdd00d8017e033c: candidato V33 separado, sin OGG originales y con seis scripts/audio divergentes. No sustituir el banco V32 ni los scripts de esta integración con una rama incompleta. Revisar evidencia V33 y coordinar versión con responsables de animación antes de cualquier cambio de PCM.

## Registro de procedencia y puerta de pruebas
AUDIO_PROVENANCE_20261215.tsv: 122 filas (43 músicas, 67 cues procedurales, 12 WAV). Se cotejaron los 43 hashes del manifiesto con el estado artístico y los 18 nombres de loops del banco con la referencia PCM. La identidad de cada cue es el blob del código, no su PCM individual; la referencia PCM agregada es d134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661. La autoría/titularidad y los derechos de distribución no quedan acreditados por este registro. Se mantiene pendiente toda licencia de publicación. Workflow ost43-integration-review: análisis WAV real, tests de herramientas y regresión aislada Godot 4.3; resultados aún no obtenidos al escribir este registro. No sustituye pruebas de escucha, dispositivos ni exportación.
