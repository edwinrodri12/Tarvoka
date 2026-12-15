# Estandarte de acero V3 — aprobación artística

El propietario aprobó el tema el 14 de diciembre de 2026. Conservar composición V3, sin reorquestar ni sustituir el motivo aprobado. Estilo: militar, ligeramente agresivo, épico y melódico; original, no basado en melodías de Advance Wars.

- Tema principal: D menor, 128 BPM, 104 compases + cola, 198 s, menú principal.
- Arreglo de combate: 32 compases, 60 s, bucle, partidas.
- Ambas pistas: Vorbis estéreo 44.1 kHz, sintetizadas sin grabaciones de terceros.
- La campaña conserva su pista previa hasta recibir música narrativa propia.
- Ajustes de volumen y pausa permanecen en AudioDirector; margen de música -9 dB para efectos V1. No se modifica ningún archivo WAV anterior.
- La fuente comprimida tiene blob Git feaa69c2c9fd3a8e6608009afd66e6a6e1a60c95, cotejado con la fuente local aprobada. SHA256 de compose_v3.py: 779cd812cfdc42e206aa607ef467cf32948be8b29879f09d72ea4222d832cc98.
- SHA256 de los OGG originales aprobados conservados localmente: tema 94603476f9031ec52804d75f7757e9f648235e4061fe8981b180a810da8f9c35; batalla eb24f91aefe69175b2892be3748255d9fe4b00508ca94d28c262ea1d8733bfb1. La regeneración CI conserva exactamente la fuente, no presupone igualdad binaria de los OGG (codificador/serial).
- Original local: pico decodificado 0.875/0.947, RMS 0.133/0.157, bucle diferencia de extremos 0.00159. Pruebas de reproducción real en Android pendientes.
- Integración aislada sobre PR #1770, no sobre main. No fusionar sin verificar generación, pruebas nativas y reconciliación con #1775/#1776. La ruta de fallback WAV evita pérdida de audio si los OGG no se han generado todavía.
- Workflow music-approved-v3.yml: verifica fuente, genera y valida audio, ejecuta pruebas de importación y escenas; publica binarios únicamente en esta rama si todo pasa, sin force push. Consultar receipt.json y logs para distinguir pruebas programadas de resultados.
- Próximo paso: comprobar ejecución y commit de binarios, reconciliar con SFX/release QA, reproducir en Android y continuar temas de facciones.
