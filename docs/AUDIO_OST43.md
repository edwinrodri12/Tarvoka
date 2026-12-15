# TARVOKA OST43 — integración candidata

Catálogo de 43 composiciones locales (29 originales + 2 arreglos + 12 nuevas). 3992.865 s. Medición local de sonoridad de los 43 OGG: -16.39 a -9.86 LUFS; correcciones individuales a -18 LUFS sin reencodificar. Ganancia de reproducción adicional y techo para efectos. Los archivos OGG completos no están en esta rama: preservar exactamente los maestros del paquete TARVOKA_OST43_COMPLETA.zip, no sustituir por archivos de prueba. 
- SoundtrackCatalog.gd: rutas, 8 facciones/poderes, 50 capítulos, ganancia y loop.
- AudioDirector.gd: dos reproductores acotados, fundido lineal, suspensión y limpieza, prioridad terminal > poder > crítica > base, restauración.
- MainAudioBridge: selección real de facción del jugador 0 sin cambiar por turno, pantalla visible y resultado confirmado.
- CampaignAudioRouter: selección por capítulo; se mantiene aislamiento de vistas detached.
- Los poderes y cambios críticos necesitan eventos autorizados del motor; no simular poderes ni cambiar reglas. El epílogo, la intro y los créditos requieren sus pantallas/eventos reales. No están certificados todavía.
- La ejecución nativa anterior 49435361109 pasó generación y prueba de campaña, pero falló por un recurso retenido al cierre; esta rama intenta corregir liberación explícita. No ocultar el error. 
- QA de rutas usa exclusivamente OGG sintéticos de prueba temporales (no distribuir ni presentar como música). Validación nativa de los 43 maestros, mezcla final con SFX #1776 y Android físico aún pendientes.

Se amplía QA con escenas reales de Main, selector y capítulos 1/23/50 usando fixtures temporales; observación acotada del estado público de misión para victoria/derrota y reinicio. La primera ejecución de la rama falló instalando ffmpeg (índice apt obsoleto, HTTP 404), antes de Godot; se corrige la instalación condicional y actualización de índices. Los fixtures nunca son maestros.
